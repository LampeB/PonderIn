param(
  [string]$Catalogue = 'docs/tests/behaviours.md',
  [string]$TestRoot = 'test',
  # Ratchet on High-risk behaviours with no test. Lower it in the same PR as
  # the test that turns one of them green; never raise it. It reaches 0 at the
  # end of lot B of docs/plans/2026-12-02-tests-by-behaviour.md.
  [int]$MaxHighUntested = 0,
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
# resolves, that each status agrees with its proofs, that High-risk
# behaviours with no test do not grow, and that the number of covered
# behaviours never drops below the base's (row by row). Prints a table by risk and the
# behaviour coverage, also written to the CI job summary.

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
# "rétrogradé : <raison>" note: a whole word, any space (ordinary or
# non-breaking) before the colon, and a non-empty reason after it.
$downgradeNote = '(?<!\w)(?<!non\s)rétrogradé\s*:\s*[^)\s]'
$reclassNote = '(?<!\w)(?<!non\s)reclassé\s*:\s*[^)\s]'
# The reason of a "rétrogradé :" note, or $null.
function Get-DowngradeReason([string]$cell) {
  if ($cell -match '(?<!\w)(?<!non\s)rétrogradé\s*:\s*([^)\s][^)]*)') { return $Matches[1].TrimEnd() }
  return $null
}
$forbidsProof = @($untested, $pending)

# Titles of the active test(), testWidgets() and group() calls of a Dart file.
# Comments are blanked and string literals masked (same length) so brackets
# can be paired; a title is the run of adjacent string literals that opens the
# call. A call is inactive when its own arguments hold `skip:` (not false or
# null), when it sits inside an inactive call, or when the file is @Skip.
# Interpolations stay as written, so cite a literal piece of the title.
$token = [regex]('(?s)/\*.*?\*/|//[^\n]*' +
  '|r?''''''.*?''''''|r?""".*?"""' +
  '|r?''(?:[^''\\$\n]|\\.|\$(?!\{)|\$\{[^{}]*\})*''' +
  '|r?"(?:[^"\\$\n]|\\.|\$(?!\{)|\$\{[^{}]*\})*"')
$callStart = [regex]'(?<![\w.$])(?:test|testWidgets|group)\s*\('
$activeSkip = [regex]'\bskip\s*:(?!\s*(?:false|null)\b)'
$brackets = [char[]]'()[]{}'
function Get-TestTitles([string]$source) {
  $literals = @{}
  $masked = $token.Replace($source, {
      param($m)
      if ($m.Value.StartsWith('/')) { return ' ' * $m.Length }
      $text = $m.Value.TrimStart('r')
      $quote = if ($text.StartsWith("'''") -or $text.StartsWith('"""')) { 3 } else { 1 }
      $literals[$m.Index] = @{ End = $m.Index + $m.Length; Text = $text.Substring($quote, $text.Length - 2 * $quote) }
      return 'Q' * $m.Length
    })
  # A skipped library, or one limited to a platform CI may not run, proves nothing.
  if ($masked -match '@(Skip|TestOn)\s*\(') { return }
  # Pair every bracket once.
  $closeOf = @{}
  $stack = [System.Collections.Generic.Stack[int]]::new()
  $i = $masked.IndexOfAny($brackets)
  while ($i -ge 0) {
    if ('([{'.Contains($masked[$i])) { $stack.Push($i) }
    elseif ($stack.Count -gt 0) { $closeOf[$stack.Pop()] = $i }
    $i = $masked.IndexOfAny($brackets, $i + 1)
  }
  $calls = foreach ($m in $callStart.Matches($masked)) {
    $open = $m.Index + $m.Length - 1
    if (-not $closeOf.ContainsKey($open)) { continue }
    $close = $closeOf[$open]
    # The call's own arguments, nested brackets skipped.
    $top = [System.Text.StringBuilder]::new()
    $j = $open + 1
    while ($j -lt $close) {
      $k = $masked.IndexOfAny($brackets, $j)
      if ($k -lt 0 -or $k -ge $close) { [void]$top.Append($masked, $j, $close - $j); break }
      [void]$top.Append($masked, $j, $k - $j)
      $j = if ($closeOf.ContainsKey($k)) { $closeOf[$k] + 1 } else { $k + 1 }
    }
    # Title: adjacent literals right after the parenthesis.
    $title = ''
    $j = $open + 1
    while ($true) {
      while ($j -lt $close -and [char]::IsWhiteSpace($masked[$j])) { $j++ }
      if (-not $literals.ContainsKey($j)) { break }
      $title += $literals[$j].Text
      $j = $literals[$j].End
    }
    [pscustomobject]@{ Open = $open; Close = $close; Title = $title; Skipped = $activeSkip.IsMatch($top.ToString()) }
  }
  $inactive = @($calls | Where-Object Skipped)
  foreach ($call in $calls) {
    if ($call.Skipped -or -not $call.Title) { continue }
    if ($inactive | Where-Object { $_.Open -lt $call.Open -and $call.Close -lt $_.Close }) { continue }
    $call.Title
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
  $looksLikeRow = $line -match '^\s*(>\s*)*\|' -or $line -match '^\s*[A-Za-z]+-?\d+\s*\|'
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
  if ($status -eq $partial -and $statusCell -notmatch '\(.+\)') {
    $errors.Add("${id}: status $status needs a note in parentheses saying what is missing")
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
    if ($file -notmatch '^[a-z0-9_]+(/[a-z0-9_]+)*$') {
      $errors.Add("${id}: test path '$file' must be a plain path under $TestRoot (lowercase folders, no .., no absolute path)")
      continue
    }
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
# Behaviour coverage, the main test measure: a behaviour is covered when a
# test proves it (verified) or pins its known defect; not-yet-delivered
# behaviours are left out of the count.
function Get-Coverage([string[]]$statusCells) {
  $covered = @($statusCells | Where-Object { $_.StartsWith($verified) -or $_.StartsWith($defect) }).Count
  $counted = @($statusCells | Where-Object { -not $_.StartsWith($pending) }).Count
  return @{ Covered = $covered; Counted = $counted }
}
$coverage = Get-Coverage @($rows.Values | ForEach-Object { $_.Note })
$rate = if ($coverage.Counted) { [math]::Round(100 * $coverage.Covered / $coverage.Counted, 1) } else { 0 }
$summary = @("### Behaviours ($($seen.Count) in $Catalogue)", '') + $table + @(
  '',
  "Behaviour coverage: $($coverage.Covered) / $($coverage.Counted) = $rate % (verified or known defect; not-yet-delivered left out).",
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
  $hasBaseGate = $baseScript.Length -gt 0
  $baseLines = @(git show "${BaseRef}:$BaseCatalogue" 2>$null)
  if ($LASTEXITCODE -ne 0 -and $hasBaseGate) {
    $errors.Add("the base has the gate but no $BaseCatalogue; a moved catalogue needs -BaseCatalogue")
  }
  $baseIds = @{}
  foreach ($line in $baseLines) {
    if ($line.TrimStart() -match '^\|\s*([A-Z]+-\d+)\s*\|') { $baseIds[$Matches[1]] = $true }
  }
  $baseUntestedIds = @{}
  foreach ($line in $baseLines) {
    $cells = $line.Trim().Trim('|').Split('|') | ForEach-Object { $_.Trim() }
    if ($line.TrimStart() -match '^\|\s*([A-Z]+-\d+)\s*\|' -and $cells.Count -eq 5 -and
        $cells[2] -eq 'E' -and $cells[3].StartsWith($untested)) { $baseUntestedIds[$Matches[1]] = $true }
  }
  # A High-risk behaviour may become untested, and raise the ceiling by one,
  # only when its note says why: "ajouté :" for a new row, "rétrogradé :" for
  # a row whose cited proof turned out to prove nothing.
  $added = @($rows.Keys | Where-Object {
      -not $baseUntestedIds.ContainsKey($_) -and $rows[$_].Risk -eq 'E' -and
      $rows[$_].Status -eq $untested -and (
        ($rows[$_].Note -match 'ajouté' -and -not $baseIds.ContainsKey($_)) -or
        ($rows[$_].Note -match $downgradeNote -and $baseIds.ContainsKey($_)))
    }).Count
  if ($baseScript -match '\[int\]\$MaxHighUntested\s*=\s*(\d+)' -and $MaxHighUntested -gt [int]$Matches[1] + $added) {
    $errors.Add("the ceiling rose from $($Matches[1]) to $MaxHighUntested with $added row(s) noted `"ajouté :`" or `"rétrogradé :`"; it may only go down")
  }
  # Coverage may not go down, nor rise by shrinking the list. Row by row,
  # against the base catalogue parsed once (risk and status cell by ID):
  # - a behaviour covered at base (verified or known defect) stays in the
  #   catalogue and stays covered, unless its note gives a NEW
  #   "rétrogradé : <raison>" (its proof turned out to prove nothing); a
  #   reason already written at base is stale and excuses nothing;
  # - a behaviour counted but not covered at base stays in the catalogue and
  #   does not become not-yet-delivered, unless its note says
  #   "reclassé : <raison>".
  # A gain elsewhere does not excuse a silent loss.
  $baseById = @{}
  foreach ($line in $baseLines) {
    $cells = $line.Trim().Trim('|').Split('|') | ForEach-Object { $_.Trim() }
    if ($line.TrimStart() -match '^\|\s*([A-Z]+-\d+)\s*\|' -and $cells.Count -eq 5) {
      $baseById[$Matches[1]] = @{ Risk = $cells[2]; Status = $cells[3] }
    }
  }
  foreach ($id in $baseById.Keys) {
    $was = $baseById[$id].Status
    $now = $rows[$id]
    if ($was.StartsWith($verified) -or $was.StartsWith($defect)) {
      if (-not $now) {
        $errors.Add("${id}: covered at base, removed from the catalogue (or no longer a valid row)")
      } elseif ($now.Status -notin @($verified, $defect)) {
        $reason = Get-DowngradeReason $now.Note
        if (-not $reason -or $reason -eq (Get-DowngradeReason $was)) {
          $errors.Add("${id}: covered at base, now $($now.Status) without a proof; write a new `"rétrogradé : <raison>`" in its status note (a reason already there at base does not count)")
        }
      }
    } elseif (-not $was.StartsWith($pending)) {
      # High-risk untested rows at base are checked just below.
      if ($baseById[$id].Risk -eq 'E' -and $was.StartsWith($untested)) { continue }
      if (-not $now) {
        $errors.Add("${id}: counted in the coverage at base, removed from the catalogue (or no longer a valid row); mark it $pending with `"reclassé : <raison>`" instead")
      } elseif ($now.Status -eq $pending -and $now.Note -notmatch $reclassNote) {
        $errors.Add("${id}: counted in the coverage at base, now $pending; write `"reclassé : <raison>`" in its status note")
      }
    }
  }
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
