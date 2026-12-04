from __future__ import annotations

import json
import re
from io import BytesIO
from typing import Any

from PIL import Image, UnidentifiedImageError


ALLOWED_FORMATS = {"JPEG", "PNG", "WEBP"}
HEX_COLOR = re.compile(r"#[0-9A-Fa-f]{6}")
FILTERS: dict[str, dict[str, tuple[float, float] | set[int] | str]] = {
    "mean": {"radius": {1, 2}},
    "sharpen": {"intensity": (0.0, 2.0)},
    "laplacian": {"intensity": (0.0, 2.0)},
    "thermal": {"intensity": (0.0, 1.0)},
    "duotone": {"intensity": (0.0, 1.0), "lowColor": "hex", "highColor": "hex"},
    "ups_prism": {"intensity": (0.0, 1.0)},
    "valdok": {"intensity": (0.0, 1.0)},
}


class ValidationError(ValueError):
    def __init__(self, code: str, message: str):
        super().__init__(message)
        self.code = code


def parse_parameters(raw: str | None) -> dict[str, Any]:
    if not raw:
        return {}
    try:
        parsed = json.loads(raw)
    except json.JSONDecodeError as exc:
        raise ValidationError("INVALID_FILTER_PARAMETERS", "parameters debe ser JSON válido") from exc
    if not isinstance(parsed, dict):
        raise ValidationError("INVALID_FILTER_PARAMETERS", "parameters debe ser un objeto JSON")
    return parsed


def validate_filter(filter_code: str, parameters: dict[str, Any]) -> dict[str, Any]:
    schema = FILTERS.get(filter_code)
    if schema is None:
        raise ValidationError("INVALID_FILTER", f"Filtro desconocido: {filter_code}")

    defaults: dict[str, dict[str, Any]] = {
        "mean": {"radius": 1},
        "sharpen": {"intensity": 1.0},
        "laplacian": {"intensity": 1.0},
        "thermal": {"intensity": 1.0},
        "duotone": {"intensity": 1.0, "lowColor": "#001F54", "highColor": "#FFC629"},
        "ups_prism": {"intensity": 0.75},
        "valdok": {"intensity": 1.0},
    }
    normalized = defaults[filter_code] | parameters
    unknown = set(normalized) - set(schema)
    if unknown:
        raise ValidationError("INVALID_FILTER_PARAMETERS", f"Parámetros no permitidos: {sorted(unknown)}")

    for name, rule in schema.items():
        value = normalized.get(name)
        if isinstance(rule, set):
            # bool es subclase de int en Python: True == 1 no debe aceptarse como radio.
            if isinstance(value, bool) or not isinstance(value, int) or value not in rule:
                raise ValidationError("INVALID_FILTER_PARAMETERS", f"{name} debe ser uno de {sorted(rule)}")
        elif rule == "hex":
            # fullmatch evita que int(..., 16) acepte "#12_345" o espacios.
            if not isinstance(value, str) or not HEX_COLOR.fullmatch(value):
                raise ValidationError("INVALID_FILTER_PARAMETERS", f"{name} debe usar formato #RRGGBB")
        else:
            lower, upper = rule
            if isinstance(value, bool) or not isinstance(value, (int, float)) or not lower <= float(value) <= upper:
                raise ValidationError("INVALID_FILTER_PARAMETERS", f"{name} debe estar entre {lower} y {upper}")
    return normalized


def validate_image(content: bytes, max_bytes: int, max_width: int, max_height: int) -> tuple[str, int, int]:
    if len(content) > max_bytes:
        raise ValidationError("IMAGE_TOO_LARGE", f"El archivo supera {max_bytes} bytes")
    try:
        with Image.open(BytesIO(content)) as image:
            image.verify()
        with Image.open(BytesIO(content)) as image:
            image_format = image.format or ""
            width, height = image.size
    except (UnidentifiedImageError, OSError) as exc:
        raise ValidationError("INVALID_FILE", "El contenido no es una imagen válida") from exc
    if image_format not in ALLOWED_FORMATS:
        raise ValidationError("INVALID_FILE", f"Formato real no permitido: {image_format}")
    if width < 1 or height < 1 or width > max_width or height > max_height:
        raise ValidationError("IMAGE_TOO_LARGE", f"Dimensiones no permitidas: {width}x{height}")
    return image_format, width, height


def hex_to_rgb(value: str) -> tuple[int, int, int]:
    return tuple(int(value[index:index + 2], 16) for index in (1, 3, 5))  # type: ignore[return-value]
