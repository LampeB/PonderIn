param(
    [string]$EnvFile = "patrol_test/e2e.env.json",
    [string[]]$Tests = @(
        "patrol_test/navigation_test.dart",
        "patrol_test/user_flows_test.dart",
        "patrol_test/quiz_test.dart"
    ),
    [string]$Device = "emulator-5554"
)

$patrol = "$env:USERPROFILE\AppData\Local\Pub\Cache\bin\patrol.bat"

# The repository root is the parent of tool/, wherever the script is run from.
$repoRoot = Split-Path -Parent $PSScriptRoot

# Stop Gradle daemon so it releases file handles on UTP logs from previous run.
Write-Host "Stopping Gradle daemon..."
& "$repoRoot\android\gradlew.bat" --stop 2>&1 | Out-Null

# Remove stale test results that Gradle can't delete on Windows due to UTP file locks.
$resultsDir = "$repoRoot\build\app\outputs\androidTest-results\connected\debug"
if (Test-Path $resultsDir) {
    Remove-Item -Recurse -Force $resultsDir -ErrorAction SilentlyContinue
    Write-Host "Cleared stale test results."
}

# Build -t flags from the Tests array.
$tFlags = $Tests | ForEach-Object { "-t", $_ }

Set-Location $repoRoot
Write-Host "Running tests: $Tests"
& $patrol test @tFlags --dart-define-from-file=$EnvFile -d $Device
