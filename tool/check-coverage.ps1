param(
  [double]$Minimum = 88.0,
  [string]$LcovPath = 'coverage/lcov.info'
)

# Line-coverage floor for the host suite (layers Unit, Widget, Data and Flow
# of docs/tests/writing-tests.md). Code generators' output (*.g.dart,
# *.freezed.dart) is not ours to test, so it is reported but excluded from the
# floor. Raise the floor as coverage grows; never lower it to pass (see
# docs/plans/2026-11-30-test-pyramid.md).

$ErrorActionPreference = 'Stop'
if (-not (Test-Path $LcovPath)) {
  throw "Coverage report not found: $LcovPath"
}

$total = 0
$hit = 0
$ownTotal = 0
$ownHit = 0
$generated = $false
foreach ($line in Get-Content $LcovPath) {
  if ($line -match '^SF:(.*)$') {
    $generated = $Matches[1] -match '\.(g|freezed)\.dart$'
  } elseif ($line -match '^DA:\d+,(\d+)') {
    $covered = [int64]$Matches[1] -gt 0
    $total++
    if ($covered) { $hit++ }
    if (-not $generated) {
      $ownTotal++
      if ($covered) { $ownHit++ }
    }
  }
}

if ($ownTotal -eq 0) {
  throw 'Coverage report contains no executable non-generated lines.'
}

$all = [math]::Round((100 * $hit / $total), 1)
$own = [math]::Round((100 * $ownHit / $ownTotal), 1)
$report = @(
  "Line coverage without generated code: $own% ($ownHit/$ownTotal), floor $Minimum%",
  "Line coverage including generated code: $all% ($hit/$total), informational"
)
$report | ForEach-Object { Write-Host $_ }
if ($env:GITHUB_STEP_SUMMARY) {
  $report | ForEach-Object { "- $_" } | Add-Content -Path $env:GITHUB_STEP_SUMMARY
}
if ($own -lt $Minimum) {
  throw "Line coverage without generated code $own% fell below the $Minimum% floor."
}
