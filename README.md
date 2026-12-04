# UPSGlam Comunidades

Aplicación móvil Flutter de imágenes y comunidades con autenticación Supabase, backend
Spring WebFlux y seis filtros propios ejecutados mediante kernels PyCUDA en una GPU
NVIDIA (más Valdok, un séptimo efecto adicional). Proyecto de interciclo de Computación
Paralela, UPS, período 69.

## Estado verificado (hasta 2026-12-04)

| Componente | Evidencia |
|---|---|
| Servicio GPU (PyCUDA) | 68/68 pruebas con CUDA en RTX 3070, comparadas contra una referencia numpy independiente |
| Backend WebFlux | 31/31 pruebas JUnit dentro de `docker build` |
| Flutter | `flutter analyze --no-fatal-infos` sin errores ni advertencias; 26 avisos informativos de deprecación; 16/16 pruebas |
| Integración real | 29/29 casos E2E repetidos el 2026-12-04 contra Supabase real y la GPU ([`docs/evidence/e2e/REPORTE.md`](docs/evidence/e2e/REPORTE.md)) |
| Carga, estrés y recuperación | k6 ejecutado y analizado ([`load-tests/results/`](load-tests/results/)) |
| APK y tiempo real (2026-12-03) | Flujo completo, guardado en galería y Realtime con dos sesiones en el emulador ([`docs/evidence/apk/`](docs/evidence/apk/README.md)) |
| Regresión 2026-12-04 | Flutter 16/16; backend JUnit 31/31 (verificación previa del mismo código); GPU CUDA 68/68; E2E 29/29; APK release recompilada y firma verificada ([evidencia](docs/evidence/apk-2026-12-04.md)); análisis Flutter con 26 avisos informativos de deprecación |

Repositorio público: [Ariel-Solano-Rivera/upsglam-comunidades](https://github.com/Ariel-Solano-Rivera/upsglam-comunidades), revisión del código `38de8c41429405c0583519da06b8aae3efcc0b88`.

El [informe PDF](docs/report/GuillenJ_SolanoA_Informe_UPSGlam.pdf) y la
[presentación PDF](<docs/presentation/UPSGlam — Presentación del proyecto.pdf>)
se pueden consultar aquí y también se entregan por AVAC. Las fotografías originales del teléfono
permanecen en el equipo local y están excluidas de Git. Las fotos muestran el editor,
el resultado GPU y una publicación en otro teléfono, aunque no registran la IP. El APK
release fue recompilado el 2026-12-04; falta comprobar manualmente esta versión y
entregar los archivos finales. El PDF del informe ya contiene la URL y el commit del
código en la copia local; faltan las firmas y publicar esta actualización. Los resultados técnicos verificables permanecen en
`docs/evidence/` y `load-tests/results/`.

## Documentación

- [`COMANDOS.md`](COMANDOS.md): comandos de uso diario en Windows (PowerShell).
- [`AGENTS.md`](AGENTS.md): reglas y lista maestra de cumplimiento de la guía.
- [`guia/Proyecto_interciclo.html`](guia/Proyecto_interciclo.html): consigna académica sin metadatos de sesión de AVAC.
- [`docs/SDD.md`](docs/SDD.md): arquitectura, decisiones, trazabilidad y registro de cambios.
- [`docs/API.md`](docs/API.md): endpoints, campos, respuestas y errores.
- [`docs/sdd/`](docs/sdd/README.md): SDD por pantalla y por servicio (filtros, bloques, memoria).
- [`docs/diagrams/`](docs/diagrams/modelo-relacional.md): arquitectura y modelo relacional.
- [`validation/README.md`](validation/README.md): validación funcional automatizada.
- [`load-tests/README.md`](load-tests/README.md): plan k6 de carga, estrés y recuperación.
- [`docs/evidence/README.md`](docs/evidence/README.md): índice de evidencias.

Solo los PDF de entrega de `docs/report/` y `docs/presentation/` entran en Git. Las fuentes del
informe, las fotos originales del teléfono y la plantilla del docente se conservan fuera
del repositorio. La APK se entrega por separado: `build/` está ignorado.
Los recursos de la app en `logo/` y `valdok/` sí forman parte del código publicado.

## Arquitectura

```text
Flutter APK ── Supabase Auth ──► JWT (ES256)
     │
     └── Bearer JWT ──► Spring WebFlux :8080 ──► Supabase PostgreSQL / Storage (externo)
                              │
                              └── http://gpu-service:8000 (red Docker interna)
                                         └── FastAPI ─ cola FIFO ─ worker CUDA ─► kernels propios ─► RTX 3070
```

Supabase es externo. Docker Compose solo contiene `backend` y `gpu-service`; el backend
llega a PyCUDA por el nombre de servicio `gpu-service`, nunca por `localhost`. El puerto
8000 se publica solo en `127.0.0.1`; los teléfonos usan únicamente el backend (8080).

## Entorno de referencia

| Elemento | Versión / valor |
|---|---|
| CPU | Intel Core i9-12900K, 16 núcleos / 24 hilos |
| RAM | 31,7 GiB |
| Sistema operativo | Windows 11 Pro 10.0.26200 con Docker Desktop (WSL 2) |
| GPU | NVIDIA GeForce RTX 3070, 8 GiB, compute capability 8.6 |
| Controlador NVIDIA | 596.36 (CUDA 13.2) |
| Imagen CUDA | `nvidia/cuda:13.2.0-devel-ubuntu24.04` (incluye `nvcc` para compilar los kernels) |
| Python / PyCUDA | Python 3.12.3 / PyCUDA 2025.1.2; FastAPI 0.121.3, NumPy 2.3.5, Pillow 12.0.0, ONNX Runtime 1.23.2 |
| Java / Spring | Eclipse Temurin 21 / Spring Boot 3.5.8 (WebFlux); build con Gradle 8.14.3 |
| Docker | Docker 28.5.1, Docker Compose v2.40.0 |
| Flutter | Flutter 3.50.1 / Dart 3.14.0; Android SDK 36, JDK 17, AGP 9.1.1, Gradle 9.3.1 |
| Pruebas de carga | k6 2.4.0 (`grafana/k6:2.4.0`) |

Exponer la GPU al contenedor: driver NVIDIA en el host, Docker Desktop con WSL 2 y
`gpus: all` en `docker-compose.yml` (equivale a `docker run --gpus all`). Comprobación:
`docker run --rm --gpus all nvidia/cuda:13.2.0-devel-ubuntu24.04 nvidia-smi`.

## 1. Configurar Supabase

1. Cree un proyecto Supabase y habilite el proveedor de correo en Authentication.
2. Ejecute en este orden los archivos de `supabase/migrations/` en el SQL Editor (o con la
   CLI). Crean tablas, checks, índices, triggers, vistas, RLS, buckets y Realtime:
   1. `202611260001_initial_schema.sql`
   2. `202611300001_social_visibility_and_assets.sql`
   3. `202611300002_valdok_filter.sql`
   4. `202612010001_social_activity.sql`
   5. `202612010002_invitations.sql`
   6. `202612020001_protect_asset_paths.sql`
   7. `202612030001_post_notifications.sql` (aviso de foto nueva a los miembros del
      grupo y publicaciones en Realtime)
3. Registre la primera cuenta y ejecute `supabase/seed/seed.sql`: crea dos grupos por
   defecto con esa cuenta como dueña. La app también permite crear grupos.
4. En *Project Settings → API* copie la URL, la clave publicable (`sb_publishable_…`, para
   Flutter) y la clave secreta (`sb_secret_…`, solo para el backend).

## 2. Variables de entorno

Copie `.env.example` a `.env` (ignorado por Git) y complete:

| Variable | Usada por | Descripción |
|---|---|---|
| `SUPABASE_URL` | backend | `https://<ref>.supabase.co` |
| `SUPABASE_SERVICE_ROLE_KEY` | backend | Clave secreta; **nunca** va a Flutter ni a la APK |
| `SUPABASE_JWT_ISSUER` | backend | `https://<ref>.supabase.co/auth/v1`; de ahí se obtienen las claves JWKS |
| `SUPABASE_JWT_AUDIENCE` | backend | Opcional, `authenticated` por defecto |
| `GPU_INTERNAL_TOKEN` | backend y GPU | Secreto aleatorio ≥ 32 caracteres entre contenedores |
| `GPU_QUEUE_CAPACITY` | GPU | Trabajos en espera antes de responder `QUEUE_FULL` (8) |
| `GPU_RESULT_TTL_SECONDS` | GPU | Vida de los temporales en `/data/jobs` (3600) |
| `GPU_SERVICE_TIMEOUT` | backend | Timeout de llamadas a GPU/Supabase (`PT30S`) |
| `MAX_IMAGE_BYTES`, `MAX_IMAGE_WIDTH`, `MAX_IMAGE_HEIGHT` | ambos | 10 MiB y 4096×4096 |
| `BACKEND_PORT`, `GPU_PORT` | Compose | 8080 (LAN) y 8000 (solo `127.0.0.1`) |
| `ALLOWED_ORIGINS` | backend | CORS para clientes web (la APK no lo necesita) |
| `GUEST_PREVIEW_ENABLED` | backend | `false` en la entrega |
| `FLUTTER_API_URL`, `FLUTTER_SUPABASE_URL`, `FLUTTER_SUPABASE_ANON_KEY` | build de Flutter | Valores públicos pasados con `--dart-define` |

## 3. Construir y levantar los servicios

```powershell
docker compose config
docker compose up -d --build --wait
curl.exe http://localhost:8080/actuator/health/readiness
```

`/health` del servicio GPU solo confirma el proceso; `/ready` (con `X-Internal-Token`)
exige GPU, contexto CUDA y kernels compilados. Sin GPU responde 503 con el diagnóstico: no
existe fallback a CPU.

## 4. Aplicación móvil

```powershell
.\run-android.ps1           # emulador (API en http://10.0.2.2:8080)
.\run-android.ps1 -Device   # teléfono físico: usa FLUTTER_API_URL
```

En un teléfono físico use la IP LAN del servidor (por ejemplo `http://192.168.1.100:8080`)
y permita el puerto 8080 en el firewall de Windows. La URL también se cambia desde
*Perfil → Configuración → Conexión con la API*.

### Acceso desde otra red (túnel opcional)

La IP LAN solo funciona si el teléfono está en la misma red que el servidor. Para usar la
app con datos móviles o desde otra red, publique temporalmente el backend con un
Cloudflare Quick Tunnel (no requiere cuenta):

```powershell
winget install --id Cloudflare.cloudflared   # una sola vez; después abra una terminal nueva
docker compose up -d --wait
cloudflared tunnel --url http://localhost:8080
```

El comando imprime una URL `https://<aleatorio>.trycloudflare.com`. Ábrala en el navegador
del teléfono con `/actuator/health/readiness` al final (debe responder `UP`) y escriba la
URL, sin ruta final, en *Perfil → Configuración → Conexión con la API*. No hace falta
recompilar la APK ni cambiar Supabase o el backend.

- **Antes de abrir el túnel**, deje `GUEST_PREVIEW_ENABLED=false` en `.env` y aplique con
  `docker compose up -d`; con `true`, `POST /api/v1/previews` acepta solicitudes sin JWT y
  cualquiera en internet podría usar la GPU. El resto de `/api` siempre exige JWT.
- La URL cambia cada vez que se reinicia el túnel y deja de existir al cerrarlo con
  `Ctrl+C`; ciérrelo al terminar la demostración.
- El túnel apunta solo al backend (8080); el servicio GPU sigue escuchando en `127.0.0.1`.
- La guía no exige un servicio público: para la demostración basta la red local.

APK release correspondiente al código (lee los valores públicos de `.env`):

```powershell
$v = @{}; Get-Content .env | ForEach-Object { if ($_ -match '^\s*([A-Z_]+)=(.*)$') { $v[$Matches[1]] = $Matches[2].Trim() } }
flutter build apk --release "--dart-define=SUPABASE_URL=$($v['FLUTTER_SUPABASE_URL'])" "--dart-define=SUPABASE_ANON_KEY=$($v['FLUTTER_SUPABASE_ANON_KEY'])" "--dart-define=API_URL=$($v['FLUTTER_API_URL'])"
```

El APK queda en `build/app/outputs/flutter-apk/app-release.apk`. Sin
`android/key.properties` se firma con la clave debug (instalable); para una firma propia
siga `docs/VALIDACION_FINAL.md`.

## 5. Pruebas

```powershell
flutter analyze --no-fatal-infos
flutter test
docker build -f backend/Dockerfile -t upsglam/backend:1.0.0 .            # incluye las pruebas JUnit
docker build --target test -f gpu-service/Dockerfile -t upsglam-gpu-tests .
docker run --rm --gpus all -e GPU_INTERNAL_TOKEN=test-only-token-12345678901234567890 upsglam-gpu-tests
```

Validación funcional extremo a extremo (cuentas de prueba, seis filtros, entradas
inválidas, recuperación, dos usuarios, permisos y feed) — ver `validation/README.md`:

```powershell
python validation/create_test_users.py
docker build -f validation/Dockerfile -t upsglam/validation:1.0.0 .
docker run --rm -v "${PWD}:/work" -e BASE_URL=http://host.docker.internal:8080 upsglam/validation:1.0.0 python validation/e2e_validation.py
```

Carga, estrés y recuperación con k6 — ver `load-tests/README.md`:

```powershell
powershell -ExecutionPolicy Bypass -File load-tests/run_load_tests.ps1
```

## Límites y concurrencia

- Formatos reales (por firma, no por extensión): JPEG, PNG y WEBP; 10 MiB y 4096×4096.
- Cola FIFO de 8 trabajos y un único worker dueño del contexto CUDA: las solicitudes se
  atienden en paralelo en HTTP, pero los kernels se ejecutan uno a la vez. Con la cola
  llena se responde 429 `QUEUE_FULL` y la solicitud queda `rejected`.
- Bloque 16×16×1, grid por techo, guarda `x<ancho && y<alto`; borde replicado en las
  convoluciones.
- Temporales aislados en `/data/jobs/{requestId}`, borrados por TTL cada 60 s.
- Métricas por solicitud: filtro, tamaño, bloque, grid, hilos (producto de las seis
  dimensiones) y tiempo del kernel con eventos CUDA, persistidos en `gpu_metrics`.

## Seguridad

No versione `.env`, `load-tests/.users.local.json`, `android/key.properties`, claves JKS ni
los CSV crudos de k6 (contienen URLs firmadas). El backend deriva el usuario del JWT,
valida emisor y audiencia, aplica autorización de propietario/membresía y Supabase repite
las restricciones con RLS y políticas de Storage. Use TLS si el tráfico sale de una red
local controlada.
