<#
.SYNOPSIS
  Ejecuta el plan completo de carga, estrés y recuperación con k6 y analiza los resultados.

.DESCRIPTION
  Orden de corridas (cada una es una ejecución independiente de k6):
    load_r1   calentamiento + carga 2/4/8 VU (60 s por nivel)
    stress    calentamiento + 8 -> 16 -> 24 -> 32 VU (45 s por escalón) con condiciones de parada
    recovery  2 VU (60 s) y repetición del nivel de 4 VU (60 s) después del estrés
    load_r2   repetición completa del escenario principal para comparar consistencia

  Requisitos: docker compose up (backend y gpu-service), cuentas de carga creadas con
  validation/create_test_users.py y la imagen upsglam/validation:1.0.0.
  Lee SUPABASE_URL y SUPABASE_ANON_KEY de .env sin mostrarlos.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File load-tests/run_load_tests.ps1
#>
param(
  [string]$BaseUrl = 'http://host.docker.internal:8080',
  [string[]]$Runs = @('load_r1', 'stress', 'recovery', 'load_r2'),
  [string]$K6Image = 'grafana/k6:2.4.0',
  # Carpeta existente para añadir corridas (p. ej. stress_ext, recovery_ext) y reanalizar todo junto.
  [string]$OutDir = ''
)
$ErrorActionPreference = 'Stop'
# Con -File, PowerShell entrega 'a,b' como un solo texto: se separa aquí.
$Runs = @($Runs | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

$vars = @{}
Get-Content .env | Where-Object { $_ -match '^\s*[A-Z_]+=' } | ForEach-Object {
  $key, $value = $_ -split '=', 2
  $vars[$key.Trim()] = $value.Trim()
}
foreach ($required in 'SUPABASE_URL', 'SUPABASE_ANON_KEY') {
  if (-not $vars[$required]) { throw "Falta $required en .env" }
}
if (-not (Test-Path 'load-tests/.users.local.json')) {
  throw 'Falta load-tests/.users.local.json: ejecute python validation/create_test_users.py'
}

$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$out = if ($OutDir) { $OutDir.TrimEnd([char]'/', [char]'\') } else { "load-tests/results/$stamp" }
New-Item -ItemType Directory -Force "$out/raw" | Out-Null
foreach ($run in $Runs) { New-Item -ItemType Directory -Force "$out/$run" | Out-Null }
$startedUtc = (Get-Date).ToUniversalTime()

# Entorno de ejecución: generador y servidor están en el mismo equipo.
$cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
$system = Get-CimInstance Win32_ComputerSystem
$os = Get-CimInstance Win32_OperatingSystem
$gpu = (& nvidia-smi --query-gpu=name,driver_version,memory.total --format=csv,noheader) -join '; '
[ordered]@{
  started_utc        = $startedUtc.ToString('o')
  cpu                = $cpu.Name.Trim()
  cpu_cores          = $cpu.NumberOfCores
  cpu_logical        = $cpu.NumberOfLogicalProcessors
  ram_gib            = [math]::Round($system.TotalPhysicalMemory / 1GB, 1)
  os                 = "$($os.Caption) $($os.Version)"
  gpu                = $gpu
  docker             = (docker version --format '{{.Server.Version}}')
  k6                 = (docker run --rm $K6Image version)
  base_url           = $BaseUrl
  generator_location = 'Mismo equipo que el servidor (contenedor k6 -> host.docker.internal -> backend publicado en 8080)'
  supabase           = 'Proyecto Supabase externo, acceso por Internet desde backend y k6'
  runs               = $Runs
} | ConvertTo-Json | Set-Content -Encoding utf8 "$out/environment-$($Runs[0]).json"
if (-not (Test-Path "$out/environment.json")) { Copy-Item "$out/environment-$($Runs[0]).json" "$out/environment.json" }

foreach ($run in $Runs) {
  $plan = if ($run -like 'load*') { 'load' } elseif ($run -like 'recovery*') { 'recovery' } else { $run }
  Write-Host "== $run (plan $plan) $(Get-Date -Format HH:mm:ss)"
  docker run --rm -v "${root}:/work" -w /work `
    -e PLAN=$plan -e RUN=$run -e OUT_DIR=/work/$out -e K6_CSV_TIME_FORMAT=unix_milli `
    -e BASE_URL=$BaseUrl -e SUPABASE_URL=$($vars['SUPABASE_URL']) -e SUPABASE_ANON_KEY=$($vars['SUPABASE_ANON_KEY']) `
    $K6Image run --quiet --out "csv=/work/$out/raw/$run.csv" load-tests/upsglam.js
  # Código 99: se cruzó un umbral (p. ej. la condición de parada del estrés). No detiene el plan.
  Write-Host "   k6 terminó con código $LASTEXITCODE"
  Start-Sleep -Seconds 20  # la cola GPU termina lo pendiente antes de la siguiente corrida
}

$since = $startedUtc.AddMinutes(-1).ToString('yyyy-MM-ddTHH:mm:ssZ')
docker compose logs --no-color --timestamps --since $since gpu-service backend |
  Add-Content -Encoding utf8 "$out/raw/services.log"
docker run --rm -v "${root}:/work" upsglam/validation:1.0.0 python load-tests/analyze_results.py $out
Write-Host "Resultados en $out"
