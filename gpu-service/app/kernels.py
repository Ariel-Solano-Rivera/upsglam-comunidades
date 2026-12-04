CUDA_SOURCE = r"""
__device__ unsigned char clip_u8(float value) {
    return (unsigned char)(value < 0.0f ? 0.0f : (value > 255.0f ? 255.0f : value));
}

__device__ int pixel_index(int x, int y, int width, int channel) {
    return (y * width + x) * 3 + channel;
}

extern "C" __global__ void mean_filter(
    const unsigned char *input, unsigned char *output, int width, int height, int radius) {
    int x = blockIdx.x * blockDim.x + threadIdx.x;
    int y = blockIdx.y * blockDim.y + threadIdx.y;
    if (x >= width || y >= height) return;
    for (int c = 0; c < 3; ++c) {
        int sum = 0;
        int count = 0;
        for (int dy = -radius; dy <= radius; ++dy) {
            for (int dx = -radius; dx <= radius; ++dx) {
                int sx = min(max(x + dx, 0), width - 1);
                int sy = min(max(y + dy, 0), height - 1);
                sum += input[pixel_index(sx, sy, width, c)];
                count++;
            }
        }
        output[pixel_index(x, y, width, c)] = (unsigned char)(sum / count);
    }
}

extern "C" __global__ void sharpen_filter(
    const unsigned char *input, unsigned char *output, int width, int height, float amount) {
    int x = blockIdx.x * blockDim.x + threadIdx.x;
    int y = blockIdx.y * blockDim.y + threadIdx.y;
    if (x >= width || y >= height) return;
    int xl = max(x - 1, 0), xr = min(x + 1, width - 1);
    int yu = max(y - 1, 0), yd = min(y + 1, height - 1);
    for (int c = 0; c < 3; ++c) {
        float center = input[pixel_index(x, y, width, c)];
        float cross = input[pixel_index(xl, y, width, c)] + input[pixel_index(xr, y, width, c)]
                    + input[pixel_index(x, yu, width, c)] + input[pixel_index(x, yd, width, c)];
        output[pixel_index(x, y, width, c)] = clip_u8(center + amount * (4.0f * center - cross));
    }
}

extern "C" __global__ void laplacian_filter(
    const unsigned char *input, unsigned char *output, int width, int height, float amount) {
    int x = blockIdx.x * blockDim.x + threadIdx.x;
    int y = blockIdx.y * blockDim.y + threadIdx.y;
    if (x >= width || y >= height) return;
    int xl = max(x - 1, 0), xr = min(x + 1, width - 1);
    int yu = max(y - 1, 0), yd = min(y + 1, height - 1);
    for (int c = 0; c < 3; ++c) {
        float center = input[pixel_index(x, y, width, c)];
        float lap = 4.0f * center - input[pixel_index(xl, y, width, c)]
                  - input[pixel_index(xr, y, width, c)]
                  - input[pixel_index(x, yu, width, c)]
                  - input[pixel_index(x, yd, width, c)];
        output[pixel_index(x, y, width, c)] = clip_u8(fabsf(lap) * amount);
    }
}

__device__ void thermal_color(float t, float *r, float *g, float *b) {
    *r = clip_u8(255.0f * fminf(1.0f, fmaxf(0.0f, 1.5f - fabsf(4.0f * t - 3.0f))));
    *g = clip_u8(255.0f * fminf(1.0f, fmaxf(0.0f, 1.5f - fabsf(4.0f * t - 2.0f))));
    *b = clip_u8(255.0f * fminf(1.0f, fmaxf(0.0f, 1.5f - fabsf(4.0f * t - 1.0f))));
}

extern "C" __global__ void thermal_filter(
    const unsigned char *input, unsigned char *output, int width, int height, float amount) {
    int x = blockIdx.x * blockDim.x + threadIdx.x;
    int y = blockIdx.y * blockDim.y + threadIdx.y;
    if (x >= width || y >= height) return;
    int i = pixel_index(x, y, width, 0);
    float lum = (0.2126f * input[i] + 0.7152f * input[i + 1] + 0.0722f * input[i + 2]) / 255.0f;
    float r, g, b;
    thermal_color(lum, &r, &g, &b);
    output[i] = clip_u8(input[i] * (1.0f - amount) + r * amount);
    output[i + 1] = clip_u8(input[i + 1] * (1.0f - amount) + g * amount);
    output[i + 2] = clip_u8(input[i + 2] * (1.0f - amount) + b * amount);
}

extern "C" __global__ void duotone_filter(
    const unsigned char *input, unsigned char *output, int width, int height, float amount,
    int low_r, int low_g, int low_b, int high_r, int high_g, int high_b) {
    int x = blockIdx.x * blockDim.x + threadIdx.x;
    int y = blockIdx.y * blockDim.y + threadIdx.y;
    if (x >= width || y >= height) return;
    int i = pixel_index(x, y, width, 0);
    float t = (0.2126f * input[i] + 0.7152f * input[i + 1] + 0.0722f * input[i + 2]) / 255.0f;
    float mapped[3] = {low_r + (high_r - low_r) * t, low_g + (high_g - low_g) * t, low_b + (high_b - low_b) * t};
    for (int c = 0; c < 3; ++c) output[i + c] = clip_u8(input[i + c] * (1.0f - amount) + mapped[c] * amount);
}

// UPS Prisma: composición institucional azul UPS (#0057A8) y dorado UPS (#FFC629).
// Región 1, marco: d = distancia al borde más cercano; si d < banda el píxel pertenece
// al marco (azul sólido y un filete dorado interior). Región 2, interior: franjas
// diagonales de periodo P alternan azul/dorado y se sombrean con la luminancia, con un
// piso de 0.45 para que el dorado siga visible en fotos oscuras.
// Mezcla en ambas regiones: salida = entrada·(1−a) + color·a.
extern "C" __global__ void ups_prism_filter(
    const unsigned char *input, unsigned char *output, int width, int height, float amount) {
    int x = blockIdx.x * blockDim.x + threadIdx.x;
    int y = blockIdx.y * blockDim.y + threadIdx.y;
    if (x >= width || y >= height) return;
    int i = pixel_index(x, y, width, 0);
    const float blue[3] = {0.0f, 87.0f, 168.0f};
    const float gold[3] = {255.0f, 198.0f, 41.0f};
    int band = max(2, min(width, height) / 20);
    int rule = max(1, band / 3);
    int d = min(min(x, y), min(width - 1 - x, height - 1 - y));
    float color[3];
    if (d < band) {
        const float *frame = (d >= band - rule) ? gold : blue;
        for (int c = 0; c < 3; ++c) color[c] = frame[c];
    } else {
        float lum = (0.2126f * input[i] + 0.7152f * input[i + 1] + 0.0722f * input[i + 2]) / 255.0f;
        int period = max(8, width / 24);
        const float *brand = (((x + y) / period) % 2 == 0) ? blue : gold;
        float shade = 0.45f + 0.55f * lum;
        for (int c = 0; c < 3; ++c) color[c] = brand[c] * shade;
    }
    for (int c = 0; c < 3; ++c) {
        output[i + c] = clip_u8(input[i + c] * (1.0f - amount) + color[c] * amount);
    }
}

// Lee un texel RGBA; fuera del sprite es transparente, así que no hay accesos inválidos.
__device__ void sprite_texel(
    const unsigned char *sprite, int sw, int sh, int x, int y, float weight, float *rgba) {
    if (x < 0 || y < 0 || x >= sw || y >= sh || weight <= 0.0f) return;
    const unsigned char *p = sprite + (y * sw + x) * 4;
    float alpha = p[3] / 255.0f * weight;
    // Alfa premultiplicado: el color de un texel transparente no mancha el borde.
    for (int c = 0; c < 3; ++c) rgba[c] += p[c] * alpha;
    rgba[3] += alpha;
}

__device__ void sprite_sample(
    const unsigned char *sprite, int sw, int sh, float u, float v, float *rgba) {
    int x = (int)floorf(u), y = (int)floorf(v);
    float fx = u - x, fy = v - y;
    sprite_texel(sprite, sw, sh, x, y, 0.25f * (1.0f - fx) * (1.0f - fy), rgba);
    sprite_texel(sprite, sw, sh, x + 1, y, 0.25f * fx * (1.0f - fy), rgba);
    sprite_texel(sprite, sw, sh, x, y + 1, 0.25f * (1.0f - fx) * fy, rgba);
    sprite_texel(sprite, sw, sh, x + 1, y + 1, 0.25f * fx * fy, rgba);
}

// Composición: cada hilo copia el píxel de la foto y, por cada rostro, busca su píxel
// correspondiente en la cabeza de Valdok con la rotación y escala inversas.
extern "C" __global__ void valdok_filter(
    const unsigned char *input, unsigned char *output, int width, int height, float amount,
    const unsigned char *sprite, int sw, int sh, float pivot_x, float pivot_y,
    const float *faces, int face_count) {
    int x = blockIdx.x * blockDim.x + threadIdx.x;
    int y = blockIdx.y * blockDim.y + threadIdx.y;
    if (x >= width || y >= height) return;
    int i = pixel_index(x, y, width, 0);
    float color[3] = {(float)input[i], (float)input[i + 1], (float)input[i + 2]};
    for (int f = 0; f < face_count; ++f) {
        float cx = faces[f * 4], cy = faces[f * 4 + 1];
        float ca = faces[f * 4 + 2], sa = faces[f * 4 + 3];
        float rgba[4] = {0.0f, 0.0f, 0.0f, 0.0f};
        // Cuatro muestras por píxel para que la cabeza reducida no se vea dentada.
        for (int s = 0; s < 4; ++s) {
            float dx = x + ((s & 1) ? 0.25f : -0.25f) - cx;
            float dy = y + ((s & 2) ? 0.25f : -0.25f) - cy;
            sprite_sample(sprite, sw, sh, pivot_x + dx * ca + dy * sa, pivot_y - dx * sa + dy * ca, rgba);
        }
        for (int c = 0; c < 3; ++c) color[c] = color[c] * (1.0f - rgba[3] * amount) + rgba[c] * amount;
    }
    for (int c = 0; c < 3; ++c) output[i + c] = clip_u8(color[c] + 0.5f);
}
"""
