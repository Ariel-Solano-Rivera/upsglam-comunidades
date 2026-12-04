from __future__ import annotations

import hashlib
import logging
import queue
import shutil
import threading
import time
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image, ImageOps

from .faces import HEAD_CENTER, FaceDetector, FaceError, load_sprite, sprite_transforms
from .kernels import CUDA_SOURCE
from .models import GpuMetrics, JobRecord, JobStatus
from .validation import hex_to_rgb

LOGGER = logging.getLogger("upsglam.gpu")
BLOCK = (16, 16, 1)
SWEEP_INTERVAL_SECONDS = 60


class JobError(RuntimeError):
    """Fallo previo al lanzamiento del kernel con un código de error público."""

    def __init__(self, code: str, message: str):
        super().__init__(message)
        self.code = code


def launch_grid(width: int, height: int, block: tuple[int, int, int] = BLOCK) -> tuple[int, int, int]:
    """Grid por techo: cubre todo el ancho y alto aunque no sean múltiplos del bloque."""
    return ((width + block[0] - 1) // block[0], (height + block[1] - 1) // block[1], 1)


def threads_launched(block: tuple[int, int, int], grid: tuple[int, int, int]) -> int:
    """Hilos lanzados con las seis dimensiones: bx·by·bz·gx·gy·gz."""
    return block[0] * block[1] * block[2] * grid[0] * grid[1] * grid[2]


def dims(values: tuple[int, int, int]) -> str:
    return "x".join(str(value) for value in values)


def user_hash(user_id: str) -> str:
    """Identificador estable para correlacionar logs sin escribir el UUID del usuario."""
    return hashlib.sha256(user_id.encode()).hexdigest()[:12]


class GpuWorker:
    def __init__(self, capacity: int, result_ttl_seconds: int):
        self.capacity = capacity
        self.result_ttl_seconds = result_ttl_seconds
        self.jobs: dict[str, JobRecord] = {}
        self._queue: queue.Queue[str] = queue.Queue(maxsize=capacity)
        self._lock = threading.RLock()
        self._thread: threading.Thread | None = None
        self._ready = threading.Event()
        self._startup_error: str | None = None
        self.gpu_name: str | None = None
        self.driver_version: int | None = None
        self.face_detector = FaceDetector()
        self._sweeper: threading.Thread | None = None

    def start(self) -> None:
        if self._thread and self._thread.is_alive():
            return
        self._thread = threading.Thread(target=self._run, name="cuda-worker-0", daemon=True)
        self._thread.start()
        # Sin barrido periódico, los resultados vencidos solo se borraban al llegar otra solicitud.
        self._sweeper = threading.Thread(target=self._sweep, name="ttl-sweeper", daemon=True)
        self._sweeper.start()

    def _sweep(self) -> None:
        while True:
            time.sleep(SWEEP_INTERVAL_SECONDS)
            try:
                self.cleanup_expired()
            except Exception:  # El barrido nunca debe detener el servicio.
                LOGGER.exception("cleanup.failed")

    def readiness(self) -> tuple[bool, str | None]:
        return self._ready.is_set() and self._startup_error is None, self._startup_error

    def enqueue(self, job: JobRecord) -> None:
        self.cleanup_expired()
        ready, error = self.readiness()
        if not ready:
            raise RuntimeError(error or "El contexto CUDA todavía no está listo")
        with self._lock:
            if job.request_id in self.jobs:
                raise KeyError(job.request_id)
            try:
                self._queue.put_nowait(job.request_id)
            except queue.Full as exc:
                raise OverflowError("La cola GPU alcanzó su capacidad") from exc
            self.jobs[job.request_id] = job
        LOGGER.info(
            "job.queued requestId=%s user=%s filter=%s queueSize=%s capacity=%s",
            job.request_id, user_hash(job.user_id), job.filter_code, self._queue.qsize(), self.capacity,
        )

    def get(self, request_id: str) -> JobRecord | None:
        self.cleanup_expired()
        with self._lock:
            job = self.jobs.get(request_id)
            return job.model_copy(deep=True) if job else None

    def discard(self, request_id: str) -> bool:
        """Elimina un trabajo terminado y sus archivos. Nunca toca uno en cola o en ejecución."""
        with self._lock:
            job = self.jobs.get(request_id)
            if job is None:
                raise KeyError(request_id)
            if job.status in {JobStatus.QUEUED, JobStatus.PROCESSING}:
                return False
            del self.jobs[request_id]
        shutil.rmtree(Path(job.input_path).parent, ignore_errors=True)
        return True

    def cleanup_expired(self) -> None:
        now = datetime.now(timezone.utc)
        terminal = {JobStatus.SUCCEEDED, JobStatus.FAILED, JobStatus.REJECTED}
        with self._lock:
            expired = [
                request_id
                for request_id, job in self.jobs.items()
                if job.status in terminal
                and (now - job.updated_at).total_seconds() >= self.result_ttl_seconds
            ]
            directories = [Path(self.jobs[request_id].input_path).parent for request_id in expired]
            for request_id in expired:
                self.jobs.pop(request_id, None)
        for directory in directories:
            shutil.rmtree(directory, ignore_errors=True)

    def _update(self, request_id: str, **changes: Any) -> None:
        with self._lock:
            current = self.jobs[request_id]
            self.jobs[request_id] = current.model_copy(
                update=changes | {"updated_at": datetime.now(timezone.utc)}
            )

    def _run(self) -> None:
        context = None
        try:
            import pycuda.driver as cuda
            from pycuda.compiler import SourceModule

            cuda.init()
            if cuda.Device.count() < 1:
                raise RuntimeError("No se detectó una GPU NVIDIA compatible")
            device = cuda.Device(0)
            self.gpu_name = device.name()
            self.driver_version = cuda.get_driver_version()
            context = device.make_context()
            module = SourceModule(CUDA_SOURCE, no_extern_c=True)
            functions = {name: module.get_function(f"{name}_filter") for name in (
                "mean", "sharpen", "laplacian", "thermal", "duotone", "ups_prism", "valdok"
            )}
            self._ready.set()
            LOGGER.info("cuda.ready gpu=%s driver=%s", self.gpu_name, self.driver_version)
            while True:
                request_id = self._queue.get()
                try:
                    self._process(cuda, functions, request_id)
                except (FaceError, JobError) as exc:  # El kernel no llegó a lanzarse: no hay métricas.
                    LOGGER.warning("processing.failed requestId=%s code=%s launched=false", request_id, exc.code)
                    self._update(
                        request_id,
                        status=JobStatus.FAILED,
                        error_code=exc.code,
                        error_message=str(exc),
                        metrics=None,
                        finished_at=datetime.now(timezone.utc),
                    )
                except Exception as exc:  # Errores CUDA: fallo aislado de esta solicitud.
                    LOGGER.exception("processing.failed requestId=%s code=GPU_EXECUTION_FAILED", request_id)
                    # Si el kernel ya se lanzó, _process dejó sus métricas reales en el registro.
                    self._update(
                        request_id,
                        status=JobStatus.FAILED,
                        error_code="GPU_EXECUTION_FAILED",
                        error_message=str(exc)[:500],
                        finished_at=datetime.now(timezone.utc),
                    )
                    if isinstance(exc, cuda.Error) and not self._context_alive(context):
                        # Un error "pegajoso" (p. ej. acceso ilegal) invalida el contexto: no se
                        # aceptan más trabajos y /ready responde 503 con el diagnóstico.
                        self._startup_error = f"Contexto CUDA perdido: {type(exc).__name__}: {exc}"
                        LOGGER.error("cuda.context_lost requestId=%s error=%s", request_id, exc)
                        return
                finally:
                    self._queue.task_done()
        except Exception as exc:
            self._startup_error = f"{type(exc).__name__}: {exc}"
            self._ready.set()
            LOGGER.exception("cuda.unavailable")
        finally:
            if context is not None:
                try:
                    context.pop()
                    context.detach()
                except Exception:  # El contexto ya podía estar invalidado.
                    LOGGER.exception("cuda.context_release_failed")

    @staticmethod
    def _context_alive(context: Any) -> bool:
        try:
            context.synchronize()
            return True
        except Exception:
            return False

    def _process(self, cuda: Any, functions: dict[str, Any], request_id: str) -> None:
        started_at = datetime.now(timezone.utc)
        started_monotonic = time.monotonic()
        self._update(request_id, status=JobStatus.PROCESSING, started_at=started_at)
        job = self.get(request_id)
        assert job is not None
        # Duraciones con reloj monotónico: el reloj de pared de WSL 2 se ajusta y producía
        # esperas negativas en el log.
        queue_wait_ms = (started_monotonic - job.enqueued_monotonic) * 1000
        LOGGER.info(
            "processing.started requestId=%s user=%s filter=%s queueWaitMs=%.1f",
            request_id, user_hash(job.user_id), job.filter_code, queue_wait_ms,
        )
        try:
            with Image.open(job.input_path) as image:
                # Los PNG de salida no llevan EXIF: la rotación se aplica al leer, no en el kernel.
                upright = ImageOps.exif_transpose(image)
                host_input = np.ascontiguousarray(upright.convert("RGB"), dtype=np.uint8)
        except OSError as exc:
            raise JobError("INVALID_FILE", "No se pudo decodificar la imagen") from exc
        height, width, _ = host_input.shape
        host_output = np.empty_like(host_input)
        sprite, faces = self._face_inputs(job, host_input)
        input_device = output_device = sprite_device = faces_device = None
        try:
            input_device = cuda.mem_alloc(host_input.nbytes)
            output_device = cuda.mem_alloc(host_output.nbytes)
            # Eventos: copia H->D [e0,start], kernel [start,end], copia D->H [end,e3].
            # gpu_time_ms mide solo el kernel; las copias se registran aparte en el log.
            e0, start, end, e3 = cuda.Event(), cuda.Event(), cuda.Event(), cuda.Event()
            e0.record()
            cuda.memcpy_htod(input_device, host_input)
            grid = launch_grid(width, height)
            args = self._kernel_args(job.filter_code, job.parameters)
            if sprite is not None and faces is not None:
                sprite_device = cuda.mem_alloc(sprite.nbytes)
                faces_device = cuda.mem_alloc(faces.nbytes)
                cuda.memcpy_htod(sprite_device, sprite)
                cuda.memcpy_htod(faces_device, faces)
                args += (
                    sprite_device, np.int32(sprite.shape[1]), np.int32(sprite.shape[0]),
                    np.float32(HEAD_CENTER[0]), np.float32(HEAD_CENTER[1]),
                    faces_device, np.int32(len(faces)),
                )
            start.record()
            functions[job.filter_code](
                input_device,
                output_device,
                np.int32(width),
                np.int32(height),
                *args,
                block=BLOCK,
                grid=grid,
            )
            end.record()
            end.synchronize()
            gpu_time_ms = float(start.time_till(end))
            metrics = GpuMetrics(
                filter_code=job.filter_code,
                width=width,
                height=height,
                block_x=BLOCK[0],
                block_y=BLOCK[1],
                block_z=BLOCK[2],
                grid_x=grid[0],
                grid_y=grid[1],
                grid_z=grid[2],
                threads_launched=threads_launched(BLOCK, grid),
                gpu_time_ms=gpu_time_ms,
            )
            # El kernel ya corrió: si algo falla después, las métricas siguen siendo reales.
            self._update(request_id, metrics=metrics)
            cuda.memcpy_dtoh(host_output, output_device)
            e3.record()
            e3.synchronize()
            h2d_ms = float(e0.time_till(start))
            d2h_ms = float(end.time_till(e3))
            result_path = Path(job.input_path).with_name("result.png")
            Image.fromarray(host_output, mode="RGB").save(result_path, format="PNG")
            finished_at = datetime.now(timezone.utc)
            self._update(
                request_id,
                status=JobStatus.SUCCEEDED,
                result_path=str(result_path),
                error_code=None,
                error_message=None,
                finished_at=finished_at,
            )
            LOGGER.info(
                "kernel.completed requestId=%s user=%s filter=%s width=%s height=%s block=%s grid=%s "
                "threads=%s gpuTimeMs=%.4f h2dMs=%.4f d2hMs=%.4f queueWaitMs=%.1f workerMs=%.1f",
                request_id, user_hash(job.user_id), job.filter_code, width, height, dims(BLOCK), dims(grid),
                metrics.threads_launched, gpu_time_ms, h2d_ms, d2h_ms, queue_wait_ms,
                (time.monotonic() - started_monotonic) * 1000,
            )
        finally:
            for buffer in (faces_device, sprite_device, output_device, input_device):
                if buffer is not None:
                    try:
                        buffer.free()
                    except Exception:  # No ocultar el error original de la solicitud.
                        LOGGER.exception("cuda.free_failed requestId=%s", request_id)

    def _face_inputs(
        self, job: JobRecord, image: np.ndarray
    ) -> tuple[np.ndarray | None, np.ndarray | None]:
        """Datos extra de `valdok`; el resto de filtros no los necesita."""
        if job.filter_code != "valdok":
            return None, None
        sprite = load_sprite()
        faces = self.face_detector.detect(image)
        if not faces:
            raise FaceError("NO_FACE_DETECTED", "No se encontró ningún rostro. Prueba con una foto donde la cara se vea de frente.")
        LOGGER.info("faces.detected requestId=%s count=%s", job.request_id, len(faces))
        return sprite, sprite_transforms(faces)

    @staticmethod
    def _kernel_args(filter_code: str, parameters: dict[str, Any]) -> tuple[Any, ...]:
        if filter_code == "mean":
            return (np.int32(parameters["radius"]),)
        if filter_code in {"sharpen", "laplacian", "thermal", "ups_prism", "valdok"}:
            return (np.float32(parameters["intensity"]),)
        if filter_code == "duotone":
            low = hex_to_rgb(parameters["lowColor"])
            high = hex_to_rgb(parameters["highColor"])
            return (np.float32(parameters["intensity"]), *(np.int32(v) for v in low + high))
        raise ValueError(f"Filtro no soportado: {filter_code}")
