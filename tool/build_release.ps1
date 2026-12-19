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

# V1 ships no custom link and no store billing (V1-05). Windows has `py`
# or `python`, Linux and macOS `python3`. Each candidate must run Python 3
# (the Store stub of `python3` runs nothing; `python` can be Python 2).
$python = $null
foreach ($candidate in @(@('py', '-3'), @('python3'), @('python'))) {
    if (-not (Get-Command $candidate[0] -ErrorAction SilentlyContinue)) { continue }
    $prefix = @($candidate | Select-Object -Skip 1)
    try {
        & $candidate[0] @prefix -c 'import sys; sys.exit(sys.version_info[0] != 3)' *> $null
    } catch {
        continue
    }
    if ($LASTEXITCODE -eq 0) { $python = $candidate; break }
}
if (-not $python) {
    Write-Error "Python 3 not found (py, python or python3): the release manifest check cannot run."
    exit 1
}
$prefix = @($python | Select-Object -Skip 1)
& $python[0] @prefix tool/check-v1-native-surface.py --android-build-dir build/app/intermediates --android-variants release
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
