from __future__ import annotations

import math
from pathlib import Path

import numpy as np
import pytest

from app.faces import HEAD_CENTER, HEAD_HEIGHT, HEAD_WIDTH, Face, FaceDetector, FaceError, load_sprite, parse_faces, sprite_transforms


def detection(box, confidence=0.9, left_eye=(30.0, 40.0), right_eye=(70.0, 40.0)) -> list[float]:
    points = [left_eye, right_eye, (50, 60), (35, 80), (65, 80)]
    return [*box, confidence, 0.0, *(value for x, y in points for value in (x, y, 0.9))]


def test_parse_undoes_letterbox_and_discards_low_confidence() -> None:
    rows = np.array([detection((100, 60, 300, 260)), detection((0, 0, 50, 50), confidence=0.1)], dtype=np.float32)
    faces = parse_faces(rows, scale=2.0, offset=(0, 20))
    assert len(faces) == 1
    assert (faces[0].center_x, faces[0].center_y) == (100, 70)
    assert (faces[0].width, faces[0].height) == (100, 100)


def test_angle_follows_the_eyes_but_ignores_profiles() -> None:
    tilted = detection((0, 0, 100, 100), left_eye=(30, 30), right_eye=(60, 60))
    profile = detection((0, 0, 100, 100), left_eye=(50, 30), right_eye=(52, 60 - 30))
    faces = parse_faces(np.array([tilted, profile], dtype=np.float32), 1.0, (0, 0))
    assert faces[0].angle == pytest.approx(math.pi / 4)
    assert faces[1].angle == 0.0


def test_larger_faces_are_drawn_last() -> None:
    rows = np.array([detection((0, 0, 100, 100)), detection((0, 0, 20, 20))], dtype=np.float32)
    assert [face.width for face in parse_faces(rows, 1.0, (0, 0))] == [20, 100]


def test_transform_makes_the_head_cover_the_whole_face_box() -> None:
    face = Face(200, 200, 90, 120, 0.0)
    _, center_y, cos_over_scale, sin_over_scale = sprite_transforms([face])[0]
    scale = 1 / cos_over_scale
    assert HEAD_WIDTH * scale > face.width and HEAD_HEIGHT * scale > face.height
    assert center_y < face.center_y and sin_over_scale == 0


def test_sprite_is_transparent_outside_and_opaque_at_the_head() -> None:
    sprite = load_sprite()
    assert sprite.shape == (352, 366, 4)
    assert sprite[0, 0, 3] == 0
    assert sprite[int(HEAD_CENTER[1]), int(HEAD_CENTER[0]), 3] >= 250


def test_real_model_finds_no_face_in_a_flat_image() -> None:
    assert FaceDetector().detect(np.full((120, 160, 3), 90, dtype=np.uint8)) == []


def test_missing_model_is_reported_explicitly(tmp_path: Path) -> None:
    with pytest.raises(FaceError) as error:
        FaceDetector(tmp_path / "no-existe.onnx").detect(np.zeros((4, 4, 3), dtype=np.uint8))
    assert error.value.code == "FACE_MODEL_UNAVAILABLE"
