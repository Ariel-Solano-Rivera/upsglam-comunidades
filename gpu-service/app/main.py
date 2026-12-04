from __future__ import annotations

import hmac
import logging
import shutil
import time
from pathlib import Path
from uuid import UUID

from fastapi import Depends, FastAPI, File, Form, Header, HTTPException, UploadFile, status
from fastapi.responses import FileResponse

from .config import settings
from .models import JobAccepted, JobRecord, JobResponse, JobStatus, ReadinessResponse
from .validation import ValidationError, parse_parameters, validate_filter, validate_image
from .worker import GpuWorker

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s %(message)s")
app = FastAPI(
    title="UPSGlam GPU Service",
    version="1.0.0",
    docs_url=None,
    redoc_url=None,
    openapi_url=None,
)
worker = GpuWorker(settings.queue_capacity, settings.result_ttl_seconds)


@app.on_event("startup")
def startup() -> None:
    settings.job_root.mkdir(parents=True, exist_ok=True)
    cutoff = time.time() - settings.result_ttl_seconds
    for path in settings.job_root.iterdir():
        try:
            if path.is_dir() and path.stat().st_mtime < cutoff:
                shutil.rmtree(path, ignore_errors=True)
        except OSError:
            logging.getLogger("upsglam.gpu").warning("cleanup.skipped path=%s", path)
    worker.start()


def require_internal_token(x_internal_token: str = Header(default="")) -> None:
    if not hmac.compare_digest(x_internal_token, settings.internal_token):
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail={"code": "AUTH_REQUIRED", "message": "Token interno inválido"})


@app.get("/health")
def health() -> dict[str, str]:
    return {"status": "up"}


@app.get("/ready", response_model=ReadinessResponse)
def ready(_: None = Depends(require_internal_token)) -> ReadinessResponse:
    is_ready, error = worker.readiness()
    response = ReadinessResponse(
        ready=is_ready,
        gpu_name=worker.gpu_name,
        cuda_driver_version=worker.driver_version,
        queue_size=worker._queue.qsize(),
        queue_capacity=worker.capacity,
        error=error,
    )
    if not is_ready:
        raise HTTPException(status_code=status.HTTP_503_SERVICE_UNAVAILABLE, detail=response.model_dump())
    return response


# Función síncrona a propósito: FastAPI la ejecuta en su pool de hilos, de modo que la
# verificación de Pillow y la escritura en disco no bloquean el event loop.
@app.post("/v1/jobs", response_model=JobAccepted, status_code=status.HTTP_202_ACCEPTED)
def create_job(
    request_id: str = Form(alias="requestId"),
    user_id: str = Form(alias="userId"),
    filter_code: str = Form(alias="filter"),
    parameters_raw: str | None = Form(default=None, alias="parameters"),
    image: UploadFile = File(),
    _: None = Depends(require_internal_token),
) -> JobAccepted:
    try:
        UUID(request_id)
        UUID(user_id)
    except ValueError as exc:
        raise HTTPException(status_code=422, detail={"code": "INVALID_IDENTIFIER", "message": "requestId y userId deben ser UUID"}) from exc
    content = image.file.read(settings.max_image_bytes + 1)
    try:
        image_format, _, _ = validate_image(
            content, settings.max_image_bytes, settings.max_image_width, settings.max_image_height
        )
        parameters = validate_filter(filter_code, parse_parameters(parameters_raw))
    except ValidationError as exc:
        raise HTTPException(status_code=422, detail={"code": exc.code, "message": str(exc)}) from exc
    suffix = {"JPEG": ".jpg", "PNG": ".png", "WEBP": ".webp"}[image_format]
    job_dir = settings.job_root / request_id
    if job_dir.exists():
        raise HTTPException(status_code=409, detail={"code": "CONFLICT", "message": "requestId ya existe"})
    try:
        job_dir.mkdir(parents=False)
    except FileExistsError as exc:
        raise HTTPException(status_code=409, detail={"code": "CONFLICT", "message": "requestId ya existe"}) from exc
    input_path = job_dir / f"original{suffix}"
    try:
        input_path.write_bytes(content)
    except OSError as exc:
        shutil.rmtree(job_dir, ignore_errors=True)
        raise HTTPException(status_code=507, detail={"code": "STORAGE_UNAVAILABLE", "message": "No se pudo guardar el archivo temporal"}) from exc
    record = JobRecord(
        request_id=request_id,
        user_id=user_id,
        filter_code=filter_code,
        parameters=parameters,
        status=JobStatus.QUEUED,
        input_path=str(input_path),
    )
    try:
        worker.enqueue(record)
    except RuntimeError as exc:
        shutil.rmtree(job_dir, ignore_errors=True)
        raise HTTPException(status_code=503, detail={"code": "GPU_UNAVAILABLE", "message": str(exc)}) from exc
    except OverflowError as exc:
        shutil.rmtree(job_dir, ignore_errors=True)
        logging.getLogger("upsglam.gpu").warning("job.rejected requestId=%s code=QUEUE_FULL", request_id)
        raise HTTPException(status_code=429, detail={"code": "QUEUE_FULL", "message": str(exc)}) from exc
    except KeyError as exc:
        shutil.rmtree(job_dir, ignore_errors=True)
        raise HTTPException(status_code=409, detail={"code": "CONFLICT", "message": "requestId ya existe"}) from exc
    return JobAccepted(request_id=request_id, status=JobStatus.QUEUED)


@app.get("/v1/jobs/{request_id}", response_model=JobResponse)
def get_job(request_id: str, _: None = Depends(require_internal_token)) -> JobResponse:
    job = worker.get(request_id)
    if job is None:
        raise HTTPException(status_code=404, detail={"code": "RESOURCE_NOT_FOUND", "message": "Solicitud inexistente"})
    return JobResponse(
        request_id=job.request_id,
        status=job.status,
        filter_code=job.filter_code,
        metrics=job.metrics,
        error_code=job.error_code,
        error_message=job.error_message,
        result_url=f"/v1/jobs/{request_id}/result" if job.status == JobStatus.SUCCEEDED else None,
        created_at=job.created_at,
        started_at=job.started_at,
        finished_at=job.finished_at,
    )


@app.get("/v1/jobs/{request_id}/result", response_class=FileResponse)
def get_result(request_id: str, _: None = Depends(require_internal_token)) -> FileResponse:
    job = worker.get(request_id)
    if job is None:
        raise HTTPException(status_code=404, detail={"code": "RESOURCE_NOT_FOUND", "message": "Solicitud inexistente"})
    if job.status != JobStatus.SUCCEEDED or not job.result_path or not Path(job.result_path).is_file():
        raise HTTPException(status_code=409, detail={"code": "RESULT_NOT_READY", "message": "El resultado todavía no está disponible"})
    return FileResponse(job.result_path, media_type="image/png", filename=f"{request_id}.png")


@app.delete("/v1/jobs/{request_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_job(request_id: str, _: None = Depends(require_internal_token)) -> None:
    try:
        discarded = worker.discard(request_id)
    except KeyError as exc:
        raise HTTPException(status_code=404, detail={"code": "RESOURCE_NOT_FOUND", "message": "Solicitud inexistente"}) from exc
    if not discarded:
        raise HTTPException(status_code=409, detail={"code": "CONFLICT", "message": "El trabajo todavía no termina"})
