# Comandos para ejecutar UPSGlam

Comandos para **PowerShell en Windows**, siempre desde la raíz del proyecto.
Abra una terminal en la carpeta clonada o use `cd` con la ruta donde guardó el proyecto.

Requisitos: Docker Desktop, GPU NVIDIA, Flutter, SDK de Android y un archivo `.env`
completo. La configuración inicial (Supabase, claves y firma) está en
[`README.md`](README.md) y [`docs/VALIDACION_FINAL.md`](docs/VALIDACION_FINAL.md).

## Inicio rápido

Para el día a día, con todo ya configurado. Abra Docker Desktop y espere a que arranque
antes del segundo comando.

```powershell
Start-Process "C:\Program Files\Docker\Docker\Docker Desktop.exe"
docker compose up -d --build --wait
flutter emulators --launch Medium_Phone_API_37.0
.\run-android.ps1
```

Espere a que el emulador muestre la pantalla de inicio antes de ejecutar
`.\run-android.ps1`. Si su emulador tiene otro nombre, consulte `flutter emulators`
y use su identificador en `flutter emulators --launch <ID>`. En la app cree una cuenta
o ingrese con correo y contraseña.

## 1. Archivo `.env` (solo la primera vez)

```powershell
if (-not (Test-Path .env)) { Copy-Item .env.example .env }
notepad .env
```

Para generar `GPU_INTERNAL_TOKEN`:

```powershell
[guid]::NewGuid().ToString('N') + [guid]::NewGuid().ToString('N')
```

Deje `GUEST_PREVIEW_ENABLED=false` (la app ya no tiene modo invitado). Nunca suba `.env` al repositorio.

## 2. Backend y servicio GPU

Comprobar la GPU y levantar los dos servicios:

```powershell
nvidia-smi
docker compose config --quiet
docker compose up -d --build --wait
docker compose ps
```

Comprobar que responden:

```powershell
$token = ((Get-Content .env | Where-Object { $_ -match '^GPU_INTERNAL_TOKEN=' }) -replace '^GPU_INTERNAL_TOKEN=', '').Trim()
curl.exe http://localhost:8000/health
curl.exe -H "X-Internal-Token: $token" http://localhost:8000/ready
curl.exe http://localhost:8080/actuator/health/readiness
```

`/ready` debe mostrar el nombre de la GPU y el backend debe responder `UP`.

## 3. Aplicación Flutter

Solo la primera vez o si cambian las dependencias:

```powershell
flutter pub get
```

### Emulador

```powershell
flutter emulators --launch Medium_Phone_API_37.0
flutter devices
.\run-android.ps1
```

Sustituya `Medium_Phone_API_37.0` por el identificador que muestre `flutter emulators`
en su equipo.

El script lee `.env` y usa `http://10.0.2.2:8080` como dirección del backend. Con la app
abierta: `r` recarga, `R` reinicia y `q` sale.

### Teléfono físico

1. Active la depuración USB, conecte el teléfono y póngalo en la misma red que el equipo.
2. Obtenga la IP del equipo:

   ```powershell
   Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway } | ForEach-Object { $_.IPv4Address.IPAddress }
   ```

3. Escriba esa IP en `.env` como `FLUTTER_API_URL=http://IP_DEL_EQUIPO:8080`.
4. Solo si el firewall bloquea la conexión, abra el puerto en una PowerShell **como administrador**:

   ```powershell
   New-NetFirewallRule -DisplayName "UPSGlam backend 8080" -Direction Inbound -Protocol TCP -LocalPort 8080 -Action Allow
   ```

5. Compruebe en el navegador del teléfono
   `http://IP_DEL_EQUIPO:8080/actuator/health/readiness` y ejecute:

   ```powershell
   .\run-android.ps1 -Device
   ```

Si hay varios dispositivos conectados, Flutter pregunta cuál usar.

### Teléfono por cable USB, si la red no deja conectar

El túnel envía el puerto 8080 del teléfono al equipo. Hay que repetirlo cada vez que se
reconecta el cable:

```powershell
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" -d reverse tcp:8080 tcp:8080
```

En la app, en Perfil → Configuración → Conexión con la API, escriba
`http://localhost:8080`. Esta vía no demuestra el acceso por red.

## 4. Filtros sobre una imagen, sin la app

Solo necesita el servicio GPU:

```powershell
docker compose up -d --build --wait gpu-service
```

Cambie `$imagen` y pegue el bloque completo:

```powershell
$imagen = "$PWD\logo\logo.png"          # <-- su imagen
$salida = "$PWD\docs\evidence\results"  # aquí se guardan los PNG
$url    = "http://127.0.0.1:8000"
$token  = ((Get-Content .env | Where-Object { $_ -match '^GPU_INTERNAL_TOKEN=' }) -replace '^GPU_INTERNAL_TOKEN=', '').Trim()
New-Item -ItemType Directory -Force $salida | Out-Null

function Invoke-Filtro([string]$filtro, [string]$parametros = '{}') {
  $id   = [guid]::NewGuid().ToString()
  $json = Join-Path $env:TEMP "params-$id.json"
  [IO.File]::WriteAllText($json, $parametros)
  $r = curl.exe -sS --fail-with-body -X POST "$url/v1/jobs" -H "X-Internal-Token: $token" -F "requestId=$id" -F "userId=$([guid]::NewGuid())" -F "filter=$filtro" -F "parameters=<$json" -F "image=@$imagen"
  $ok = $LASTEXITCODE -eq 0
  Remove-Item $json
  if (-not $ok) { Write-Warning "$filtro -> $r"; return }
  do {
    Start-Sleep -Milliseconds 300
    $e = Invoke-RestMethod "$url/v1/jobs/$id" -Headers @{ 'X-Internal-Token' = $token }
  } while ($e.status -in 'queued', 'processing')
  if ($e.status -ne 'succeeded') { Write-Warning "$filtro -> $($e.error_code): $($e.error_message)"; return }
  curl.exe -sS -f -H "X-Internal-Token: $token" -o "$salida\$filtro.png" "$url/v1/jobs/$id/result"
  "$filtro OK -> $salida\$filtro.png"
  $e.metrics | Format-List
}
```

Ejecutar los filtros:

```powershell
Invoke-Filtro mean      '{"radius":2}'
Invoke-Filtro sharpen   '{"intensity":1.0}'
Invoke-Filtro laplacian '{"intensity":1.0}'
Invoke-Filtro thermal   '{"intensity":1.0}'
Invoke-Filtro duotone   '{"intensity":1.0,"lowColor":"#001F54","highColor":"#FFC629"}'
Invoke-Filtro ups_prism '{"intensity":0.75}'
Invoke-Filtro valdok    '{"intensity":1.0}'   # necesita un rostro en la foto
explorer $salida
```

| Filtro | Parámetros permitidos |
|---|---|
| `mean` | `radius`: 1 o 2 |
| `sharpen`, `laplacian` | `intensity`: 0 a 2 |
| `thermal`, `ups_prism`, `valdok` | `intensity`: 0 a 1 |
| `duotone` | `intensity`: 0 a 1; `lowColor` y `highColor` en formato `#RRGGBB` |

Imagen JPEG, PNG o WEBP; límites predeterminados de 10 MiB y 4096×4096. Si repite un
filtro, se sobrescribe su PNG.

## 5. Logs

```powershell
docker compose logs -f backend gpu-service                            # en vivo, Ctrl+C para salir
docker compose logs gpu-service | Select-String "kernel.completed"    # métricas de cada filtro
docker compose logs backend gpu-service | Select-String "REQUEST_ID"  # seguir una solicitud
```

## 6. Pruebas

```powershell
flutter analyze --no-fatal-infos
flutter test
docker build -f backend/Dockerfile -t upsglam-backend:test .
docker build --target test -f gpu-service/Dockerfile -t upsglam-gpu-tests .
docker run --rm --gpus all -e GPU_INTERNAL_TOKEN=test-only-token-12345678901234567890 upsglam-gpu-tests
```

El segundo `docker build` y el `docker run` ejecutan pytest con CUDA (68 pruebas).

Validación funcional extremo a extremo contra Supabase real (detalle en
[`validation/README.md`](validation/README.md)):

```powershell
python validation/create_test_users.py      # una vez: cuentas de prueba
docker build -f validation/Dockerfile -t upsglam/validation:1.0.0 .
docker run --rm -v "${PWD}:/work" -e BASE_URL=http://host.docker.internal:8080 upsglam/validation:1.0.0 python validation/e2e_validation.py
```

Carga, estrés y recuperación con k6 (≈ 18 min; detalle en
[`load-tests/README.md`](load-tests/README.md)):

```powershell
powershell -ExecutionPolicy Bypass -File load-tests/run_load_tests.ps1
```

## 7. Generar la APK

```powershell
$v = @{}
Get-Content .env | ForEach-Object { if ($_ -match '^\s*([A-Z_]+)=(.*)$') { $v[$Matches[1]] = $Matches[2].Trim() } }
flutter build apk --release "--dart-define=SUPABASE_URL=$($v['FLUTTER_SUPABASE_URL'])" "--dart-define=SUPABASE_ANON_KEY=$($v['FLUTTER_SUPABASE_ANON_KEY'])" "--dart-define=API_URL=$($v['FLUTTER_API_URL'])"
explorer build\app\outputs\flutter-apk
```

Sin `android/key.properties` la APK se firma con la clave debug. Para la firma de entrega
consulte [`docs/VALIDACION_FINAL.md`](docs/VALIDACION_FINAL.md).

Instalarla en el teléfono conectado:

```powershell
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" -d install -r build\app\outputs\flutter-apk\app-release.apk
```

## 8. Detener

```powershell
docker compose stop     # detiene los servicios
docker compose down     # además elimina los contenedores; conserva el volumen
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" -e emu kill   # cierra el emulador
```

## Problemas frecuentes

| Síntoma | Solución |
|---|---|
| `dockerDesktopLinuxEngine ... no puede encontrar el archivo` | Docker Desktop está apagado; ábralo y espere |
| `gpu-service` queda `unhealthy` o `/ready` da 503 | Revise `docker compose logs gpu-service` y `nvidia-smi`; no hay fallback a CPU |
| Cambió `.env` y no se aplica | `docker compose up -d` para recrear los servicios y vuelva a ejecutar la app |
| La app no conecta en el emulador | Confirme que el backend responde y que la URL de la API es `http://10.0.2.2:8080` |
| La app no conecta en el teléfono | Revise la IP de `FLUTTER_API_URL`, la red y el firewall del puerto 8080 |
| Aparece `MIGRATION_REQUIRED` o fallan las invitaciones | Ejecute `202612010001_social_activity.sql`, `202612010002_invitations.sql` y `202612020001_protect_asset_paths.sql` en el SQL Editor |
| No llega el aviso de foto nueva o el feed no muestra fotos nuevas sin deslizar | Ejecute `202612030001_post_notifications.sql` en el SQL Editor (pulse **Run**) |
| El registro pide confirmar el correo | Normal: Supabase envía el enlace; para pruebas use `validation/create_test_users.py` |
| «Permite el acceso a Fotos» al guardar | Conceda el permiso de fotos/almacenamiento a la app en Android |
| `valdok` responde `NO_FACE_DETECTED` | Use una foto con un rostro de frente |
| `401` al llamar al servicio GPU | Vuelva a cargar `$token` desde `.env` |
