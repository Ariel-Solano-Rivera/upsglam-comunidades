from __future__ import annotations

import time
from pathlib import Path
from uuid import uuid4

import numpy as np
import pytest
from PIL import Image

from app.faces import HEAD_CENTER, Face, load_sprite
from app.models import JobRecord, JobStatus
from app.worker import BLOCK, GpuWorker, launch_grid, threads_launched

import reference as ref

DEFAULTS = {
    "mean": {"radius": 1},
    "sharpen": {"intensity": 0.5},
    "laplacian": {"intensity": 1.0},
    "thermal": {"intensity": 0.8},
    "duotone": {"intensity": 0.7, "lowColor": "#001F54", "highColor": "#FFC629"},
    "ups_prism": {"intensity": 0.6},
}


@pytest.fixture(scope="module")
def gpu_worker() -> GpuWorker:
    worker = GpuWorker(capacity=8, result_ttl_seconds=3600)
    worker.start()
    deadline = time.monotonic() + 60
    while time.monotonic() < deadline:
        ready, error = worker.readiness()
        if ready:
            return worker
        if error:
            pytest.skip(f"CUDA no disponible: {error}")
        time.sleep(0.1)
    pytest.fail("El contexto CUDA no estuvo listo en 60 segundos")


def submit(
    worker: GpuWorker,
    tmp_path: Path,
    pixels: np.ndarray,
    filter_code: str,
    parameters: dict,
    orientation: int | None = None,
    user_id: str | None = None,
) -> str:
    request_id = str(uuid4())
    job_dir = tmp_path / request_id
    job_dir.mkdir()
    input_path = job_dir / "original.png"
    exif = Image.Exif()
    if orientation is not None:
        exif[0x0112] = orientation
    Image.fromarray(pixels.astype(np.uint8), mode="RGB").save(input_path, exif=exif)
    worker.enqueue(JobRecord(
        request_id=request_id,
        user_id=user_id or str(uuid4()),
        filter_code=filter_code,
        parameters=parameters,
        status=JobStatus.QUEUED,
        input_path=str(input_path),
    ))
    return request_id


def run_filter(
    worker: GpuWorker,
    tmp_path: Path,
    pixels: np.ndarray,
    filter_code: str,
    parameters: dict,
    orientation: int | None = None,
) -> tuple[np.ndarray, JobRecord]:
    request_id = submit(worker, tmp_path, pixels, filter_code, parameters, orientation)
    return wait_result(worker, request_id, filter_code)


def wait_result(worker: GpuWorker, request_id: str, filter_code: str) -> tuple[np.ndarray, JobRecord]:
    deadline = time.monotonic() + 20
    while time.monotonic() < deadline:
        job = worker.get(request_id)
        assert job is not None
        if job.status == JobStatus.SUCCEEDED:
            assert job.result_path is not None
            result = np.asarray(Image.open(job.result_path).convert("RGB"))
            return result, job
        if job.status in {JobStatus.FAILED, JobStatus.REJECTED}:
            pytest.fail(f"{filter_code} falló: {job.error_code} {job.error_message}")
        time.sleep(0.05)
    pytest.fail(f"{filter_code} no terminó en 20 segundos")


@pytest.mark.gpu
@pytest.mark.parametrize(
    ("filter_code", "parameters", "source", "expected"),
    [
        ("mean", {"radius": 1}, [10, 20, 30], [10, 20, 30]),
        ("sharpen", {"intensity": 1.0}, [10, 20, 30], [10, 20, 30]),
        ("laplacian", {"intensity": 1.0}, [10, 20, 30], [0, 0, 0]),
        ("thermal", {"intensity": 1.0}, [0, 0, 0], [0, 0, 127]),
        (
            "duotone",
            {"intensity": 1.0, "lowColor": "#001F54", "highColor": "#FFC629"},
            [0, 0, 0],
            [0, 31, 84],
        ),
        # 2x2: todo el lienzo cae en el marco (banda mínima de 2 px), que es azul UPS sólido.
        ("ups_prism", {"intensity": 1.0}, [0, 0, 0], [0, 87, 168]),
    ],
)
def test_known_uniform_input(
    gpu_worker: GpuWorker,
    tmp_path: Path,
    filter_code: str,
    parameters: dict,
    source: list[int],
    expected: list[int],
) -> None:
    pixels = np.tile(np.array(source, dtype=np.uint8), (2, 2, 1))
    result, job = run_filter(gpu_worker, tmp_path, pixels, filter_code, parameters)
    assert np.all(result == np.array(expected, dtype=np.uint8))
    assert job.metrics is not None
    assert job.metrics.width == 2 and job.metrics.height == 2
    assert job.metrics.threads_launched == 256
    assert job.metrics.gpu_time_ms >= 0


@pytest.mark.gpu
def test_exif_rotation_is_applied_before_the_kernel(gpu_worker: GpuWorker, tmp_path: Path) -> None:
    # Fila superior roja y resto negro; la orientación 6 exige girar 90 grados a la derecha.
    pixels = np.zeros((2, 3, 3), dtype=np.uint8)
    pixels[0, :, 0] = 200
    result, job = run_filter(gpu_worker, tmp_path, pixels, "sharpen", {"intensity": 0.0}, orientation=6)
    assert job.metrics is not None
    assert (job.metrics.width, job.metrics.height) == (2, 3)
    assert np.all(result[:, 1, 0] == 200) and np.all(result[:, 0] == 0)


@pytest.mark.gpu
def test_valdok_copies_the_head_over_the_face_and_nothing_else(
    gpu_worker: GpuWorker, tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    face = Face(100, 110, 60, 80, 0.0)
    monkeypatch.setattr(gpu_worker.face_detector, "detect", lambda image: [face])
    pixels = np.full((220, 200, 3), (10, 200, 30), dtype=np.uint8)

    result, job = run_filter(gpu_worker, tmp_path, pixels, "valdok", {"intensity": 1.0})

    assert np.all(result[:4] == pixels[:4]) and np.all(result[-4:] == pixels[-4:])
    center = result[int(round(110 - 80 * 0.08)), 100].astype(int)
    sprite = load_sprite()
    expected = sprite[int(HEAD_CENTER[1]), int(HEAD_CENTER[0]), :3].astype(int)
    assert np.abs(center - expected).max() <= 30
    assert job.metrics is not None and job.metrics.threads_launched == 256 * 13 * 14


@pytest.mark.gpu
def test_valdok_without_face_fails_and_the_next_job_recovers(gpu_worker: GpuWorker, tmp_path: Path) -> None:
    pixels = np.full((64, 64, 3), 120, dtype=np.uint8)
    with pytest.raises(pytest.fail.Exception, match="NO_FACE_DETECTED"):
        run_filter(gpu_worker, tmp_path, pixels, "valdok", {"intensity": 1.0})
    result, _ = run_filter(gpu_worker, tmp_path, pixels, "mean", {"radius": 1})
    assert np.all(result == 120)


@pytest.mark.gpu
def test_failure_before_launch_reports_no_metrics(gpu_worker: GpuWorker, tmp_path: Path) -> None:
    request_id = submit(gpu_worker, tmp_path, np.full((32, 32, 3), 90, dtype=np.uint8), "valdok", {"intensity": 1.0})
    deadline = time.monotonic() + 20
    while time.monotonic() < deadline:
        job = gpu_worker.get(request_id)
        assert job is not None
        if job.status == JobStatus.FAILED:
            assert job.error_code == "NO_FACE_DETECTED"
            assert job.metrics is None  # nunca se inventan métricas si el kernel no se lanzó
            return
        time.sleep(0.05)
    pytest.fail("valdok sin rostro no terminó")


def textured(height: int, width: int, low: int, high: int, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    return rng.integers(low, high + 1, size=(height, width, 3), dtype=np.uint8)


@pytest.mark.gpu
@pytest.mark.parametrize("filter_code", sorted(DEFAULTS))
def test_non_uniform_input_matches_reference_before_clipping(
    gpu_worker: GpuWorker, tmp_path: Path, filter_code: str
) -> None:
    # Contraste bajo (100..140): ningún valor de la referencia sale de [0,255], de modo que
    # la comparación se hace contra el valor matemático *antes* del recorte.
    pixels = textured(9, 13, 100, 140, seed=7)
    parameters = DEFAULTS[filter_code]
    expected = ref.reference(filter_code, pixels, parameters)
    assert expected.min() >= 0 and expected.max() <= 255, "la entrada no debe provocar recorte"
    result, job = run_filter(gpu_worker, tmp_path, pixels, filter_code, parameters)
    difference = np.abs(result.astype(np.int32) - np.trunc(expected).astype(np.int32))
    # Tolerancia de 1 nivel: float32 de CUDA (FMA) frente a numpy en el truncamiento.
    assert difference.max() <= 1, f"{filter_code}: diferencia máxima {difference.max()}"
    assert job.metrics is not None and (job.metrics.width, job.metrics.height) == (13, 9)


@pytest.mark.gpu
@pytest.mark.parametrize(("filter_code", "parameters"), [
    ("sharpen", {"intensity": 2.0}),
    ("laplacian", {"intensity": 2.0}),
])
def test_high_contrast_values_are_saturated(
    gpu_worker: GpuWorker, tmp_path: Path, filter_code: str, parameters: dict
) -> None:
    pixels = np.zeros((6, 6, 3), dtype=np.uint8)
    pixels[::2, ::2] = 250  # tablero: centros fuertes contra vecinos en cero
    expected = ref.reference(filter_code, pixels, parameters)
    assert expected.max() > 255, "la entrada debe superar 255 antes del recorte"
    if filter_code == "sharpen":
        assert expected.min() < 0, "nitidez también produce valores negativos"
    result, _ = run_filter(gpu_worker, tmp_path, pixels, filter_code, parameters)
    assert np.abs(result.astype(np.int32) - ref.to_u8(expected).astype(np.int32)).max() <= 1


@pytest.mark.gpu
def test_borders_replicate_and_grid_covers_non_multiple_sizes(gpu_worker: GpuWorker, tmp_path: Path) -> None:
    # 17x5 no es múltiplo de 16: el grid debe ser (2,1,1) y los hilos sobrantes no escriben.
    pixels = textured(5, 17, 0, 255, seed=3)
    result, job = run_filter(gpu_worker, tmp_path, pixels, "mean", {"radius": 2})
    expected = ref.to_u8(ref.mean(pixels, 2))
    assert np.array_equal(result, expected)
    metrics = job.metrics
    assert metrics is not None
    assert (metrics.grid_x, metrics.grid_y, metrics.grid_z) == (2, 1, 1)
    assert (metrics.block_x, metrics.block_y, metrics.block_z) == BLOCK
    assert metrics.threads_launched == 16 * 16 * 1 * 2 * 1 * 1 == 512
    assert metrics.threads_launched >= metrics.width * metrics.height


@pytest.mark.gpu
@pytest.mark.parametrize("filter_code", sorted(DEFAULTS))
def test_single_pixel_image(gpu_worker: GpuWorker, tmp_path: Path, filter_code: str) -> None:
    pixels = np.array([[[30, 140, 220]]], dtype=np.uint8)
    parameters = DEFAULTS[filter_code]
    result, job = run_filter(gpu_worker, tmp_path, pixels, filter_code, parameters)
    expected = ref.to_u8(ref.reference(filter_code, pixels, parameters))
    assert np.abs(result.astype(np.int32) - expected.astype(np.int32)).max() <= 1
    assert job.metrics is not None and job.metrics.threads_launched == 256


@pytest.mark.gpu
def test_ups_prism_region_and_blend_rule(gpu_worker: GpuWorker, tmp_path: Path) -> None:
    height, width, amount = 60, 80, 0.5
    pixels = textured(height, width, 0, 60, seed=11)  # foto oscura: el dorado debe seguir visible
    result, _ = run_filter(gpu_worker, tmp_path, pixels, "ups_prism", {"intensity": amount})
    blue_frame, gold_rule, interior = ref.ups_regions(width, height)
    band = max(2, min(width, height) // 20)
    assert band == 3 and blue_frame[0, 0] and gold_rule[band - 1, width // 2] and interior[band, band]

    source = pixels.astype(np.float32)
    # Marco: entrada*(1-a) + azul*a, sin depender de la luminancia.
    frame_expected = ref.to_u8(source * (1 - amount) + ref.BLUE * amount)
    assert np.abs(result[blue_frame].astype(int) - frame_expected[blue_frame].astype(int)).max() <= 1
    gold_expected = ref.to_u8(source * (1 - amount) + ref.GOLD * amount)
    assert np.abs(result[gold_rule].astype(int) - gold_expected[gold_rule].astype(int)).max() <= 1

    # Interior: franjas azul/dorado sombreadas con piso 0.45.
    full = ref.to_u8(ref.ups_prism(pixels, amount))
    assert np.abs(result.astype(int) - full.astype(int)).max() <= 1
    gold_stripes = interior & ~ref.ups_stripes(width, height)
    assert gold_stripes.any()
    assert result[gold_stripes][:, 0].mean() > result[gold_stripes][:, 2].mean() + 40, "el dorado no se ve"


@pytest.mark.gpu
def test_two_users_concurrent_jobs_keep_their_own_results(gpu_worker: GpuWorker, tmp_path: Path) -> None:
    user_a, user_b = str(uuid4()), str(uuid4())
    image_a = textured(40, 50, 0, 255, seed=21)
    image_b = textured(33, 47, 0, 255, seed=22)
    # Se encolan juntos antes de esperar: compiten por el mismo worker.
    request_a = submit(gpu_worker, tmp_path, image_a, "mean", {"radius": 2}, user_id=user_a)
    request_b = submit(gpu_worker, tmp_path, image_b, "ups_prism", {"intensity": 0.9}, user_id=user_b)
    result_a, job_a = wait_result(gpu_worker, request_a, "mean")
    result_b, job_b = wait_result(gpu_worker, request_b, "ups_prism")

    assert job_a.user_id == user_a and job_b.user_id == user_b
    assert Path(job_a.result_path).parent != Path(job_b.result_path).parent
    assert result_a.shape == image_a.shape and result_b.shape == image_b.shape
    assert np.array_equal(result_a, ref.to_u8(ref.mean(image_a, 2)))
    assert np.abs(result_b.astype(int) - ref.to_u8(ref.ups_prism(image_b, 0.9)).astype(int)).max() <= 1
    assert job_a.metrics.width == 50 and job_b.metrics.width == 47


def test_threads_use_all_six_dimensions() -> None:
    grid = launch_grid(1920, 1080)
    assert grid == (120, 68, 1)
    assert threads_launched((16, 16, 1), grid) == 16 * 16 * 1 * 120 * 68 * 1
    assert threads_launched((8, 8, 2), (3, 2, 2)) == 8 * 8 * 2 * 3 * 2 * 2
