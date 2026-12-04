"""Contrato REST del servicio GPU sin depender de CUDA.

El cliente se crea sin `with`, así que no se ejecuta el arranque ni se crea un contexto
CUDA: las validaciones deben responder antes de llegar a la cola, y una solicitud válida
debe recibir el diagnóstico GPU_UNAVAILABLE en vez de un éxito simulado.
"""

from __future__ import annotations

import json
import os
from io import BytesIO
from uuid import uuid4

import pytest
from fastapi.testclient import TestClient
from PIL import Image

from app.main import app
from app.models import JobRecord, JobStatus
from app.worker import GpuWorker

TOKEN = os.environ["GPU_INTERNAL_TOKEN"]
client = TestClient(app)


def png(size=(8, 8), color=(10, 20, 30)) -> bytes:
    output = BytesIO()
    Image.new("RGB", size, color=color).save(output, format="PNG")
    return output.getvalue()


def post_job(content: bytes, filter_code="mean", parameters=None, token=TOKEN, request_id=None):
    return client.post(
        "/v1/jobs",
        headers={"X-Internal-Token": token},
        data={
            "requestId": request_id or str(uuid4()),
            "userId": str(uuid4()),
            "filter": filter_code,
            "parameters": json.dumps(parameters or {}),
        },
        files={"image": ("upload.bin", content, "application/octet-stream")},
    )


def error_code(response) -> str:
    return response.json()["detail"]["code"]


def test_health_is_public() -> None:
    assert client.get("/health").json() == {"status": "up"}


def test_internal_token_is_required() -> None:
    response = post_job(png(), token="wrong-token-wrong-token-wrong-token")
    assert response.status_code == 401 and error_code(response) == "AUTH_REQUIRED"


def test_invalid_file_is_rejected_by_content_not_extension() -> None:
    response = post_job(b"%PDF-1.7 esto no es una imagen")
    assert response.status_code == 422 and error_code(response) == "INVALID_FILE"


def test_gif_signature_is_not_an_allowed_format() -> None:
    output = BytesIO()
    Image.new("RGB", (4, 4)).save(output, format="GIF")
    response = post_job(output.getvalue())
    assert response.status_code == 422 and error_code(response) == "INVALID_FILE"


def test_file_over_byte_limit_is_rejected() -> None:
    noisy = Image.frombytes("RGB", (200, 200), os.urandom(200 * 200 * 3))
    output = BytesIO()
    noisy.save(output, format="PNG")
    assert len(output.getvalue()) > 64 * 1024
    response = post_job(output.getvalue())
    assert response.status_code == 422 and error_code(response) == "IMAGE_TOO_LARGE"


def test_dimensions_over_limit_are_rejected() -> None:
    response = post_job(png(size=(300, 10)))
    assert response.status_code == 422 and error_code(response) == "IMAGE_TOO_LARGE"


def test_unknown_filter_is_rejected() -> None:
    response = post_job(png(), filter_code="sepia")
    assert response.status_code == 422 and error_code(response) == "INVALID_FILTER"


@pytest.mark.parametrize(("filter_code", "parameters"), [
    ("mean", {"radius": 3}),
    ("mean", {"radius": True}),
    ("mean", {"radius": 1.5}),
    ("sharpen", {"intensity": 9}),
    ("sharpen", {"intensity": "1"}),
    ("duotone", {"lowColor": "#12_345"}),
    ("duotone", {"highColor": "red"}),
    ("ups_prism", {"intensity": 0.5, "logo": True}),
])
def test_parameters_outside_the_allowed_schema_are_rejected(filter_code: str, parameters: dict) -> None:
    response = post_job(png(), filter_code=filter_code, parameters=parameters)
    assert response.status_code == 422 and error_code(response) == "INVALID_FILTER_PARAMETERS"


def test_malformed_identifiers_are_rejected() -> None:
    response = post_job(png(), request_id="../../etc/passwd")
    assert response.status_code == 422 and error_code(response) == "INVALID_IDENTIFIER"


def test_without_cuda_a_valid_job_gets_a_clear_diagnostic_not_a_fake_success() -> None:
    # El worker de app.main no arrancó en esta prueba: equivale a no tener contexto CUDA.
    response = post_job(png(), filter_code="ups_prism", parameters={"intensity": 0.75})
    assert response.status_code == 503 and error_code(response) == "GPU_UNAVAILABLE"


def test_unknown_job_is_not_found() -> None:
    response = client.get(f"/v1/jobs/{uuid4()}", headers={"X-Internal-Token": TOKEN})
    assert response.status_code == 404 and error_code(response) == "RESOURCE_NOT_FOUND"


def test_queue_rejects_when_capacity_is_reached(tmp_path) -> None:
    worker = GpuWorker(capacity=1, result_ttl_seconds=60)
    worker._ready.set()  # simula un contexto listo sin lanzar el hilo CUDA

    def job() -> JobRecord:
        return JobRecord(request_id=str(uuid4()), user_id=str(uuid4()), filter_code="mean",
                         status=JobStatus.QUEUED, input_path=str(tmp_path / "original.png"))

    first = job()
    worker.enqueue(first)
    with pytest.raises(OverflowError):
        worker.enqueue(job())
    with pytest.raises(KeyError):
        worker.enqueue(first)
    assert list(worker.jobs) == [first.request_id]
