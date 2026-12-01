param(
  [double]$Minimum = 89.1,
  [string]$LcovPath = 'coverage/lcov.info'
)

# Line-coverage floor for the host suite (layers Unit, Widget, Data and Flow
# of docs/tests/writing-tests.md). Code generators' output (*.g.dart,
# *.freezed.dart) is not ours to test, and Drift table classes under
# lib/data/datasources/local/tables/ are only read by the generator (their
# getters never run, so they are always 0 %). Both are reported but excluded
# from the floor. tables/ must only hold Drift table declarations: the script
# fails as soon as a test executes any line there, so tested logic placed there
# cannot hide from the floor (untested logic would still be excluded). The floor compares the exact ratio; only the
# display is rounded. Files no test imports are absent from lcov, so they do
# not count at all; the planned Flow layer (lot 3, test/flows/) will load the
# whole app to narrow that gap. Raise the floor as coverage grows; never lower it to pass (see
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
$tables = $false
$executedTables = @()
foreach ($line in Get-Content $LcovPath) {
  if ($line -match '^SF:(.*)$') {
    $path = $Matches[1] -replace '\\', '/'
    $tables = $path -match '(^|/)lib/data/datasources/local/tables/'
    $generated = $tables -or $path -match '\.(g|freezed)\.dart$'
  } elseif ($line -match '^DA:\d+,(\d+)') {
    $covered = [int64]$Matches[1] -gt 0
    $total++
    if ($covered) { $hit++ }
    if ($covered -and $tables -and $executedTables -notcontains $path) {
      $executedTables += $path
    }
    if (-not $generated) {
      $ownTotal++
      if ($covered) { $ownHit++ }
    }
  }
}

if ($executedTables.Count -gt 0) {
  throw "Executed code under the excluded Drift tables folder: $($executedTables -join ', '). Move logic out of lib/data/datasources/local/tables/."
}

if ($ownTotal -eq 0) {
  throw 'Coverage report contains no executable non-generated lines.'
}

$all = [math]::Round((100 * $hit / $total), 1)
$ownExact = 100 * $ownHit / $ownTotal
$own = [math]::Round($ownExact, 1)
$report = @(
  "Line coverage without generated code and Drift tables: $own% ($ownHit/$ownTotal), floor $Minimum%",
  "Line coverage including generated code: $all% ($hit/$total), informational"
)
$report | ForEach-Object { Write-Host $_ }
if ($env:GITHUB_STEP_SUMMARY) {
  $report | ForEach-Object { "- $_" } | Add-Content -Path $env:GITHUB_STEP_SUMMARY
}
if ($ownExact -lt $Minimum) {
  throw "Line coverage without generated code $([math]::Round($ownExact, 2))% fell below the $Minimum% floor."
}
