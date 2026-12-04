FROM nvidia/cuda:13.2.0-devel-ubuntu24.04 AS base

ENV DEBIAN_FRONTEND=noninteractive \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    HOME=/tmp \
    PYCUDA_CACHE_DIR=/tmp/pycuda

RUN apt-get update \
    && apt-get install -y --no-install-recommends python3 python3-dev python3-pip python3-venv build-essential \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY gpu-service/requirements.txt ./requirements.txt
RUN python3 -m pip install --break-system-packages -r requirements.txt

COPY gpu-service/app ./app
# YOLOv8n-face (akanametov/yolo-face 1.0.0, GPL-3.0); versionado para no depender de la red.
COPY gpu-service/models/yolov8n-face.onnx ./app/assets/yolov8n-face.onnx
COPY valdok/valdok_neutro.png ./app/assets/valdok.png

RUN mkdir -p /data/jobs /tmp/pycuda && chown -R 65532:65532 /data /app /tmp/pycuda

FROM base AS test
COPY gpu-service/requirements-test.txt ./requirements-test.txt
RUN python3 -m pip install --break-system-packages -r requirements-test.txt
COPY gpu-service/tests ./tests
COPY gpu-service/pytest.ini ./pytest.ini
USER 65532:65532
CMD ["python3", "-m", "pytest", "-q"]

FROM base AS runtime
USER 65532:65532

EXPOSE 8000
HEALTHCHECK --interval=15s --timeout=4s --start-period=45s --retries=4 \
  CMD ["python3", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/health', timeout=3)"]

CMD ["python3", "-m", "uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
