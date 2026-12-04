from pathlib import Path

from pydantic import Field
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_prefix="GPU_", extra="ignore")

    internal_token: str = Field(min_length=32)
    queue_capacity: int = Field(default=8, ge=1, le=1024)
    job_root: Path = Path("/data/jobs")
    max_image_bytes: int = Field(default=10 * 1024 * 1024, ge=1024)
    max_image_width: int = Field(default=4096, ge=1, le=16384)
    max_image_height: int = Field(default=4096, ge=1, le=16384)
    result_ttl_seconds: int = Field(default=3600, ge=60)


settings = Settings()  # type: ignore[call-arg]
