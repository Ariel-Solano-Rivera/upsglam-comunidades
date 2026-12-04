"""Referencias numpy de los seis filtros, independientes de CUDA.

Cada función devuelve los valores *antes del recorte* (float) para poder compararlos con
la definición matemática; `to_u8` aplica el mismo recorte y truncamiento que `clip_u8` del
kernel. Las operaciones se hacen en float32, en el mismo orden que el código CUDA.
"""

from __future__ import annotations

import numpy as np

BLUE = np.array([0.0, 87.0, 168.0], dtype=np.float32)
GOLD = np.array([255.0, 198.0, 41.0], dtype=np.float32)


def to_u8(values: np.ndarray) -> np.ndarray:
    """Equivale a clip_u8: satura a [0,255] y trunca hacia cero."""
    return np.clip(values, 0, 255).astype(np.uint8)


def _neighbours(image: np.ndarray) -> tuple[np.ndarray, ...]:
    """Vecinos izquierdo, derecho, arriba y abajo con borde replicado (clamp)."""
    padded = np.pad(image.astype(np.int32), ((1, 1), (1, 1), (0, 0)), mode="edge")
    return padded[1:-1, :-2], padded[1:-1, 2:], padded[:-2, 1:-1], padded[2:, 1:-1]


def luminance(image: np.ndarray) -> np.ndarray:
    rgb = image.astype(np.float32)
    weighted = (np.float32(0.2126) * rgb[..., 0] + np.float32(0.7152) * rgb[..., 1]
                + np.float32(0.0722) * rgb[..., 2])
    return weighted / np.float32(255.0)


def mean(image: np.ndarray, radius: int) -> np.ndarray:
    padded = np.pad(image.astype(np.int32), ((radius, radius), (radius, radius), (0, 0)), mode="edge")
    height, width, _ = image.shape
    total = np.zeros(image.shape, dtype=np.int32)
    for dy in range(2 * radius + 1):
        for dx in range(2 * radius + 1):
            total += padded[dy:dy + height, dx:dx + width]
    # División entera de C: el kernel trunca, no redondea.
    return (total // (2 * radius + 1) ** 2).astype(np.float32)


def sharpen(image: np.ndarray, amount: float) -> np.ndarray:
    left, right, up, down = _neighbours(image)
    center = image.astype(np.float32)
    cross = (left + right + up + down).astype(np.float32)
    return center + np.float32(amount) * (np.float32(4.0) * center - cross)


def laplacian(image: np.ndarray, amount: float) -> np.ndarray:
    left, right, up, down = _neighbours(image)
    center = image.astype(np.float32)
    lap = np.float32(4.0) * center - left - right - up - down
    return np.abs(lap.astype(np.float32)) * np.float32(amount)


def _blend(image: np.ndarray, color: np.ndarray, amount: float) -> np.ndarray:
    a = np.float32(amount)
    return image.astype(np.float32) * (np.float32(1.0) - a) + color * a


def thermal(image: np.ndarray, amount: float) -> np.ndarray:
    t = luminance(image)[..., None]
    centers = np.array([3.0, 2.0, 1.0], dtype=np.float32)
    ramp = np.clip(np.float32(1.5) - np.abs(np.float32(4.0) * t - centers), 0.0, 1.0)
    # thermal_color devuelve clip_u8(...): el color ya llega truncado a entero.
    color = to_u8(np.float32(255.0) * ramp).astype(np.float32)
    return _blend(image, color, amount)


def duotone(image: np.ndarray, amount: float, low: tuple[int, int, int], high: tuple[int, int, int]) -> np.ndarray:
    t = luminance(image)[..., None]
    low_v = np.array(low, dtype=np.float32)
    high_v = np.array(high, dtype=np.float32)
    return _blend(image, low_v + (high_v - low_v) * t, amount)


def ups_regions(width: int, height: int) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Máscaras booleanas (marco azul, filete dorado, interior) del efecto UPS Prisma."""
    band = max(2, min(width, height) // 20)
    rule = max(1, band // 3)
    ys, xs = np.mgrid[0:height, 0:width]
    d = np.minimum(np.minimum(xs, ys), np.minimum(width - 1 - xs, height - 1 - ys))
    frame = d < band
    gold_rule = frame & (d >= band - rule)
    return frame & ~gold_rule, gold_rule, ~frame


def ups_stripes(width: int, height: int) -> np.ndarray:
    """True donde la franja diagonal interior es azul; False donde es dorada."""
    period = max(8, width // 24)
    ys, xs = np.mgrid[0:height, 0:width]
    return ((xs + ys) // period) % 2 == 0


def ups_prism(image: np.ndarray, amount: float) -> np.ndarray:
    height, width, _ = image.shape
    blue_frame, gold_rule, interior = ups_regions(width, height)
    blue_stripe = ups_stripes(width, height)
    shade = (np.float32(0.45) + np.float32(0.55) * luminance(image))[..., None]
    color = np.where(blue_stripe[..., None], BLUE, GOLD) * shade
    color = np.where(blue_frame[..., None], BLUE, color)
    color = np.where(gold_rule[..., None], GOLD, color)
    assert np.all(blue_frame | gold_rule | interior)
    return _blend(image, color.astype(np.float32), amount)


def reference(filter_code: str, image: np.ndarray, parameters: dict) -> np.ndarray:
    if filter_code == "mean":
        return mean(image, parameters["radius"])
    if filter_code == "sharpen":
        return sharpen(image, parameters["intensity"])
    if filter_code == "laplacian":
        return laplacian(image, parameters["intensity"])
    if filter_code == "thermal":
        return thermal(image, parameters["intensity"])
    if filter_code == "duotone":
        def rgb(value: str) -> tuple[int, int, int]:
            return tuple(int(value[i:i + 2], 16) for i in (1, 3, 5))  # type: ignore[return-value]
        return duotone(image, parameters["intensity"], rgb(parameters["lowColor"]), rgb(parameters["highColor"]))
    if filter_code == "ups_prism":
        return ups_prism(image, parameters["intensity"])
    raise ValueError(filter_code)
