"""Localización de rostros con YOLOv8-face y encaje de la cabeza de Valdok.

La red solo responde *dónde* hay rostros y se ejecuta en CPU con ONNX Runtime. Ningún
píxel del resultado se calcula aquí: la composición completa la hace el kernel
`valdok_filter` en la GPU.
"""

from __future__ import annotations

import math
from dataclasses import dataclass
from pathlib import Path

import numpy as np
from PIL import Image

ASSETS = Path(__file__).with_name("assets")
MODEL_PATH = ASSETS / "yolov8n-face.onnx"
SPRITE_PATH = ASSETS / "valdok.png"

INPUT_SIZE = 640
MIN_CONFIDENCE = 0.35
MAX_FACES = 32

# Cabeza de Valdok dentro de valdok.png (366x352), sin contar las orejas.
HEAD_CENTER = (187.0, 180.0)
HEAD_WIDTH = 295.0
HEAD_HEIGHT = 304.0
# La caja de YOLO va de cejas a mentón; la cabeza también debe tapar frente, pelo y mejillas.
WIDTH_COVERAGE = 1.6
HEIGHT_COVERAGE = 1.45
UPWARD_SHIFT = 0.08


class FaceError(RuntimeError):
    def __init__(self, code: str, message: str):
        super().__init__(message)
        self.code = code


@dataclass(frozen=True)
class Face:
    center_x: float
    center_y: float
    width: float
    height: float
    angle: float  # radianes; positivo en sentido horario (eje Y hacia abajo)


class FaceDetector:
    def __init__(self, model_path: Path = MODEL_PATH):
        self._model_path = model_path
        self._session = None

    def load(self) -> None:
        if self._session is not None:
            return
        try:
            import onnxruntime

            options = onnxruntime.SessionOptions()
            options.intra_op_num_threads = 4
            options.log_severity_level = 3
            self._session = onnxruntime.InferenceSession(
                str(self._model_path), options, providers=["CPUExecutionProvider"]
            )
        except Exception as exc:
            raise FaceError("FACE_MODEL_UNAVAILABLE", f"No se pudo cargar YOLOv8-face: {exc}"[:500]) from exc

    def detect(self, rgb: np.ndarray) -> list[Face]:
        self.load()
        height, width, _ = rgb.shape
        scale = min(INPUT_SIZE / width, INPUT_SIZE / height)
        resized = (max(1, round(width * scale)), max(1, round(height * scale)))
        offset = ((INPUT_SIZE - resized[0]) // 2, (INPUT_SIZE - resized[1]) // 2)
        canvas = Image.new("RGB", (INPUT_SIZE, INPUT_SIZE), (114, 114, 114))
        canvas.paste(Image.fromarray(rgb).resize(resized, Image.Resampling.BILINEAR), offset)
        tensor = np.asarray(canvas, dtype=np.float32).transpose(2, 0, 1)[None] / 255.0
        rows = self._session.run(None, {"images": tensor})[0][0]  # type: ignore[union-attr]
        return parse_faces(rows, scale, offset)


def parse_faces(rows: np.ndarray, scale: float, offset: tuple[int, int]) -> list[Face]:
    """Convierte filas `x1,y1,x2,y2,conf,clase,5*(x,y,conf)` a coordenadas de la imagen.

    El modelo ya incluye NMS. Se ordenan de menor a mayor para que el rostro más cercano
    se dibuje encima.
    """
    faces = []
    for row in rows[rows[:, 4] >= MIN_CONFIDENCE][:MAX_FACES]:
        x1, x2 = ((row[[0, 2]] - offset[0]) / scale).tolist()
        y1, y2 = ((row[[1, 3]] - offset[1]) / scale).tolist()
        if x2 - x1 < 2 or y2 - y1 < 2:
            continue
        left_eye, right_eye = row[6:8], row[9:11]
        dx, dy = (right_eye - left_eye).tolist()
        # En un perfil los ojos casi coinciden y su ángulo no es fiable.
        eyes_apart = math.hypot(dx, dy) / scale >= 0.2 * (x2 - x1)
        angle = math.atan2(dy, dx) if eyes_apart else 0.0
        faces.append(Face((x1 + x2) / 2, (y1 + y2) / 2, x2 - x1, y2 - y1, angle))
    return sorted(faces, key=lambda face: face.width * face.height)


def sprite_transforms(faces: list[Face]) -> np.ndarray:
    """Por rostro: centro destino y rotación inversa dividida por la escala (float32, Nx4)."""
    result = np.empty((len(faces), 4), dtype=np.float32)
    for index, face in enumerate(faces):
        scale = max(face.width * WIDTH_COVERAGE / HEAD_WIDTH, face.height * HEIGHT_COVERAGE / HEAD_HEIGHT)
        shift = face.height * UPWARD_SHIFT
        result[index] = (
            face.center_x + shift * math.sin(face.angle),
            face.center_y - shift * math.cos(face.angle),
            math.cos(face.angle) / scale,
            math.sin(face.angle) / scale,
        )
    return result


def load_sprite(path: Path = SPRITE_PATH) -> np.ndarray:
    try:
        with Image.open(path) as image:
            sprite = np.array(image.convert("RGBA"), dtype=np.uint8)
    except OSError as exc:
        raise FaceError("FACE_MODEL_UNAVAILABLE", f"No se pudo leer la imagen de Valdok: {exc}"[:500]) from exc
    sprite[sprite[..., 3] < 16] = 0  # ruido casi transparente del recorte
    return np.ascontiguousarray(sprite)
