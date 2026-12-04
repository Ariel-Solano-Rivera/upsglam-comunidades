from __future__ import annotations

import time
from datetime import datetime, timezone
from enum import StrEnum
from typing import Any

from pydantic import BaseModel, Field


class JobStatus(StrEnum):
    QUEUED = "queued"
    PROCESSING = "processing"
    SUCCEEDED = "succeeded"
    FAILED = "failed"
    REJECTED = "rejected"


class GpuMetrics(BaseModel):
    filter_code: str
    width: int
    height: int
    block_x: int
    block_y: int
    block_z: int = 1
    grid_x: int
    grid_y: int
    grid_z: int = 1
    threads_launched: int
    gpu_time_ms: float


class JobRecord(BaseModel):
    request_id: str
    user_id: str
    filter_code: str
    parameters: dict[str, Any] = Field(default_factory=dict)
    status: JobStatus
    input_path: str
    result_path: str | None = None
    metrics: GpuMetrics | None = None
    error_code: str | None = None
    error_message: str | None = None
    created_at: datetime = Field(default_factory=lambda: datetime.now(timezone.utc))
    updated_at: datetime = Field(default_factory=lambda: datetime.now(timezone.utc))
    # Reloj monotónico para medir la espera en cola: el reloj de pared puede ajustarse.
    enqueued_monotonic: float = Field(default_factory=time.monotonic)
    started_at: datetime | None = None
    finished_at: datetime | None = None


class JobAccepted(BaseModel):
    request_id: str
    status: JobStatus


class JobResponse(BaseModel):
    request_id: str
    status: JobStatus
    filter_code: str
    metrics: GpuMetrics | None = None
    error_code: str | None = None
    error_message: str | None = None
    result_url: str | None = None
    # Marcas del servicio GPU: separan la espera en cola de la ejecución.
    created_at: datetime | None = None
    started_at: datetime | None = None
    finished_at: datetime | None = None


class ReadinessResponse(BaseModel):
    ready: bool
    gpu_name: str | None = None
    cuda_driver_version: int | None = None
    queue_size: int
    queue_capacity: int
    error: str | None = None
