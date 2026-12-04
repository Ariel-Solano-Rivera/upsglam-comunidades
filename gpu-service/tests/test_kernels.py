from app.kernels import CUDA_SOURCE


def test_contains_every_custom_cuda_kernel() -> None:
    for name in ("mean", "sharpen", "laplacian", "thermal", "duotone", "ups_prism", "valdok"):
        assert f'void {name}_filter(' in CUDA_SOURCE


def test_every_kernel_checks_image_bounds() -> None:
    assert CUDA_SOURCE.count("if (x >= width || y >= height) return;") == 7
