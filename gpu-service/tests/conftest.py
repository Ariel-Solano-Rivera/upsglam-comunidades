import os
import tempfile

# La configuración se lee al importar app.main; las pruebas REST usan valores locales.
os.environ.setdefault("GPU_INTERNAL_TOKEN", "test-only-token-12345678901234567890")
os.environ.setdefault("GPU_JOB_ROOT", tempfile.mkdtemp(prefix="upsglam-jobs-"))
os.environ.setdefault("GPU_MAX_IMAGE_BYTES", str(64 * 1024))
os.environ.setdefault("GPU_MAX_IMAGE_WIDTH", "256")
os.environ.setdefault("GPU_MAX_IMAGE_HEIGHT", "256")
