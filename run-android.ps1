# Ejecuta la app en el emulador o teléfono conectado con los valores de .env.
# Solo pasa a Flutter las variables públicas: nunca la SERVICE_ROLE_KEY.
# Uso: .\run-android.ps1            (emulador: backend en 10.0.2.2)
#      .\run-android.ps1 -Device    (teléfono físico: usa FLUTTER_API_URL de .env)
param([switch]$Device)
$values = @{}
foreach ($line in Get-Content (Join-Path $PSScriptRoot '.env')) {
    if ($line -match '^\s*([A-Z_]+)=(.*)$') { $values[$Matches[1]] = $Matches[2].Trim() }
}
$api = 'http://10.0.2.2:8080'
if ($Device) { $api = $values['FLUTTER_API_URL'] }
flutter run `
    "--dart-define=SUPABASE_URL=$($values['FLUTTER_SUPABASE_URL'])" `
    "--dart-define=SUPABASE_ANON_KEY=$($values['FLUTTER_SUPABASE_ANON_KEY'])" `
    "--dart-define=API_URL=$api"
