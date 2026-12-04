# Guía de ejecución y validación final

Esta guía se ejecuta cuando el equipo disponga del proyecto Supabase, dos cuentas de
prueba y la GPU NVIDIA. No contiene credenciales. Sustituya los valores de ejemplo solo
en archivos locales ignorados por Git.

## 1. Preparar Supabase

1. Cree un proyecto y habilite registro por correo en Auth.
2. Ejecute, en orden, todos los archivos de `supabase/migrations/`:
   - `202611260001_initial_schema.sql`
   - `202611300001_social_visibility_and_assets.sql`
   - `202611300002_valdok_filter.sql`
   - `202612010001_social_activity.sql`
   - `202612010002_invitations.sql`
   - `202612020001_protect_asset_paths.sql`
3. Cree las cuentas de prueba con `python validation/create_test_users.py` (API admin,
   correo confirmado, contraseñas aleatorias en `load-tests/.users.local.json`). El trigger
   crea una fila en `profiles` por usuario.
4. Copie `supabase/seed/seed.sql`, reemplace el UUID indicado por el del usuario dueño y
   ejecútelo una sola vez.
5. Compruebe en Supabase: tablas, RLS habilitado, buckets privados `originals`,
   `results`, `avatars`, `community-assets`, y publicación Realtime para `likes` y
   `comments`.

## 2. Variables y servicios

En PowerShell:

```powershell
Copy-Item .env.example .env
notepad .env
docker compose config
docker compose up --build -d
docker compose ps
```

Valores obligatorios en `.env`: `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`,
`SUPABASE_JWT_ISSUER` y un `GPU_INTERNAL_TOKEN` aleatorio de al menos 32 caracteres.
No use la `SERVICE_ROLE_KEY` en Flutter.

Ver servicios y GPU:

```powershell
docker compose logs -f gpu-service backend
curl.exe http://localhost:8000/health
curl.exe -H "X-Internal-Token: SU_TOKEN_LOCAL" http://localhost:8000/ready
curl.exe http://localhost:8080/actuator/health/readiness
```

Resultado esperado: `gpu-service` saludable, `/ready` muestra el nombre de la GPU y
`backend` responde `UP`. Un 503 en `/ready` es un fallo real de CUDA; no hay fallback.

## 3. Ejecutar la app

Emulador Android:

```powershell
flutter pub get
flutter run --dart-define=SUPABASE_URL=https://PROJECT_REF.supabase.co `
  --dart-define=SUPABASE_ANON_KEY=ANON_KEY `
  --dart-define=API_URL=http://10.0.2.2:8080
```

Teléfono físico en la misma red: sustituya `10.0.2.2` por la IPv4 LAN del equipo que
ejecuta Docker, permita TCP 8080 en el firewall y confirme que el teléfono puede abrir
`http://IP_LAN:8080/actuator/health/readiness`.

## 4. APK release firmada

Genere una clave fuera del repositorio:

```powershell
New-Item -ItemType Directory -Force secrets
keytool -genkeypair -v -keystore secrets/upsglam-release.jks -keyalg RSA `
  -keysize 2048 -validity 10000 -alias upsglam
Copy-Item android/key.properties.example android/key.properties
notepad android/key.properties
```

Después construya el APK con la IP real:

```powershell
flutter build apk --release `
  --dart-define=SUPABASE_URL=https://PROJECT_REF.supabase.co `
  --dart-define=SUPABASE_ANON_KEY=ANON_KEY `
  --dart-define=API_URL=http://IP_LAN:8080
```

El artefacto aparece en `build/app/outputs/flutter-apk/app-release.apk`. Verifique que
`android/key.properties`, `secrets/` y `.env` no se versionen.

## 5. Orden mínimo de validación funcional

Primero ejecute la validación automatizada, que cubre los casos 1–3 y 5–8 por la misma API
de la app y escribe `docs/evidence/e2e/REPORTE.md`:

```powershell
docker build -f validation/Dockerfile -t upsglam/validation:1.0.0 .
docker run --rm -v "${PWD}:/work" -e BASE_URL=http://host.docker.internal:8080 upsglam/validation:1.0.0 python validation/e2e_validation.py
```

Después repita en la APK lo que exige demostración visual (flujo completo, guardado en la
galería, Realtime entre dos sesiones, acceso desde un teléfono distinto del servidor) y
registre cada caso manual en `docs/evidence/PLANTILLA_VALIDACION.md`.

1. Usuario A: registro/inicio, perfil y cierre de sesión.
2. Usuario A: unirse a comunidad, cargar imagen, ejecutar cada uno de los seis filtros y
   comprobar original, resultado, estado y métricas.
3. Usuario A: guardar el PNG, publicar, editar la descripción y eliminar una publicación
   propia.
4. Usuario B: abrir el feed, dar like y comentar; Usuario A debe observar el cambio por
   Realtime sin reiniciar la app.
5. Usuario B intenta modificar/eliminar contenido o leer originales de A: debe recibir
   `403` o `404`, nunca el recurso.
6. Envíe archivo no imagen, archivo mayor a 10 MiB, filtro desconocido y parámetros
   fuera de rango; después procese una imagen válida para demostrar recuperación.
7. Lance dos imágenes con A y B; compare `requestId`, rutas, usuarios y resultados para
   demostrar aislamiento.
8. Fuerce un fallo/rechazo y use **Reintentar** en el historial. Debe crearse un nuevo
   `requestId`; la solicitud anterior permanece como evidencia.

Correlacione cada `requestId` entre respuesta móvil, tablas `processing_requests` y
`gpu_metrics`, y logs:

```powershell
docker compose logs backend gpu-service | Select-String "REQUEST_ID"
```

## 6. Pruebas automatizadas que debe ejecutar el equipo

```powershell
flutter analyze
flutter test
flutter build apk --release --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=... --dart-define=API_URL=...
docker build -f backend/Dockerfile -t upsglam-backend:test .
docker build --target test -f gpu-service/Dockerfile -t upsglam-gpu-tests .
docker run --rm --gpus all -e GPU_INTERNAL_TOKEN=test-only-token-12345678901234567890 upsglam-gpu-tests
docker compose config
```

No marque un caso como aprobado solo porque compiló: adjunte salida, captura o archivo
producido y el `requestId` correspondiente.

## 7. Carga, estrés y recuperación

Use las cuentas `carga1..4` y la imagen fija `load-tests/data/escenario-192.png`. Desde
la raíz:

```powershell
powershell -ExecutionPolicy Bypass -File load-tests/run_load_tests.ps1
```

El script registra el hardware, ejecuta carga, estrés, recuperación y la repetición, guarda
los logs y genera `RESULTADOS.md`, CSV y gráficas en `load-tests/results/<fecha>/`. Los
tiempos HTTP, `processing_complete_ms` y `gpu_time_ms` se reportan por separado.

## 8. Cierre

```powershell
docker compose down
```

No use `-v` si desea conservar temporalmente los artefactos GPU del volumen para la
evidencia. Cuando ya estén archivados, el equipo puede decidir eliminar el volumen.
