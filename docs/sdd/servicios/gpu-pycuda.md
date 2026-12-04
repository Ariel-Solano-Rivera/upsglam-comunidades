# SDD de servicio — PyCUDA

## Contrato y aislamiento

FastAPI acepta trabajos internos autenticados por `X-Internal-Token`. Valida UUID,
firma real JPEG/PNG/WEBP, tamaño máximo de 10 MiB, resolución máxima de 4096×4096,
filtro y parámetros. Cada trabajo usa `/data/jobs/{requestId}` y conserva su propio
original, resultado, estado y métricas. Una cola FIFO de capacidad 8 alimenta un único
thread dueño del contexto CUDA; al llenarse devuelve `QUEUE_FULL` y no inventa
métricas.

La configuración rechaza al iniciar tokens internos menores de 32 caracteres,
capacidades de cola fuera de 1..1024, dimensiones inválidas y TTL menor a 60 segundos.

`DELETE /v1/jobs/{id}` descarta un trabajo terminado y sus archivos. Al leer la imagen se
aplica la orientación EXIF; ancho y alto de las métricas son los de la imagen ya girada.

`POST /v1/jobs` es una función síncrona de FastAPI: se ejecuta en el pool de hilos, así que
la verificación de Pillow y la escritura del original no bloquean el event loop. Un
`requestId` repetido responde 409 `CONFLICT`; si el disco falla al guardar el temporal, se
borra la carpeta y se responde 507 `STORAGE_UNAVAILABLE`. `GET /v1/jobs/{id}` devuelve
también `created_at`, `started_at` y `finished_at` del servicio GPU.

## Distribución del trabajo

- Imagen de entrada y salida: RGB intercalado, tres canales `uint8` por píxel.
- Bloque: `(16, 16, 1)`, 256 hilos.
- Grid: `(ceil(ancho/16), ceil(alto/16), 1)`.
- Coordenadas: `x = blockIdx.x * blockDim.x + threadIdx.x` y equivalente para `y`.
- Guarda obligatoria: cada kernel retorna cuando `x >= width || y >= height`.
- Índice lineal: `(y * width + x) * 3 + canal`.
- Hilos lanzados: `threads_launched(BLOCK, grid) = bx·by·bz·gx·gy·gz`, con las seis
  dimensiones tomadas de la misma tupla usada en el lanzamiento (`block_z`/`grid_z` no son
  valores por defecto). Ejemplo: 17×5 → grid (2,1,1) → 16·16·1·2·1·1 = 512 hilos, de los
  cuales 85 escriben y 427 terminan por la guarda. La base de datos repite la regla con un
  `check`.

## Filtros, parámetros y resultado esperado

Sea `C` el canal del píxel central, `L/R/U/D` sus cuatro vecinos, `a` la intensidad,
`clip(v)=min(255,max(0,v))` y la luminancia normalizada
`Y=(0.2126R+0.7152G+0.0722B)/255`.

| Código | Clase | Operación implementada | Parámetros | Resultado esperado |
|---|---|---|---|---|
| `mean` | Convolución | Promedio cuadrado `(2r+1)²`; coeficientes uniformes `1/(2r+1)²` | `radius`: 1 o 2 | Reduce ruido y detalle; una imagen uniforme no cambia. |
| `sharpen` | Convolución | `clip(C + a(4C-L-R-U-D))`; máscara equivalente con centro `1+4a` y vecinos cardinales `-a` | `intensity`: 0..2 | Aumenta contraste local; con `a=0` conserva la entrada. |
| `laplacian` | Convolución | `clip(abs(4C-L-R-U-D) * a)` | `intensity`: 0..2 | Fondo uniforme negro y bordes brillantes según magnitud. |
| `thermal` | Transformación | Mapea `Y` con tres funciones triangulares RGB y mezcla `entrada*(1-a)+térmico*a` | `intensity`: 0..1 | Gradiente azul→verde→rojo; `a=0` conserva la entrada. |
| `duotone` | Transformación | Interpola `lowColor + (highColor-lowColor)*Y` y mezcla por `a` | `intensity`, `lowColor`, `highColor` | Sombras cercanas al color bajo y luces al color alto. |
| `ups_prism` | Composición | Dos regiones (ver abajo): marco institucional azul UPS con filete dorado y, en el interior, franjas diagonales azul/dorado sombreadas por `0.45+0.55Y`; ambas se mezclan por `a` | `intensity`: 0..1 | Transforma todos los píxeles con la identidad UPS; el marco y el dorado siguen visibles en fotos oscuras. |

### Regla exacta de UPS Prisma

Colores institucionales: azul UPS `B=(0,87,168)` (`#0057A8`) y dorado UPS `G=(255,198,41)`
(`#FFC629`). Para cada píxel `(x,y)` de una imagen `W×H`:

- `banda = max(2, ⌊min(W,H)/20⌋)`, `filete = max(1, ⌊banda/3⌋)`;
- `d = min(x, y, W−1−x, H−1−y)` (distancia al borde más cercano);
- **marco** (`d < banda − filete`): color `B`;
- **filete dorado** (`banda − filete ≤ d < banda`): color `G`;
- **interior** (`d ≥ banda`): franja `s = ⌊(x+y)/P⌋ mod 2` con `P = max(8, ⌊W/24⌋)`; color
  `B·(0.45+0.55Y)` si `s=0` y `G·(0.45+0.55Y)` si `s=1`;
- **mezcla** en las tres regiones: `salida = clip(entrada·(1−a) + color·a)`.

En una imagen 1024×1024 la banda es de 51 px y el filete de 17 px: el marco cubre el
12,8 % de los píxeles y el interior el 81,1 %. La versión anterior (2026-11-30) usaba
`0.35+0.65Y` y forzaba azul cuando `Y<0.42`; en fotos oscuras desaparecía el dorado y
el efecto dejaba de ser reconocible, por eso se cambió el 2026-12-02. El logotipo de la
app no se compone: la identidad se expresa con los colores institucionales y la
composición de marco y franjas, todo dentro del kernel.

En el mapa térmico, antes de mezclar, cada canal se calcula como
`255*clamp01(1.5-|4Y-k|)`, con `k=3` para rojo, `k=2` para verde y `k=1` para azul.
En duotono los valores predeterminados son sombra `#001F54` y luz `#FFC629`. La app ofrece
cinco paletas (UPS, Atardecer, Océano, Bosque y Clásico); el servicio acepta cualquier color
que cumpla exactamente `#[0-9A-Fa-f]{6}`.

## Tratamiento de bordes y tipos

Las tres convoluciones replican la coordenada válida más cercana mediante
`min(max(coordenada,0), límite-1)`. Esto mantiene el mismo ancho y alto, funciona en
imágenes de un píxel y evita lecturas fuera de rango. La entrada/salida usa
`unsigned char`; sumas de media usan `int`, y mezclas/convoluciones usan `float`. Toda
salida en coma flotante pasa por saturación `[0,255]` antes de convertirse a `uint8`.

## Memoria, transferencias y medición

Pillow se usa únicamente para leer, convertir a RGB y escribir PNG; no calcula ningún
filtro. NumPy prepara buffers contiguos. Por solicitud se realizan estos pasos:

1. reservar entrada y salida independientes en el dispositivo (`cuda.mem_alloc`);
2. registrar el evento `e0` y copiar una vez host→device;
3. registrar el evento `start`;
4. lanzar un kernel propio;
5. registrar `end` y sincronizar: `gpu_time_ms = start.time_till(end)`;
6. guardar las métricas en el registro del trabajo (si algo falla después, son reales);
7. copiar una vez device→host y registrar/sincronizar `e3`;
8. escribir el PNG y liberar todas las reservas en `finally` (un fallo de `free()` se
   registra sin ocultar el error original).

Las métricas persistidas incluyen filtro, ancho, alto, bloque XYZ, grid XYZ, hilos totales
y tiempo del kernel en milisegundos (unidad en el nombre del campo y en la columna
`gpu_time_ms`). Si el fallo ocurre antes del lanzamiento, `metrics` queda `null`.
`gpu_time_ms` no incluye cola, copias, red, Storage, lectura ni escritura. Las copias
(`h2dMs = e0→start`, `d2hMs = end→e3`), la espera en cola (`queueWaitMs`) y el tiempo del
worker (`workerMs`) se registran en el log `kernel.completed`, correlacionado por
`requestId`, para el análisis de carga; no se agregan a `gpu_metrics` para no alterar el
contrato con la base de datos.

Formato del log (clave=valor, sin espacios dentro de los valores):

```text
kernel.completed requestId=<uuid> user=<sha256[:12]> filter=ups_prism width=192 height=192
  block=16x16x1 grid=12x12x1 threads=36864 gpuTimeMs=1.2909 h2dMs=0.0215 d2hMs=0.0190
  queueWaitMs=0.6 workerMs=16.1
```

También se registran `job.queued`, `processing.started`, `processing.failed`
(`launched=false` cuando no hubo kernel) y `job.rejected` (`QUEUE_FULL`). El usuario se
escribe como hash para correlacionar sin exponer su UUID.

## Contexto, concurrencia y recuperación

Un único worker crea, posee y destruye el contexto CUDA. Los hilos HTTP nunca usan el
contexto directamente. Una excepción solo marca fallido el trabajo actual; el bucle
continúa con la siguiente solicitud. Sin GPU, driver, contexto o compilación, readiness
devuelve 503 y no existe fallback CPU. Un error de decodificación previo al kernel se
reporta como `INVALID_FILE`, no como fallo de GPU.

Si un error CUDA deja el contexto inutilizable (error "pegajoso", p. ej. acceso ilegal a
memoria), el worker lo detecta con `context.synchronize()`, registra `cuda.context_lost`,
deja de aceptar trabajos y `/ready` responde 503 con el diagnóstico. El healthcheck de
Compose marca el contenedor como no saludable; se recupera reiniciándolo.

El hilo `ttl-sweeper` expulsa cada 60 s los trabajos terminales y sus directorios cuando
superan `GPU_RESULT_TTL_SECONDS` (3600 por defecto); antes solo ocurría al llegar otra
solicitud. Al iniciar también elimina directorios antiguos de procesos anteriores. No
borra trabajos vivos. Los fallidos conservan su carpeta hasta el TTL para diagnóstico. Originales y resultados
persistentes viven en Supabase; si un reinicio pierde el estado en memoria, WebFlux marca
`GPU_JOB_NOT_FOUND` y permite crear un reintento con UUID nuevo.

Los kernels están definidos como fuente propia en `gpu-service/app/kernels.py`; no se
invoca OpenCV, Pillow ni otra biblioteca para sustituirlos. Si el equipo declara que
alguna fórmula provino de una práctica previa, debe adjuntar la práctica y registrar la
comparación de coeficientes, bordes y resultados en la evidencia final.

## Valdok (`valdok`, adicional)

- **Tipo:** composición; no es convolución. **Parámetro:** intensidad 0..1 (opacidad, 1 por
  defecto).
- **Detección (CPU):** `app/faces.py` usa `gpu-service/models/yolov8n-face.onnx`
  (akanametov/yolo-face 1.0.0, GPL-3.0, SHA-256
  `06b941fd5792be624ad18f2df9ede0a021c4df165dd418204d978c20fd555928`). Da caja y cinco puntos
  con NMS incluido.
- **Encaje:** escala `max(1.6·ancho/295, 1.45·alto/304)`, centro subido 8 % del alto y ángulo
  `atan2` entre los ojos. En un perfil (ojos a menos de 20 % del ancho) el ángulo es 0.
- **Kernel:** por píxel y rostro aplica la transformación inversa
  `u=px+dx·ca+dy·sa`, `v=py-dx·sa+dy·ca` con `ca,sa` divididos por la escala; toma cuatro
  muestras bilineales RGBA con alfa premultiplicado y compone
  `C=C·(1-α·a)+S·a`. Rostros de menor a mayor: el más cercano queda encima.
- **Bordes:** fuera de la imagen el hilo retorna; fuera del sprite el texel es transparente,
  por lo que la cabeza puede salirse del encuadre sin accesos inválidos.
- **Memoria:** entrada y salida RGB, sprite RGBA 366×352 `uint8` y `float32[N][4]` de rostros;
  cuatro copias host→device y una device→host; todo se libera en `finally`.
- **Métricas:** `gpu_time_ms` cubre solo el kernel, no la detección.

## Pruebas del servicio (68 aprobadas en RTX 3070, 2026-12-02)

`docker run --rm --gpus all -e GPU_INTERNAL_TOKEN=... upsglam-gpu-tests` ejecuta:

- `tests/reference.py`: implementación numpy independiente de los seis filtros que
  devuelve valores **antes del recorte**; `to_u8` replica `clip_u8` (saturación y
  truncamiento).
- `test_gpu_integration.py` (requiere CUDA): entradas uniformes conocidas; entradas no
  uniformes de bajo contraste comparadas antes del recorte (6 filtros); saturación con
  valores > 255 y < 0; bordes replicados y grid (2,1,1) en 17×5; imagen 1×1 (6 filtros);
  región y regla de mezcla UPS en foto oscura; dos usuarios concurrentes; EXIF; Valdok;
  fallo sin rostro con métricas `null` y recuperación.
- `test_api.py` (sin CUDA): token interno, archivo no imagen, GIF no permitido, tamaño y
  dimensiones excedidos, filtro desconocido, ocho parámetros inválidos, identificador
  malicioso, diagnóstico `GPU_UNAVAILABLE` sin contexto, 404 y cola llena (`OverflowError`).
- `test_validation.py`, `test_worker_cleanup.py`, `test_faces.py`, `test_kernels.py`.

La tolerancia de 1 nivel cubre diferencias de redondeo float32 (FMA de nvcc) frente a numpy
en el truncamiento final; en la validación E2E la diferencia observada fue 0 en 10 de 12
casos y 1 en térmico y duotono sobre la imagen representativa.
