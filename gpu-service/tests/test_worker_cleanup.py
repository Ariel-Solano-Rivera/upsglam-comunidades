from datetime import datetime, timedelta, timezone

from app.models import JobRecord, JobStatus
from app.worker import GpuWorker


def test_cleanup_removes_only_expired_terminal_jobs(tmp_path):
    expired_dir = tmp_path / "expired"
    active_dir = tmp_path / "active"
    expired_dir.mkdir()
    active_dir.mkdir()
    expired_input = expired_dir / "original.png"
    active_input = active_dir / "original.png"
    expired_input.write_bytes(b"expired")
    active_input.write_bytes(b"active")

    worker = GpuWorker(capacity=2, result_ttl_seconds=60)
    old = datetime.now(timezone.utc) - timedelta(minutes=2)
    worker.jobs["expired"] = JobRecord(
        request_id="expired",
        user_id="user-a",
        filter_code="mean",
        status=JobStatus.FAILED,
        input_path=str(expired_input),
        updated_at=old,
    )
    worker.jobs["active"] = JobRecord(
        request_id="active",
        user_id="user-b",
        filter_code="mean",
        status=JobStatus.PROCESSING,
        input_path=str(active_input),
        updated_at=old,
    )

    worker.cleanup_expired()

    assert "expired" not in worker.jobs
    assert not expired_dir.exists()
    assert "active" in worker.jobs
    assert active_dir.exists()


def test_discard_removes_terminal_job_but_keeps_running_one(tmp_path):
    worker = GpuWorker(capacity=2, result_ttl_seconds=60)
    for name, state in (("done", JobStatus.SUCCEEDED), ("running", JobStatus.PROCESSING)):
        directory = tmp_path / name
        directory.mkdir()
        source = directory / "original.png"
        source.write_bytes(b"data")
        worker.jobs[name] = JobRecord(
            request_id=name, user_id="user-a", filter_code="mean", status=state, input_path=str(source)
        )

    assert worker.discard("done") is True
    assert worker.discard("running") is False

    assert "done" not in worker.jobs and not (tmp_path / "done").exists()
    assert "running" in worker.jobs and (tmp_path / "running").exists()
