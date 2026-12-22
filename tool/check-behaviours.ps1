param(
  [string]$Catalogue = 'docs/tests/behaviours.md',
  [string]$TestRoot = 'test',
  # The proofs made on a device: tests on an emulator, and the results of the
  # acceptance test on a phone.
  [string]$PatrolRoot = 'patrol_test',
  [string]$AcceptanceSheet = 'docs/tests/v1-acceptance.md',
  # Ratchet on High-risk behaviours with no test. Lower it in the same PR as
  # the test that turns one of them green; never raise it. It reaches 0 at the
  # end of lot B of docs/plans/2026-12-02-tests-by-behaviour.md.
  [int]$MaxHighUntested = 0,
  # On a pull request, the base commit: the ceiling may not rise above the
  # base's, a High-risk untested behaviour of the base may not leave the
  # count except by gaining a proof or a new "reclassified: <reason>", a row
  # covered at base stays covered except with a new "downgraded: <reason>",
  # and a row counted at base leaves the count only through ⏳ with a new
  # "reclassified: <reason>" (row by row; see docs/tests/behaviours.md).
  [string]$BaseRef = '',
  # Catalogue path inside the base commit.
  [string]$BaseCatalogue = 'docs/tests/behaviours.md'
)

# Per-feature target (Thomas's decision of 6 December 2026): every feature of
# the catalogue (a `## n. Title` section) has at least this share of its
# counted behaviours covered. A global rate above the target hides nothing.
$FeatureTarget = 90
# Features still below the target, by section number, with the floor (in %)
# their coverage may not go below. A feature leaves this list as soon as it
# reaches the target, and the list may not grow nor a floor go down (checked
# against the base on a pull request). Each entry says why it is below.
$BelowTarget = @{
  '13' = 88 # Hands-free: the three missing rows need a real phone (HF-23 a phone call, HF-24 a locked screen, HF-25 a Bluetooth headset); batch 4 tries HF-23 and HF-24 on the emulator
  '19' = 81.25 # Reminders: the three missing rows (REM-14, REM-15, REM-16) are device-only; batch 4 proves REM-15 and REM-16 in E2E
  '22' = 75 # Bundled content: CONT-04 needs a human proofreading of the content, no test can prove it
}

# Behaviour gate. Reads the V1 behaviour catalogue and checks that every
# proof reference (`dir/file#fragment`, a path under test/ without the
# _test.dart suffix and a literal piece of a test, testWidgets or group title;
# `patrol_test/file#fragment` for a test on an emulator;
# `docs/tests/v1-acceptance#ID` for a row of the phone acceptance sheet)
# resolves, that each status agrees with its proofs, that High-risk
# behaviours with no test do not grow, and that the number of covered
# behaviours never drops below the base's (row by row). Prints a table by risk and the
# behaviour coverage, also written to the CI job summary.

$ErrorActionPreference = 'Stop'
# git prints UTF-8: decode its output as such whatever the console's code page
# (Git Bash on Windows), or the base statuses read as "?".
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
$OutputEncoding = [System.Text.UTF8Encoding]::new($false)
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
$arrow = [char]::ConvertFromUtf32(0x2192)
$statuses = @($verified, $partial, $defect, $untested, $device, $pending)
$needsProof = @($verified, $partial, $defect)
# "downgraded: <reason>", "reclassified: <reason>" and "added: <reason>"
# notes: a whole word, not negated ("not", "no", "non"), any space (ordinary or
# non-breaking) before the colon, and a non-empty reason after it. The reason
# must be NEW: the same row's reason at base is stale and excuses nothing. This
# is a review aid, not a lock; the reviewers read every such note.
# Until 12 December 2026 the catalogue wrote these words, the risk letters and
# the proof notes in French. The catalogue being checked must use the English
# words (a French note there counts for nothing), but a base commit may still
# hold the French ones: they are read on the base only, so a stale French
# reason renamed in English stays stale.
$noteWords = @{ downgraded = 'downgraded'; reclassified = 'reclassified'; added = 'added' }
$baseNoteWords = @{ downgraded = 'downgraded|rétrogradé'; reclassified = 'reclassified|reclassé'; added = 'added|ajouté' }
$noteGuard = '(?<!\w)(?<!\b(?:not|no|non|pas)[\s-]+)'
# The reason of a "<word>:" note in a status cell (a pattern of words),
# whitespace-normalised, or $null.
function Get-NoteReason([string]$cell, [string]$words) {
  if ($cell -match "${noteGuard}(?:$words)\s*:\s*([^)\s][^)]*)") { return ($Matches[1] -replace '\s+', ' ').Trim() }
  return $null
}
# True when $nowCell gives a "<key>:" reason that $baseCell (same row at base,
# French words accepted) did not.
function Test-NewNote([string]$nowCell, [string]$baseCell, [string]$key) {
  $reason = Get-NoteReason $nowCell $noteWords[$key]
  return [bool]$reason -and $reason -ine (Get-NoteReason $baseCell $baseNoteWords[$key])
}
# Risk letters: H high, M medium, L low. A base row may still use the French
# letters E (élevé) and F (faible).
$risks = @('H', 'M', 'L')
$baseRiskOf = @{ E = 'H'; F = 'L' }
$forbidsProof = @($untested, $pending)

# Titles of the active test(), testWidgets() and group() calls of a Dart file
# (under patrol_test/: patrolTest() and its wrapper isolatedPatrolTest(), not
# group(), whose tests may all be skipped).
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
$patrolCallStart = [regex]'(?<![\w.$])(?:patrolTest|isolatedPatrolTest|group)\s*\('
$activeSkip = [regex]'\bskip\s*:(?!\s*(?:false|null)\b)'
$brackets = [char[]]'()[]{}'
function Get-TestTitles([string]$source, [regex]$callStart) {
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
    $cited = -not ($callStart -eq $patrolCallStart -and $m.Value.StartsWith('group'))
    [pscustomobject]@{ Open = $open; Close = $close; Cited = $cited; Title = $title; Skipped = $activeSkip.IsMatch($top.ToString()) }
  }
  $inactive = @($calls | Where-Object Skipped)
  foreach ($call in $calls) {
    if ($call.Skipped -or -not $call.Title -or -not $call.Cited) { continue }
    if ($inactive | Where-Object { $_.Open -lt $call.Open -and $call.Close -lt $_.Close }) { continue }
    $call.Title
  }
}
$minimumFragment = 12
# A proof of a proof cell: `file#fragment`.
$proofReference = [regex]'`([^`#]+)#([^`]+)`'
# Pyramid level of a proof by its top folder under test/ (docs/tests/README.md).
# The lowest proof of a behaviour takes no note; a proof higher up says right
# after it what it adds (Thomas's rules, docs/plans/2026-12-07-revalidations.md):
# "(part: <reason>)" for another part of the outcome (it counts), or
# "(revalidation: <reason>)" for the same check redone higher (it does not).
# A test at the root of test/ counts as unit. Numbers follow LEVELS and
# FLUTTER_FOLDERS in tool/test_report.py; this gate is stricter and refuses a
# folder outside the pyramid (test/helpers/), which the report counts as unit.
# patrol_test/ is the E2E level. The phone acceptance sheet, a result written
# by hand, comes after every test.
$acceptanceProof = 'docs/tests/v1-acceptance'
$levelOf = @{ '' = 0; unit = 0; seed = 0; widget = 1; integration = 2; flows = 3; patrol_test = 4; golden = 5; $acceptanceProof = 6 }
$levelNote = [regex]'^\s*\(\s*(revalidation|part):\s*((?:(?!(?i:<br))[^()\s])(?:(?!(?i:<br))[^()])*)\)'
# A reason needs a letter or a digit once HTML entities are dropped: spaces,
# entities such as &nbsp;, punctuation or the invisible Hangul fillers alone
# are no reason.
$htmlEntity = [regex]'&[^;\s]+;'
$realReason = [regex]'\p{N}|(?![\u115F\u1160\u3164\uFFA0])\p{L}'
$levelMarker = [regex]'(?i)\(\s*(revalidation|part)\w*'
# Any parenthesis right after a proof must be a well-formed note: the word,
# then the colon with no space before it (the French "(revalidation : …)" and
# "(partie : …)" of before 12 December are refused). The marker also catches
# the French "(partie".
$levelWord = [regex]'^\s*\('

$errors = [System.Collections.Generic.List[string]]::new()

# The acceptance sheet: ID -> its row. Every line with a | is a row of results,
# and starts with it: a row written any other way (indented, quoted, without
# the leading bar, in a comment or a code block) could hide a newer result.
$acceptance = @{}
$hasSheet = Test-Path -LiteralPath $AcceptanceSheet
if ($hasSheet) {
  foreach ($line in Get-Content -LiteralPath $AcceptanceSheet -Encoding utf8) {
    if ($line -match '<!--|```|~~~') { $errors.Add("${AcceptanceSheet}: no comment nor code block in the sheet, a row inside would be ambiguous: '$line'"); continue }
    if (-not $line.Contains('|') -or $line -match '^\|\s*ID\s*\|' -or $line -match '^\|[-\s|]+\|\s*$') { continue }
    if (-not $line.StartsWith('|')) { $errors.Add("${AcceptanceSheet}: a table row must start with | in the first column: '$line'"); continue }
    $cells = @($line.Trim() -replace '^\||\|$', '' -split '\|' | ForEach-Object { $_.Trim() })
    $rowId = $cells[0]
    if ($cells.Count -ne 6) {
      $errors.Add("${AcceptanceSheet}, ${rowId}: expected 6 cells (ID, action and expected result, result, date, device, commit), found $($cells.Count)")
      continue
    }
    if ($rowId -cnotmatch '^[A-Z]+-\d+$') { $errors.Add("${AcceptanceSheet}: '$rowId' is not a behaviour ID"); continue }
    if ($cells[2] -cnotin @('OK', 'KO', 'to do')) { $errors.Add("${AcceptanceSheet}, ${rowId}: unknown result '$($cells[2])' (OK, KO or to do)") }
    # Both sides of the arrow, as in the catalogue, and long enough to say something.
    $steps = @($htmlEntity.Replace($cells[1], '') -split $arrow | ForEach-Object { $_.Trim() })
    if ($steps.Count -ne 2 -or @($steps | Where-Object { $_.Length -lt $minimumFragment -or -not $realReason.IsMatch($_) }).Count) {
      $errors.Add("${AcceptanceSheet}, ${rowId}: write `"action $arrow expected result`", at least $minimumFragment characters each, not '$($cells[1])'")
    }
    if ($acceptance.ContainsKey($rowId)) { $errors.Add("${AcceptanceSheet}: two rows for $rowId"); continue }
    $acceptance[$rowId] = @{ Result = $cells[2]; Date = $cells[3]; Device = $cells[4]; Commit = $cells[5] }
  }
}
# Behaviours whose device cell also names the accessory used, by its kind.
$accessoryOf = @{ 'TYPE-12' = @('keyboard'); 'HF-25' = @('headset', 'car') }
# Why the sheet does not prove the behaviour $id (nothing when it does): its
# row holds OK, a past day, "phone, Android version[, accessory]" and the full id of the tested commit,
# which on a pull request is in the history of the base (a commit left on a
# branch disappears when its pull request is squashed).
function Get-AcceptanceErrors([string]$id) {
  if (-not $hasSheet) { return "acceptance sheet not found: $AcceptanceSheet" }
  $row = $acceptance[$id]
  if (-not $row) { return "no row $id in $AcceptanceSheet" }
  if ($row.Result -cne 'OK') { return "no proof in ${AcceptanceSheet}: its result is '$($row.Result)', not OK" }
  $day = [datetime]::MinValue
  $isDay = [datetime]::TryParseExact($row.Date, 'yyyy-MM-dd', [cultureinfo]::InvariantCulture, 'None', [ref]$day)
  # One day of margin: the tester's day may be ahead of UTC.
  if (-not $isDay -or $day -gt [datetime]::UtcNow.Date.AddDays(1)) {
    "no proof in ${AcceptanceSheet}: its date '$($row.Date)' is not a past day (YYYY-MM-DD)"
  }
  $phone, $system, $accessory = $htmlEntity.Replace($row.Device, '') -split ',', 3 | ForEach-Object { $_.Trim() }
  if (-not $realReason.IsMatch("$phone") -or "$system" -cnotmatch '^Android \d+(\.\d+)*$') {
    "no proof in ${AcceptanceSheet}: its device '$($row.Device)' is not a phone and its Android version (`"Galaxy S22, Android 15`")"
  } elseif ($accessoryOf.ContainsKey($id) -and "$accessory" -notmatch "\b(?:$($accessoryOf[$id] -join '|'))\b") {
    "no proof in ${AcceptanceSheet}: its device '$($row.Device)' names no $($accessoryOf[$id] -join ' or ') after the Android version"
  }
  if ($row.Commit -cnotmatch '^[0-9a-f]{40}$') {
    "no proof in ${AcceptanceSheet}: its commit '$($row.Commit)' is not a full commit id (40 characters)"
  } elseif ($BaseRef) {
    git merge-base --is-ancestor $row.Commit $BaseRef 2>$null
    if ($LASTEXITCODE -ne 0) { return "no proof in ${AcceptanceSheet}: its commit $($row.Commit) is not in the history of the base" }
    # Same day of margin, for a tester behind UTC.
    $built = [DateTimeOffset]::FromUnixTimeSeconds([long](git show -s --format=%ct $row.Commit)).UtcDateTime.Date
    if ($isDay -and $day.AddDays(1) -lt $built) { "no proof in ${AcceptanceSheet}: its date '$($row.Date)' is before its commit ($($built.ToString('yyyy-MM-dd')))" }
  }
}

$seen = @{}
$rows = @{}
$sources = @{}
$counts = @{}
foreach ($risk in $risks) {
  $counts[$risk] = @{}
  foreach ($status in $statuses) { $counts[$risk][$status] = 0 }
}

$lineNumber = 0
# The feature of a row: the number and title of the `## n. Title` section above it.
$feature = $null
$featureTitles = [ordered]@{}
foreach ($line in Get-Content -LiteralPath $Catalogue -Encoding utf8) {
  $lineNumber++
  if ($line -match '^##\s+(\d+)\.\s+(.+?)\s*$') {
    $feature = $Matches[1]
    if ($featureTitles.Contains($feature)) { $errors.Add("line ${lineNumber}: feature $feature has two sections") }
    $featureTitles[$feature] = $Matches[2]
    continue
  }
  if ($line -match '^#{1,2}\s') { $feature = $null }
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
  if ($risk -notin $risks) {
    $errors.Add("${id}: unknown risk '$risk'")
    continue
  }
  $status = $statuses | Where-Object { $statusCell.StartsWith($_) } | Select-Object -First 1
  if (-not $status) {
    $errors.Add("${id}: unknown status '$statusCell'")
    continue
  }
  $counts[$risk][$status]++
  $rows[$id] = @{ Risk = $risk; Status = $status; Note = $statusCell; Feature = $feature; Proof = $proofCell }
  # Once the features begin, a row outside a numbered section would escape
  # the per-feature target.
  if ($featureTitles.Count -and -not $feature) {
    $errors.Add("${id}: row outside a numbered feature section (``## n. Title``)")
  }
  if ($status -in $device, $pending -and $statusCell -notmatch '\(.+\)') {
    $errors.Add("${id}: status $status needs a note in parentheses saying where it will be proved")
  }
  if ($status -eq $partial -and $statusCell -notmatch '\(.+\)') {
    $errors.Add("${id}: status $status needs a note in parentheses saying what is missing")
  }

  $references = $proofReference.Matches($proofCell)
  if ($proofCell -and $references.Count -eq 0) {
    $errors.Add("${id}: proof cell has no ``dir/file#fragment`` reference")
  }
  if ($status -in $needsProof -and $references.Count -eq 0) {
    $errors.Add("${id}: status $status needs at least one proof")
  }
  if ($status -in $forbidsProof -and $references.Count -gt 0) {
    $errors.Add("${id}: status $status cannot cite a proof")
  }
  # Each proof's level and the note that follows it, if any (up to the next proof).
  $proofLevels = @(for ($r = 0; $r -lt $references.Count; $r++) {
      $start = $references[$r].Index + $references[$r].Length
      $end = if ($r + 1 -lt $references.Count) { $references[$r + 1].Index } else { $proofCell.Length }
      $after = $proofCell.Substring($start, $end - $start)
      $parts = @($references[$r].Groups[1].Value -split '/')
      $top = if ($references[$r].Groups[1].Value -ceq $acceptanceProof) { $acceptanceProof } elseif ($parts.Count -gt 1) { $parts[0] } else { '' }
      $note = $levelNote.Match($after)
      if ($note.Success -and -not $realReason.IsMatch($htmlEntity.Replace($note.Groups[2].Value, ''))) { $note = [System.Text.RegularExpressions.Match]::Empty }
      if ($levelWord.IsMatch($after) -and -not $note.Success) {
        $errors.Add("${id}: malformed note after ``$($references[$r].Value.Trim('`'))``; write `"(part: <reason>)`" or `"(revalidation: <reason>)`", in lower case, with a real reason, no parenthesis and no ``<br>`` inside")
      }
      # Past the note right after the proof, no other note may sit in this segment.
      $rest = if ($note.Success) { $after.Substring($note.Length) }
      elseif ($levelWord.IsMatch($after)) { $after.Substring($levelWord.Match($after).Length) }
      else { $after }
      if ($levelMarker.IsMatch($rest)) {
        $errors.Add("${id}: a note does not follow its proof; write it right after the reference it qualifies")
      }
      [pscustomobject]@{
        Proof = $references[$r].Value.Trim('`'); Level = $levelOf[$top]; Folder = $top
        Noted = $note.Success
      }
    })
  foreach ($proof in $proofLevels | Where-Object { $null -eq $_.Level }) {
    $errors.Add("${id}: no pyramid level for the folder '$($proof.Folder)' of ``$($proof.Proof)``")
  }
  if ($references.Count -and $levelMarker.IsMatch($proofCell.Substring(0, $references[0].Index))) {
    $errors.Add("${id}: a note does not follow its proof; write it right after the reference it qualifies")
  }
  $plain = @($proofLevels | Where-Object { -not $_.Noted -and $null -ne $_.Level })
  if (-not $plain.Count -and @($proofLevels | Where-Object Noted).Count) {
    $errors.Add("${id}: every proof carries a note; the lowest one counts and takes no note")
  } elseif ($plain.Count) {
    $lowest = ($plain | Measure-Object -Property Level -Minimum).Minimum
    foreach ($proof in $proofLevels) {
      if ($null -eq $proof.Level) { continue }
      if (-not $proof.Noted -and $proof.Level -gt $lowest) {
        $errors.Add("${id}: ``$($proof.Proof)`` sits above the behaviour's lowest level; write `"(part: <what it proves on top>)`" or `"(revalidation: <the same check, redone in the context of this level>)`" after it, or remove it")
      }
      if ($proof.Noted -and $proof.Level -le $lowest) {
        $errors.Add("${id}: ``$($proof.Proof)`` carries a note at or below the lowest proof without a note; the lowest proof counts and takes no note, only a proof higher up takes one")
      }
    }
  }
  foreach ($reference in $references) {
    $file = $reference.Groups[1].Value
    $fragment = $reference.Groups[2].Value
    if ($file -ceq $acceptanceProof) {
      if ($status -eq $defect) { $errors.Add("${id}: an acceptance result cannot record a known defect; cite the test that pins it") }
      if ($fragment -cne $id) { $errors.Add("${id}: a behaviour must cite its own row of the acceptance sheet, ``$acceptanceProof#$id``") }
      foreach ($problem in Get-AcceptanceErrors $fragment) { $errors.Add("${id}: $problem") }
      continue
    }
    if ($file -notmatch '^[a-z0-9_]+(/[a-z0-9_]+)*$') {
      $errors.Add("${id}: test path '$file' must be a plain path under $TestRoot (lowercase folders, no .., no absolute path)")
      continue
    }
    if ($fragment.Length -lt $minimumFragment) {
      $errors.Add("${id}: fragment '$fragment' is shorter than $minimumFragment characters")
    }
    $onEmulator = $file.StartsWith('patrol_test/')
    if ($onEmulator -and $file -match '/helpers/') {
      $errors.Add("${id}: '$file' is under helpers/; a helper is no proof")
      continue
    }
    $path = if ($onEmulator) { Join-Path $PatrolRoot "$($file.Substring('patrol_test/'.Length))_test.dart" } else { Join-Path $TestRoot "${file}_test.dart" }
    if (-not $sources.ContainsKey($path)) {
      $sources[$path] = if (Test-Path -LiteralPath $path) {
        @(Get-TestTitles (Get-Content -LiteralPath $path -Raw -Encoding utf8) $(if ($onEmulator) { $patrolCallStart } else { $callStart }))
      } else { $null }
    }
    if ($null -eq $sources[$path]) {
      $errors.Add("${id}: test file not found: $path")
    } elseif (-not ($sources[$path] | Where-Object { $_.Contains($fragment) })) {
      $errors.Add("${id}: '$fragment' is in no $(if ($onEmulator) { 'patrolTest or isolatedPatrolTest' } else { 'test, testWidgets or group' }) title of $path")
    }
  }
}

foreach ($rowId in $acceptance.Keys) {
  if (-not $seen.ContainsKey($rowId)) { $errors.Add("${AcceptanceSheet}, ${rowId}: no such behaviour in $Catalogue") }
}

if ($seen.Count -eq 0) {
  throw "No behaviour rows found in $Catalogue"
}

$header = "| R | Total | $($statuses -join ' | ') |"
$table = @($header, "|---|---|$('---|' * $statuses.Count)")
foreach ($risk in $risks) {
  $row = $statuses | ForEach-Object { $counts[$risk][$_] }
  $sum = ($row | Measure-Object -Sum).Sum
  $table += "| $risk | $sum | $($row -join ' | ') |"
}
$highUntested = $counts['H'][$untested]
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
# Coverage by feature, against the per-feature target.
$featureTable = @('', "Coverage by feature (target $FeatureTarget %):", '', '| # | Feature | Covered | Rate | Target |', '|---|---|---|---|---|')
foreach ($number in $featureTitles.Keys) {
  $featureCoverage = Get-Coverage @($rows.Values | Where-Object { $_.Feature -eq $number } | ForEach-Object { $_.Note })
  if (-not $featureCoverage.Counted) {
    $featureTable += "| $number | $($featureTitles[$number]) | 0 / 0 | - | none counted |"
    if ($BelowTarget.ContainsKey($number)) { $errors.Add("feature ${number}: listed in `$BelowTarget but counts no behaviour; remove it from the list") }
    continue
  }
  $exact = 100 * $featureCoverage.Covered / $featureCoverage.Counted
  # Rounded down: a rate just under the target never shows as the target.
  $shown = [math]::Floor($exact * 10) / 10
  if ($BelowTarget.ContainsKey($number)) {
    $floor = [double]$BelowTarget[$number]
    $state = "below, floor $floor %"
    if ($exact -ge $FeatureTarget) {
      $errors.Add("feature $number ($($featureTitles[$number])): $shown % reaches the $FeatureTarget % target; remove it from `$BelowTarget in tool/check-behaviours.ps1")
    } elseif ($exact -lt $floor) {
      $errors.Add("feature $number ($($featureTitles[$number])): $shown % fell below its floor of $floor %")
    }
  } else {
    $state = if ($exact -ge $FeatureTarget) { 'met' } else { 'MISSED' }
    if ($exact -lt $FeatureTarget) {
      $errors.Add("feature $number ($($featureTitles[$number])): $($featureCoverage.Covered) / $($featureCoverage.Counted) = $shown %, below the $FeatureTarget % target")
    }
  }
  $featureTable += "| $number | $($featureTitles[$number]) | $($featureCoverage.Covered) / $($featureCoverage.Counted) | $shown % | $state |"
}
foreach ($number in $BelowTarget.Keys) {
  if (-not $featureTitles.Contains($number)) { $errors.Add("feature ${number}: listed in `$BelowTarget but no such section in $Catalogue") }
}
if ($featureTitles.Count) { $summary += $featureTable }
$summary | ForEach-Object { Write-Host $_ }
if ($env:GITHUB_STEP_SUMMARY) {
  $summary | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
}

# Where the closest proof of a proof cell runs: 0 under test/ (the host), 1 on
# an emulator, 2 on a phone (the acceptance sheet), $null without a proof.
$proofPlaces = @('a test under test/', 'an emulator test')
function Get-ProofPlace([string]$cell) {
  $places = foreach ($reference in $proofReference.Matches($cell)) {
    $file = $reference.Groups[1].Value
    if ($file -ceq $acceptanceProof) { 2 } elseif ($file.StartsWith('patrol_test/')) { 1 } else { 0 }
  }
  return ($places | Measure-Object -Minimum).Minimum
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
  # Base rows, parsed once: risk (French letters mapped) and status cell by ID.
  $baseById = @{}
  foreach ($line in $baseLines) {
    $cells = $line.Trim().Trim('|').Split('|') | ForEach-Object { $_.Trim() }
    if ($line.TrimStart() -match '^\|\s*([A-Z]+-\d+)\s*\|' -and $cells.Count -eq 5) {
      $baseRisk = if ($baseRiskOf.ContainsKey($cells[2])) { $baseRiskOf[$cells[2]] } else { $cells[2] }
      $baseById[$Matches[1]] = @{ Risk = $baseRisk; Status = $cells[3]; Proof = $cells[4] }
    }
  }
  # The list of features below the target may only shrink, and a floor only rise.
  if ($hasBaseGate) {
    $baseBelow = @{}
    $inList = $false
    foreach ($baseLine in $baseScript -split "`n") {
      if ($baseLine -match '^\$BelowTarget\s*=\s*@\{') { $inList = $true; continue }
      if ($inList -and $baseLine -match '^\}') { break }
      if ($inList -and $baseLine -match "^\s*'(\d+)'\s*=\s*([\d.]+)") { $baseBelow[$Matches[1]] = [double]$Matches[2] }
    }
    $baseHasTarget = $baseScript -match '\$FeatureTarget\s*='
    if ($baseScript -match '(?m)^\$FeatureTarget\s*=\s*([\d.]+)' -and $FeatureTarget -lt [double]$Matches[1]) {
      $errors.Add("feature target lowered from $($Matches[1]) % to $FeatureTarget %; it may only rise")
    }
    foreach ($number in $BelowTarget.Keys) {
      if ($baseHasTarget -and -not $baseBelow.ContainsKey($number)) {
        $errors.Add("feature ${number}: added to `$BelowTarget; a feature that met the target at base may not be excused")
      } elseif ($baseBelow.ContainsKey($number) -and [double]$BelowTarget[$number] -lt $baseBelow[$number]) {
        $errors.Add("feature ${number}: floor lowered from $($baseBelow[$number]) % to $($BelowTarget[$number]) %; a floor may only rise")
      }
    }
  }
  # A High-risk behaviour may become untested, and raise the ceiling by one,
  # only when its note says why: "added:" for a new row, a new
  # "downgraded:" for a row whose cited proof turned out to prove nothing
  # (so the row cited a proof at base: verified, partial or known defect; a
  # row untested, device-only or not shipped at base had no proof to lose).
  $added = @($rows.Keys | Where-Object {
      $base = $baseById[$_]
      -not ($base -and $base.Risk -eq 'H' -and $base.Status.StartsWith($untested)) -and
      $rows[$_].Risk -eq 'H' -and $rows[$_].Status -eq $untested -and (
        (-not $base -and [bool](Get-NoteReason $rows[$_].Note $noteWords.added)) -or
        ($base -and @($needsProof | Where-Object { $base.Status.StartsWith($_) }).Count -and
          (Test-NewNote $rows[$_].Note $base.Status 'downgraded')))
    }).Count
  if ($baseScript -match '\[int\]\$MaxHighUntested\s*=\s*(\d+)' -and $MaxHighUntested -gt [int]$Matches[1] + $added) {
    $errors.Add("the ceiling rose from $($Matches[1]) to $MaxHighUntested with $added row(s) noted `"added:`" or with a new `"downgraded:`"; it may only go down")
  }
  # Coverage may not go down, nor rise by shrinking the list. Row by row:
  # - a behaviour covered at base (verified or known defect) stays in the
  #   catalogue and stays covered, unless its note gives a new
  #   "downgraded: <reason>" (its proof turned out to prove nothing);
  # - a behaviour counted but not covered at base stays in the catalogue and
  #   becomes not-yet-delivered only with a new "reclassified: <reason>";
  # - a High-risk untested behaviour at base stays in the catalogue and leaves
  #   High-risk untested only with a proof or a new "reclassified: <reason>".
  # A gain elsewhere does not excuse a silent loss.
  foreach ($id in $baseById.Keys) {
    $was = $baseById[$id].Status
    $now = $rows[$id]
    # A proof made on a device completes a proof that runs on every PR, it does
    # not take its place, unless a new "downgraded:" says that one proved nothing.
    if ($now) {
      $wasPlace = Get-ProofPlace $baseById[$id].Proof
      $nowPlace = Get-ProofPlace $now.Proof
      if ($null -ne $wasPlace -and $now.Status -in @($device, $untested) -and $null -eq $nowPlace -and -not (Test-NewNote $now.Note $was 'downgraded')) {
        $errors.Add("${id}: cited a proof at base, now none; keep it, or write a new `"downgraded: <reason>`" in its status note")
      }
      if ($null -ne $wasPlace -and $null -ne $nowPlace -and $nowPlace -gt $wasPlace -and -not (Test-NewNote $now.Note $was 'downgraded')) {
        $errors.Add("${id}: proved by $($proofPlaces[$wasPlace]) at base, now only on $(if ($nowPlace -eq 1) { 'an emulator' } else { 'a phone' }); keep that proof, or write a new `"downgraded: <reason>`" in its status note")
      }
    }
    if ($was.StartsWith($verified) -or $was.StartsWith($defect)) {
      if (-not $now) {
        $errors.Add("${id}: covered at base, removed from the catalogue (or no longer a valid row)")
      } elseif ($now.Status -eq $pending -and -not (Test-NewNote $now.Note $was 'reclassified')) {
        $errors.Add("${id}: covered at base, now $pending; leaving the count needs a new `"reclassified: <reason>`" in its status note")
      } elseif (($now.Status -notin @($verified, $defect, $pending)) -and -not (Test-NewNote $now.Note $was 'downgraded')) {
        $errors.Add("${id}: covered at base, now $($now.Status) without a proof; write a new `"downgraded: <reason>`" in its status note (this row's reason at base does not count)")
      }
    } elseif ($baseById[$id].Risk -eq 'H' -and $was.StartsWith($untested)) {
      if (-not $now) {
        $errors.Add("${id}: High-risk untested at base, removed from the catalogue")
      } elseif (($now.Risk -ne 'H' -or $now.Status -in @($device, $pending)) -and -not (Test-NewNote $now.Note $was 'reclassified')) {
        $errors.Add("${id}: High-risk untested at base, now $($now.Risk) $($now.Status) without a proof; write a new `"reclassified: <reason>`" in its status note")
      }
    } elseif (-not $was.StartsWith($pending)) {
      if (-not $now) {
        $errors.Add("${id}: counted in the coverage at base, removed from the catalogue (or no longer a valid row); mark it $pending with a new `"reclassified: <reason>`" instead")
      } elseif ($now.Status -eq $pending -and -not (Test-NewNote $now.Note $was 'reclassified')) {
        $errors.Add("${id}: counted in the coverage at base, now $pending; write a new `"reclassified: <reason>`" in its status note")
      }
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
