from io import BytesIO

import pytest
from PIL import Image

from app.validation import ValidationError, parse_parameters, validate_filter, validate_image


def image_bytes(size=(3, 2), image_format="PNG") -> bytes:
    output = BytesIO()
    Image.new("RGB", size, color=(10, 20, 30)).save(output, format=image_format)
    return output.getvalue()


def test_validates_real_image_signature_and_dimensions() -> None:
    assert validate_image(image_bytes(), 100_000, 10, 10) == ("PNG", 3, 2)


def test_rejects_invalid_file() -> None:
    with pytest.raises(ValidationError, match="no es una imagen") as error:
        validate_image(b"not-an-image", 100, 10, 10)
    assert error.value.code == "INVALID_FILE"


@pytest.mark.parametrize("filter_code", ["mean", "sharpen", "laplacian", "thermal", "duotone", "ups_prism"])
def test_six_filters_have_valid_defaults(filter_code: str) -> None:
    assert validate_filter(filter_code, {})


def test_rejects_unknown_parameters() -> None:
    with pytest.raises(ValidationError) as error:
        validate_filter("mean", {"radius": 1, "invented": True})
    assert error.value.code == "INVALID_FILTER_PARAMETERS"


def test_parameters_must_be_json_object() -> None:
    with pytest.raises(ValidationError):
        parse_parameters("[]")
