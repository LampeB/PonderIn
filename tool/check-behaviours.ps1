param(
  [string]$Catalogue = 'docs/tests/behaviours.md',
  [string]$TestRoot = 'test',
  # Ratchet on High-risk behaviours with no test. Lower it in the same PR as
  # the test that turns one of them green; never raise it. It reaches 0 at the
  # end of lot B of docs/plans/2026-12-02-tests-by-behaviour.md.
  [int]$MaxHighUntested = 45,
  # On a pull request, the base commit: the ceiling may not rise above the
  # base's, and a High-risk untested behaviour of the base may not leave the
  # count except by gaining a proof (its status note must say "reclassé" and
  # why, so the change is visible in review).
  [string]$BaseRef = '',
  # Catalogue path inside the base commit.
  [string]$BaseCatalogue = 'docs/tests/behaviours.md'
)

# Behaviour gate. Reads the V1 behaviour catalogue and checks that every
# proof reference (`dir/file#fragment`, a path under test/ without the
# _test.dart suffix and a literal piece of a test, testWidgets or group title)
# resolves, that each status agrees with its proofs, and that High-risk
# behaviours with no test do not grow. Prints a table by risk, also written to
# the CI job summary.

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

# Title of each test(), testWidgets() or group() call: the text between its
# opening parenthesis and the callback (the first `, (`), with adjacent string
# literals joined so a title split over two lines reads as one. Interpolations
# stay as written, so cite a literal piece of the title. Comments are removed
# first; a call followed by `skip:` before the next call is not a proof.
$titleCall = [regex]'(?s)(?<![\w.])(?:test|testWidgets|group)\s*\((.{0,600}?),\s*\('
$joint = [regex]'[''"]\s*\r?\n\s*r?[''"]'
$skipped = [regex]'\bskip\s*:\s*(?!false\b|null\b)'
function Get-TestTitles([string]$source) {
  $code = [regex]::Replace($source, '(?s)/\*.*?\*/', '')
  $code = [regex]::Replace($code, '(?m)^([^''"\n]*?)//.*$', '$1')
  $code = [regex]::Replace($code, '(?m)([;,)\]{}]\s*)//.*$', '$1')
  $calls = $titleCall.Matches($code)
  for ($i = 0; $i -lt $calls.Count; $i++) {
    $end = if ($i + 1 -lt $calls.Count) { $calls[$i + 1].Index } else { $code.Length }
    $body = $code.Substring($calls[$i].Index, $end - $calls[$i].Index)
    if ($skipped.IsMatch($body)) { continue }
    $joint.Replace($calls[$i].Groups[1].Value, '')
  }
}
$minimumFragment = 12

$errors = [System.Collections.Generic.List[string]]::new()
$seen = @{}
$rows = @{}
$sources = @{}
$counts = @{}
foreach ($risk in 'E', 'M', 'F') {
  $counts[$risk] = @{}
  foreach ($status in $statuses) { $counts[$risk][$status] = 0 }
}

$lineNumber = 0
foreach ($line in Get-Content -LiteralPath $Catalogue -Encoding utf8) {
  $lineNumber++
  $looksLikeRow = $line -match '^\s*\|' -or $line -match '^\s*[A-Za-z]+-?\d+\s*\|'
  if (-not $looksLikeRow) { continue }
  if (-not $line.StartsWith('|')) {
    $errors.Add("line ${lineNumber}: a table row must start with | in the first column")
    continue
  }
  if ($line -match '^\|\s*ID\s*\|' -or $line -match '^\|[-\s|]+\|\s*$') { continue }
  if ($line -notmatch '^\|\s*[A-Z]+-\d+\s*\|') {
    $errors.Add("line ${lineNumber}: table row without a valid ID (ZONE-NN)")
    continue
  }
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
  $rows[$id] = @{ Risk = $risk; Status = $status; Note = $statusCell }
  if ($status -in $device, $pending -and $statusCell -notmatch '\(.+\)') {
    $errors.Add("${id}: status $status needs a note in parentheses saying where it will be proved")
  }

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
    if ($fragment.Length -lt $minimumFragment) {
      $errors.Add("${id}: fragment '$fragment' is shorter than $minimumFragment characters")
    }
    $path = Join-Path $TestRoot "${file}_test.dart"
    if (-not $sources.ContainsKey($path)) {
      $sources[$path] = if (Test-Path -LiteralPath $path) {
        @(Get-TestTitles (Get-Content -LiteralPath $path -Raw -Encoding utf8))
      } else { $null }
    }
    if ($null -eq $sources[$path]) {
      $errors.Add("${id}: test file not found: $path")
    } elseif (-not ($sources[$path] | Where-Object { $_.Contains($fragment) })) {
      $errors.Add("${id}: '$fragment' is in no test, testWidgets or group title of $path")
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

if ($BaseRef) {
  git cat-file -e "${BaseRef}^{commit}" 2>$null
  if ($LASTEXITCODE -ne 0) {
    throw "Base commit not found: $BaseRef (the checkout needs the full history)."
  }
}
if ($BaseRef) {
  $baseScript = (git show "${BaseRef}:tool/check-behaviours.ps1" 2>$null) -join "`n"
  if ($LASTEXITCODE -ne 0) { Write-Host "Note: no behaviour gate at base $BaseRef; base comparison skipped." }
  if ($baseScript -match '\[int\]\$MaxHighUntested\s*=\s*(\d+)' -and $MaxHighUntested -gt [int]$Matches[1]) {
    $errors.Add("the ceiling rose from $($Matches[1]) to $MaxHighUntested; it may only go down")
  }
  $baseLines = @(git show "${BaseRef}:$BaseCatalogue" 2>$null)
  foreach ($line in $baseLines) {
    $line = $line.TrimStart()
    if ($line -notmatch '^\|\s*([A-Z]+-\d+)\s*\|') { continue }
    $cells = $line.Trim().Trim('|').Split('|') | ForEach-Object { $_.Trim() }
    if ($cells.Count -ne 5 -or $cells[2] -ne 'E' -or -not $cells[3].StartsWith($untested)) { continue }
    $id = $cells[0]
    $now = $rows[$id]
    if (-not $now) {
      $errors.Add("${id}: High-risk untested at base, removed from the catalogue")
    } elseif (($now.Risk -ne 'E' -or $now.Status -in $device, $pending) -and $now.Note -notmatch 'reclassé') {
      $errors.Add("${id}: High-risk untested at base, now $($now.Risk) $($now.Status) without a proof; write `"reclassé : <raison>`" in its status note")
    }
  }
}

if ($BaseRef -and $highUntested -lt $MaxHighUntested) {
  $errors.Add("$highUntested High-risk behaviours are $untested, below the ceiling of ${MaxHighUntested}; lower -MaxHighUntested to $highUntested in this PR")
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
