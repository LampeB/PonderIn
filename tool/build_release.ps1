# Build a sideloadable release APK and optionally install it on the connected device.
# Usage:
#   .\build_release.ps1          # build only
#   .\build_release.ps1 -Install # build + adb install

param([switch]$Install)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Paths below are relative to the repository root, wherever the script is run from.
Set-Location (Split-Path -Parent $PSScriptRoot)

$EnvFile = ".env.json"
$ApkOut  = "build\app\outputs\flutter-apk\app-release.apk"

# Guard: .env.json must exist and contain the required keys
if (-not (Test-Path $EnvFile)) {
    Write-Error "Missing $EnvFile - the Supabase keys will be empty and the app will hang on startup."
}
$env = Get-Content $EnvFile | ConvertFrom-Json
foreach ($key in @('SUPABASE_URL','SUPABASE_ANON_KEY')) {
    if (-not $env.$key) {
        Write-Error "$EnvFile is missing or has an empty '$key' - the app will hang or crash at startup."
    }
}

Write-Host "Building release APK..."
flutter build apk --release --dart-define-from-file=$EnvFile
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# V1 ships no custom link and no store billing (V1-05).
python3 tool/check-v1-native-surface.py --android-build-dir build/app/intermediates --android-variants release
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$size = [math]::Round((Get-Item $ApkOut).Length / 1MB, 1)
Write-Host "Built: $ApkOut ($size MB)"

if ($Install) {
    $devices = (adb devices) -match "^\S+\s+device$"
    if (-not $devices) {
        Write-Error "No ADB device found. Connect the phone and enable USB debugging, then re-run with -Install."
    }
    Write-Host "Installing on device..."
    adb install -r $ApkOut
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    Write-Host "Installed successfully."
}
