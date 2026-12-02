param(
  [string]$Catalogue = 'docs/tests/behaviours.md',
  [string]$TestRoot = 'test',
  # Ratchet on High-risk behaviours with no test. Lower it in the same PR as
  # the test that turns one of them green; never raise it. It reaches 0 at the
  # end of lot B of docs/plans/2026-12-02-tests-by-behaviour.md.
  [int]$MaxHighUntested = 39
)

# Behaviour gate. Reads the V1 behaviour catalogue and checks that every
# proof reference (`dir/file#fragment`, a path under test/ without the
# _test.dart suffix and a literal piece of a test title) resolves, that each
# status agrees with its proofs, and that High-risk behaviours with no test do
# not grow. Prints a table by risk, also written to the CI job summary.

$ErrorActionPreference = 'Stop'
if (-not (Test-Path $Catalogue)) {
  throw "Behaviour catalogue not found: $Catalogue"
}

# Emoji built from code points so the script reads the same whatever the
# encoding its host assumes.
$verified = [char]::ConvertFromUtf32(0x2705)
$partial = [char]::ConvertFromUtf32(0x1F7E1)
$defect = [char]::ConvertFromUtf32(0x1F41E)
$untested = [char]::ConvertFromUtf32(0x274C)
$device = [char]::ConvertFromUtf32(0x1F4F5)
$pending = [char]::ConvertFromUtf32(0x23F3)
$statuses = @($verified, $partial, $defect, $untested, $device, $pending)
$needsProof = @($verified, $partial, $defect)
$forbidsProof = @($untested, $pending)

$errors = [System.Collections.Generic.List[string]]::new()
$seen = @{}
$sources = @{}
$counts = @{}
foreach ($risk in 'E', 'M', 'F') {
  $counts[$risk] = @{}
  foreach ($status in $statuses) { $counts[$risk][$status] = 0 }
}

$lineNumber = 0
foreach ($line in Get-Content -LiteralPath $Catalogue -Encoding utf8) {
  $lineNumber++
  if ($line -notmatch '^\|\s*[A-Z]+-\d+\s*\|') { continue }
  $cells = $line.Trim().Trim('|').Split('|') | ForEach-Object { $_.Trim() }
  if ($cells.Count -ne 5) {
    $errors.Add("line ${lineNumber}: expected 5 cells (ID, behaviour, R, status, proof), found $($cells.Count)")
    continue
  }
  $id, $behaviour, $risk, $statusCell, $proofCell = $cells

  if ($seen.ContainsKey($id)) {
    $errors.Add("${id}: duplicate ID (lines $($seen[$id]) and $lineNumber)")
  } else {
    $seen[$id] = $lineNumber
  }
  if ($risk -notin 'E', 'M', 'F') {
    $errors.Add("${id}: unknown risk '$risk'")
    continue
  }
  $status = $statuses | Where-Object { $statusCell.StartsWith($_) } | Select-Object -First 1
  if (-not $status) {
    $errors.Add("${id}: unknown status '$statusCell'")
    continue
  }
  $counts[$risk][$status]++

  $references = [regex]::Matches($proofCell, '`([^`#]+)#([^`]+)`')
  if ($proofCell -and $references.Count -eq 0) {
    $errors.Add("${id}: proof cell has no ``dir/file#fragment`` reference")
  }
  if ($status -in $needsProof -and $references.Count -eq 0) {
    $errors.Add("${id}: status $status needs at least one proof")
  }
  if ($status -in $forbidsProof -and $references.Count -gt 0) {
    $errors.Add("${id}: status $status cannot cite a proof")
  }
  foreach ($reference in $references) {
    $file = $reference.Groups[1].Value
    $fragment = $reference.Groups[2].Value
    $path = Join-Path $TestRoot "${file}_test.dart"
    if (-not $sources.ContainsKey($path)) {
      $sources[$path] = if (Test-Path -LiteralPath $path) {
        Get-Content -LiteralPath $path -Raw -Encoding utf8
      } else { $null }
    }
    if ($null -eq $sources[$path]) {
      $errors.Add("${id}: test file not found: $path")
    } elseif (-not $sources[$path].Contains($fragment)) {
      $errors.Add("${id}: '$fragment' not found in $path")
    }
  }
}

if ($seen.Count -eq 0) {
  throw "No behaviour rows found in $Catalogue"
}

$header = "| R | Total | $($statuses -join ' | ') |"
$table = @($header, "|---|---|$('---|' * $statuses.Count)")
foreach ($risk in 'E', 'M', 'F') {
  $row = $statuses | ForEach-Object { $counts[$risk][$_] }
  $sum = ($row | Measure-Object -Sum).Sum
  $table += "| $risk | $sum | $($row -join ' | ') |"
}
$highUntested = $counts['E'][$untested]
$summary = @("### Behaviours ($($seen.Count) in $Catalogue)", '') + $table + @(
  '',
  "High-risk behaviours without a test: $highUntested (ceiling $MaxHighUntested)."
)
$summary | ForEach-Object { Write-Host $_ }
if ($env:GITHUB_STEP_SUMMARY) {
  $summary | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
}

if ($highUntested -gt $MaxHighUntested) {
  $errors.Add("$highUntested High-risk behaviours are $untested, above the ceiling of $MaxHighUntested")
}
if ($errors.Count -gt 0) {
  $errors | ForEach-Object { Write-Host "ERROR: $_" }
  throw "Behaviour catalogue check failed with $($errors.Count) error(s)."
}
if ($highUntested -lt $MaxHighUntested) {
  Write-Host "Note: lower -MaxHighUntested to $highUntested in tool/check-behaviours.ps1."
}
