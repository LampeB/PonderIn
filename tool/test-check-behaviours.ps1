# Self-test of tool/check-behaviours.ps1: each case below is a way to cheat
# the behaviour gate that a review found. The gate must refuse every one of
# them and accept the honest rows. Fixtures are written to a temporary folder.

$ErrorActionPreference = 'Stop'
$realGate = Join-Path $PSScriptRoot 'check-behaviours.ps1'
$root = Join-Path ([System.IO.Path]::GetTempPath()) "behaviour-gate-$PID"
New-Item -ItemType Directory -Force -Path (Join-Path $root 'unit'), (Join-Path $root 'flows'), (Join-Path $root 'helpers') | Out-Null

# A copy of the gate whose list of features below the target is the given one
# (number -> floor), so the fixtures do not depend on the real catalogue's list.
function New-Gate([string]$path, [hashtable]$below, [int]$ceiling = -1) {
  $entries = @($below.GetEnumerator() | ForEach-Object { "  '$($_.Key)' = $($_.Value) # fixture" })
  $script = (Get-Content -Raw -Encoding utf8 $realGate) -replace '(?ms)^\$BelowTarget = @\{.*?^\}', (@('$BelowTarget = @{') + $entries + '}' -join "`n")
  if ($ceiling -ge 0) { $script = $script -replace '\[int\]\$MaxHighUntested = \d+', "[int]`$MaxHighUntested = $ceiling" }
  if ($script -notmatch "(?m)^\`$BelowTarget = @\{") { throw "the gate copy lost its `$BelowTarget list" }
  $script | Set-Content -Encoding utf8 $path
  return $path
}
$gate = New-Gate (Join-Path $root 'gate.ps1') @{}

@'
void main() {
  /* test('title inside a block comment', () {}); */
  test('an honest proof title', () {}); // test('title in a trailing comment', () {});
  test('a directly skipped test title', () {}, skip: true);
  group('a skipped group title here', () {
    test('first child of the skipped group', () {});
    test('last child of the skipped group', () {});
  }, skip: 'flaky');
  test('a torn-off body test title', _body);
  final fake = "test('title inside a plain string', (";
  for (final home in [true, false]) {
    testWidgets('${home ? 'Home' : 'Path'} keeps working without lists', (t) async {}, skip: false);
  }
  testWidgets('a title that is split '
      'across two lines', (tester) async {});
}
'@ | Set-Content -Encoding utf8 (Join-Path $root 'unit/probe_test.dart')
"@Skip('broken')`nlibrary;`nvoid main() { test('a test in a skipped library', () {}); }" |
  Set-Content -Encoding utf8 (Join-Path $root 'unit/library_skip_test.dart')
"@TestOn('browser')`nlibrary;`nvoid main() { test('a test limited to the browser', () {}); }" |
  Set-Content -Encoding utf8 (Join-Path $root 'unit/platform_only_test.dart')

"void main() { testWidgets('a flow that goes through the screens', (t) async {}); }" |
  Set-Content -Encoding utf8 (Join-Path $root 'flows/probe_flow_test.dart')
"void main() { test('a helper outside the pyramid', () {}); }" |
  Set-Content -Encoding utf8 (Join-Path $root 'helpers/probe_test.dart')
New-Item -ItemType Directory -Force -Path (Join-Path $root 'widget'), (Join-Path $root 'integration'), (Join-Path $root 'seed'), (Join-Path $root 'golden') | Out-Null
"void main() { testWidgets('a widget that shows the result', (t) async {}); }" |
  Set-Content -Encoding utf8 (Join-Path $root 'widget/probe_widget_test.dart')
"void main() { test('a real query under the screen', () {}); }" |
  Set-Content -Encoding utf8 (Join-Path $root 'integration/probe_data_test.dart')
"void main() { test('a seed file that holds the rule', () {}); }" |
  Set-Content -Encoding utf8 (Join-Path $root 'seed/probe_seed_test.dart')
"void main() { testWidgets('a golden capture of the screen', (t) async {}); }" |
  Set-Content -Encoding utf8 (Join-Path $root 'golden/probe_golden_test.dart')
"void main() { test('a test at the root of the test folder', () {}); }" |
  Set-Content -Encoding utf8 (Join-Path $root 'root_probe_test.dart')

# The emulator tests (patrol_test/), next to the fixtures' test/ folder as in
# the repository, and a homonym under test/ that must not be read instead.
$patrolRoot = "$root-patrol"
New-Item -ItemType Directory -Force -Path (Join-Path $patrolRoot 'offline'), (Join-Path $patrolRoot 'helpers'), (Join-Path $root 'patrol_test') | Out-Null
"void main() { patrolTest('a journey of the homonym', (`$) async {}); test('a host test of the homonym', () {}); }" |
  Set-Content -Encoding utf8 (Join-Path $root 'patrol_test/probe_test.dart')
@'
void main() {
  patrolTest('a journey on the emulator', ($) async {});
  isolatedPatrolTest(
    'a journey with its own account',
    scenarioId: 'x',
    ($) async {},
  );
  patrolTest('a skipped journey on the emulator', skip: true, ($) async {});
  // patrolTest('a journey in a comment', ($) async {});
  group('a group of journeys that are skipped', () {
    patrolTest('x', skip: true, ($) async {});
  });
  group('a skipped group of journeys', () {
    patrolTest('a journey of a skipped group', ($) async {});
  }, skip: 'flaky');
  testWidgets('a host test lost among the journeys', (t) async {});
}
'@ | Set-Content -Encoding utf8 (Join-Path $patrolRoot 'probe_test.dart')
"void main() { patrolTest('a journey in a subfolder', (`$) async {}); }" |
  Set-Content -Encoding utf8 (Join-Path $patrolRoot 'offline/probe_test.dart')
"void main() { patrolTest('a journey kept among the helpers', (`$) async {}); }" |
  Set-Content -Encoding utf8 (Join-Path $patrolRoot 'helpers/probe_test.dart')
"void main() { patrolTest('a journey outside its folder', (`$) async {}); test('a host test beside it', () {}); }" |
  Set-Content -Encoding utf8 (Join-Path $root 'unit/patrol_probe_test.dart')

# The phone acceptance sheet. $sha stands for the tested commit: without
# -BaseRef the gate checks its form only.
$sha = '0123456789abcdef0123456789abcdef01234567'
$tomorrow = [datetime]::UtcNow.AddDays(1).ToString('yyyy-MM-dd')
$later = [datetime]::UtcNow.AddDays(3).ToString('yyyy-MM-dd')
$action = 'Say the right answer aloud → it is recognised'
$sheetHeader = "# Sheet`n`n| ID | Action and expected result | Result | Date | Device | Commit |`n|---|---|---|---|---|---|"
$sheetRows = @(
  "| D-01 | $action | OK | 2026-12-20 | Galaxy S22, Android 15 | $sha |",
  "| D-02 | $action | to do | | | |",
  "| D-03 | $action | KO | 2026-12-20 | Galaxy S22, Android 15 | $sha |",
  "| D-04 | $action | OK | | Galaxy S22, Android 15 | $sha |",
  "| D-05 | $action | OK | 20/12/2026 | Galaxy S22, Android 15 | $sha |",
  "| D-06 | $action | OK | 2026-02-30 | Galaxy S22, Android 15 | $sha |",
  "| D-07 | $action | OK | $later | Galaxy S22, Android 15 | $sha |",
  "| D-08 | $action | OK | 2026-12-20 | - | $sha |",
  "| D-09 | $action | OK | 2026-12-20 | Galaxy S22, Android 15 | |",
  "| D-10 | $action | OK | 2026-12-20 | Galaxy S22, Android 15 | 0123456 |",
  "| D-11 | $action | OK | $tomorrow | Galaxy S22, Android 15 | $sha |",
  "| D-12 | $action | OK | 2026-12-20 | &nbsp; | $sha |",
  "| D-13 | $action | OK | 2026-12-20 | Galaxy S22, Android 15 | $($sha.ToUpperInvariant()) |",
  "| D-14 | $action | OK | 2026-12-20 | Galaxy S22 | $sha |",
  "| D-15 | $action | OK | 2026-12-20 | Android 15 | $sha |",
  "| D-16 | $action | OK | 2026-12-20 | -, Android 15 | $sha |",
  "| HF-25 | $action | OK | 2026-12-20 | Galaxy S22, Android 15 | $sha |",
  "| TYPE-12 | $action | OK | 2026-12-20 | Galaxy S22, Android 15, Gboard Korean keyboard | $sha |"
)
$sheet = Join-Path $root 'v1-acceptance.md'
# The rows of a sheet whose behaviour is in the catalogue of the case: any other row is refused.
function Select-SheetRows([string[]]$from, [string[]]$rows) {
  $ids = @($rows | ForEach-Object { if ($_ -match '^\|\s*([A-Z]+-\d+)\s*\|') { $Matches[1] } })
  return @($from | Where-Object { ($_ -split '\|')[1].Trim() -in $ids })
}

$verified = [char]::ConvertFromUtf32(0x2705)
$defect = [char]::ConvertFromUtf32(0x1F41E)
$untested = [char]::ConvertFromUtf32(0x274C)
$device = [char]::ConvertFromUtf32(0x1F4F5)
$partial = [char]::ConvertFromUtf32(0x1F7E1)
$pending = [char]::ConvertFromUtf32(0x23F3)
$header = "| ID | B | R | S | P |`n|---|---|---|---|---|"

function Invoke-Gate([string[]]$rows, [string]$withGate = $gate, [string]$withSheet = $sheet) {
  $catalogue = Join-Path $root 'catalogue.md'
  (@($header) + $rows) -join "`n" | Set-Content -Encoding utf8 $catalogue
  if ($withSheet -eq $sheet) { @($sheetHeader) + (Select-SheetRows $sheetRows $rows) | Set-Content -Encoding utf8 $sheet }
  $output = & pwsh -NoProfile -File $withGate -Catalogue $catalogue -TestRoot $root -PatrolRoot $patrolRoot -AcceptanceSheet $withSheet -MaxHighUntested 1 2>&1 | Out-String
  return @{ Passed = $LASTEXITCODE -eq 0; Output = $output }
}

$accepted = @(
  "| A-01 | x | M | $verified | ``unit/probe#an honest proof title`` |",
  "| A-02 | x | M | $verified | ``unit/probe#keeps working without lists`` |",
  "| A-03 | x | M | $verified | ``unit/probe#a title that is split across two lines`` |",
  "| A-04 | x | M | $verified | ``unit/probe#a torn-off body test title`` |",
  "| A-05 | x | H | $untested | |"
)
# Honest proofs on several pyramid levels: the one above the lowest says what it adds, or that it redoes the same check.
$acceptedLevels = @(
  "| A-06 | x | M | $verified | ``unit/probe#an honest proof title``<br>``flows/probe_flow#a flow that goes through`` (revalidation: the real screens) |",
  "| A-07 | x | M | $verified | ``flows/probe_flow#a flow that goes through`` |",
  "| A-08 | x | M | $verified | ``flows/probe_flow#a flow that goes through`` (revalidation:$([char]0x00A0)the real screens), ``unit/probe#an honest proof title`` |",
  "| A-09 | x | M | $verified | ``root_probe#a test at the root of the test folder``<br>``flows/probe_flow#a flow that goes through`` (revalidation: the real screens) |",
  "| A-10 | x | M | $verified | ``unit/probe#an honest proof title``<br>``flows/probe_flow#a flow that goes through`` (part: the screen shows it) |",
  "| A-12 | x | M | $verified | ``widget/probe_widget#a widget that shows the result``<br>``integration/probe_data#a real query under the screen`` (part: the real query) |",
  "| A-13 | x | M | $verified | ``golden/probe_golden#a golden capture of the screen`` (revalidation: the capture)<br>``seed/probe_seed#a seed file that holds the rule`` |",
  "| A-11 | x | M | $verified | ``unit/probe#an honest proof title``, ``flows/probe_flow#a flow that goes through`` (part:$([char]0x00A0)the screen) |"
)
# Proofs made on a device: a test on the emulator, or a row of the acceptance sheet.
$onSheet = 'docs/tests/v1-acceptance'
$acceptedDevice = @(
  "| E-01 | x | M | $verified | ``patrol_test/probe#a journey on the emulator`` |",
  "| E-02 | x | M | $verified | ``patrol_test/probe#a journey with its own account`` |",
  "| E-03 | x | M | $verified | ``patrol_test/offline/probe#a journey in a subfolder`` |",
  "| E-04 | x | M | $verified | ``flows/probe_flow#a flow that goes through``<br>``patrol_test/probe#a journey on the emulator`` (part: the real system) |",
  "| E-05 | x | M | $verified | ``patrol_test/probe#a journey on the emulator``<br>``golden/probe_golden#a golden capture of the screen`` (revalidation: the capture) |",
  "| D-01 | x | M | $verified | ``$onSheet#D-01`` |",
  "| TYPE-12 | x | M | $verified | ``$onSheet#TYPE-12`` |",
  "| D-11 | x | M | $partial (missing: the headset) | ``patrol_test/probe#a journey on the emulator``<br>``$onSheet#D-11`` (part: a real phone) |"
)
$refused = [ordered]@{
  'block comment' = "| R-01 | x | M | $verified | ``unit/probe#title inside a block comment`` |"
  'trailing comment' = "| R-02 | x | M | $verified | ``unit/probe#title in a trailing comment`` |"
  'skipped test' = "| R-03 | x | M | $verified | ``unit/probe#a directly skipped test`` |"
  'skipped group title' = "| R-04 | x | M | $verified | ``unit/probe#a skipped group title`` |"
  'child of a skipped group' = "| R-05 | x | M | $verified | ``unit/probe#first child of the skipped`` |"
  'library @Skip' = "| R-06 | x | M | $verified | ``unit/library_skip#a test in a skipped library`` |"
  'string, not a call' = "| R-07 | x | M | $verified | ``unit/probe#title inside a plain string`` |"
  'code after a torn-off title' = "| R-08 | x | M | $verified | ``unit/probe#test title', _body`` |"
  'short fragment' = "| R-09 | x | M | $verified | ``unit/probe#honest`` |"
  'verified without proof' = "| R-10 | x | M | $verified | |"
  'untested with proof' = "| R-11 | x | M | $untested | ``unit/probe#an honest proof title`` |"
  'device without note' = "| R-12 | x | M | $device | |"
  'partial without note' = "| R-13 | x | M | $partial | ``unit/probe#an honest proof title`` |"
  'indented row' = "  | R-14 | x | H | $untested | |"
  'quoted row' = "> | R-15 | x | H | $untested | |"
  'row without leading bar' = "R-16 | x | H | $untested | |"
  'bad ID' = "| R17 | x | H | $untested | |"
  'ceiling exceeded' = "| R-18 | x | H | $untested | |"
  'library @TestOn' = "| R-19 | x | M | $verified | ``unit/platform_only#a test limited to the browser`` |"
  'parent folder in path' = "| R-20 | x | M | $verified | ``unit/../unit/probe#an honest proof title`` |"
  'backslash in path' = "| R-21 | x | M | $verified | ``unit\probe#an honest proof title`` |"
  'higher proof without a note' = "| R-22 | x | M | $verified | ``unit/probe#an honest proof title``<br>``flows/probe_flow#a flow that goes through`` |"
  'higher proof first, comma separated' = "| R-23 | x | M | $verified | ``flows/probe_flow#a flow that goes through``, ``unit/probe#an honest proof title`` |"
  'revalidation note without a reason' = "| R-24 | x | M | $verified | ``unit/probe#an honest proof title`` (revalidation:) |"
  'revalidation on the lowest level' = "| R-25 | x | M | $verified | ``unit/probe#an honest proof title``<br>``unit/probe#keeps working without lists`` (revalidation: x) |"
  'only revalidations' = "| R-26 | x | M | $verified | ``flows/probe_flow#a flow that goes through`` (revalidation: y) |"
  'note on the next proof only' = "| R-27 | x | M | $verified | ``flows/probe_flow#a flow that goes through``<br>``unit/probe#an honest proof title`` (revalidation: z) |"
  'part note without a reason' = "| R-29 | x | M | $verified | ``unit/probe#an honest proof title`` (part:) |"
  'part on the lowest level' = "| R-30 | x | M | $verified | ``unit/probe#an honest proof title``<br>``unit/probe#keeps working without lists`` (part: x) |"
  'capitalised note' = "| R-31 | x | M | $verified | ``unit/probe#an honest proof title`` (Revalidation: x) |"
  'orphan note under the lowest proof' = "| R-34 | x | M | $verified | ``unit/probe#an honest proof title``<br>(revalidation: x) |"
  'data proof above a widget' = "| R-35 | x | M | $verified | ``widget/probe_widget#a widget that shows the result``<br>``integration/probe_data#a real query under the screen`` |"
  'orphan note after a comma' = "| R-36 | x | M | $verified | ``unit/probe#an honest proof title``, (revalidation: x) |"
  'orphan note identical to an attached one' = "| R-37 | x | M | $verified | ``flows/probe_flow#a flow that goes through`` (revalidation: r)<br>``unit/probe#an honest proof title``<br>(revalidation: r) |"
  'parenthesis inside a reason' = "| R-38 | x | M | $verified | ``unit/probe#an honest proof title``<br>``flows/probe_flow#a flow that goes through`` (part: the rule (V1-09) applied) |"
  'note before the first proof' = "| R-39 | x | M | $verified | (revalidation: x) ``unit/probe#an honest proof title`` |"
  'separator inside a reason' = "| R-40 | x | M | $verified | ``unit/probe#an honest proof title``<br>``flows/probe_flow#a flow that goes through`` (part: x <br> y) |"
  'misspelt note on the lowest proof' = "| R-41 | x | M | $verified | ``unit/probe#an honest proof title`` (partt: typo) |"
  'plural note' = "| R-33 | x | M | $verified | ``unit/probe#an honest proof title`` (revalidations: x) |"
  'note after the separator' = "| R-32 | x | M | $verified | ``unit/probe#an honest proof title``<br>``flows/probe_flow#a flow that goes through``<br>(revalidation: x) |"
  'reason made of a space entity' = "| R-42 | x | M | $verified | ``unit/probe#an honest proof title``<br>``flows/probe_flow#a flow that goes through`` (part: &nbsp;) |"
  'reason made of spaces and entities' = "| R-43 | x | M | $verified | ``unit/probe#an honest proof title``<br>``flows/probe_flow#a flow that goes through`` (revalidation: &#160; &NBSP;) |"
  'reason made of a numeric space entity' = "| R-45 | x | M | $verified | ``unit/probe#an honest proof title``<br>``flows/probe_flow#a flow that goes through`` (part: &#8194;&#8203;) |"
  'reason made of punctuation' = "| R-46 | x | M | $verified | ``unit/probe#an honest proof title``<br>``flows/probe_flow#a flow that goes through`` (part: - …) |"
  'reason made of a zero-width space' = "| R-47 | x | M | $verified | ``unit/probe#an honest proof title``<br>``flows/probe_flow#a flow that goes through`` (part: $([char]0x200B)) |"
  'reason made of named space entities' = "| R-48 | x | M | $verified | ``unit/probe#an honest proof title``<br>``flows/probe_flow#a flow that goes through`` (part: &Tab;&NewLine;&NonBreakingSpace;&#x200B;) |"
  'reason made of a Hangul filler' = "| R-49 | x | M | $verified | ``unit/probe#an honest proof title``<br>``flows/probe_flow#a flow that goes through`` (part: $([char]0x3164)$([char]0x115F)) |"
  'upper-case separator inside a reason' = "| R-44 | x | M | $verified | ``unit/probe#an honest proof title``<br>``flows/probe_flow#a flow that goes through`` (part: x <BR> y) |"
  'folder outside the pyramid' = "| R-28 | x | M | $verified | ``helpers/probe#a helper outside the pyramid`` |"
  'skipped emulator test' = "| R-60 | x | M | $verified | ``patrol_test/probe#a skipped journey on the emulator`` |"
  'group of emulator tests' = "| R-71 | x | M | $verified | ``patrol_test/probe#a group of journeys that are skipped`` |"
  'emulator test of a skipped group' = "| R-72 | x | M | $verified | ``patrol_test/probe#a journey of a skipped group`` |"
  'emulator test in a comment' = "| R-61 | x | M | $verified | ``patrol_test/probe#a journey in a comment`` |"
  'host test under patrol_test' = "| R-62 | x | M | $verified | ``patrol_test/probe#a host test lost among`` |"
  'emulator test among the helpers' = "| R-63 | x | M | $verified | ``patrol_test/helpers/probe#a journey kept among the helpers`` |"
  'emulator test under test' = "| R-64 | x | M | $verified | ``unit/patrol_probe#a journey outside its folder`` |"
  'missing emulator test file' = "| R-65 | x | M | $verified | ``patrol_test/absent#a journey on the emulator`` |"
  'emulator test above a host test without a note' = "| R-66 | x | M | $verified | ``flows/probe_flow#a flow that goes through``<br>``patrol_test/probe#a journey on the emulator`` |"
  'acceptance above the emulator without a note' = "| D-01 | x | M | $verified | ``patrol_test/probe#a journey on the emulator``<br>``$onSheet#D-01`` |"
  'acceptance row to do' = "| D-02 | x | M | $verified | ``$onSheet#D-02`` |"
  'acceptance row KO' = "| D-03 | x | M | $verified | ``$onSheet#D-03`` |"
  'acceptance without a date' = "| D-04 | x | M | $verified | ``$onSheet#D-04`` |"
  'acceptance date in another form' = "| D-05 | x | M | $verified | ``$onSheet#D-05`` |"
  'acceptance date that does not exist' = "| D-06 | x | M | $verified | ``$onSheet#D-06`` |"
  'acceptance date in the future' = "| D-07 | x | M | $verified | ``$onSheet#D-07`` |"
  'acceptance without a device' = "| D-08 | x | M | $verified | ``$onSheet#D-08`` |"
  'acceptance without a commit' = "| D-09 | x | M | $verified | ``$onSheet#D-09`` |"
  'acceptance with a short commit' = "| D-10 | x | M | $verified | ``$onSheet#D-10`` |"
  'emulator test of a homonym under test' = "| R-70 | x | M | $verified | ``patrol_test/probe#a journey of the homonym`` |"
  'acceptance above golden without a note' = "| D-01 | x | M | $verified | ``golden/probe_golden#a golden capture of the screen``<br>``$onSheet#D-01`` |"
  'acceptance with a device made of an entity' = "| D-12 | x | M | $verified | ``$onSheet#D-12`` |"
  'acceptance without the Android version' = "| D-14 | x | M | $verified | ``$onSheet#D-14`` |"
  'acceptance without the phone' = "| D-15 | x | M | $verified | ``$onSheet#D-15`` |"
  'acceptance with a dash for the phone' = "| D-16 | x | M | $verified | ``$onSheet#D-16`` |"
  'headset acceptance without the headset' = "| HF-25 | x | M | $verified | ``$onSheet#HF-25`` |"
  'acceptance with an upper-case commit' = "| D-13 | x | M | $verified | ``$onSheet#D-13`` |"
  'acceptance row of another behaviour' = "| R-67 | x | M | $verified | ``$onSheet#D-01`` |"
  'acceptance row absent from the sheet' = "| R-68 | x | M | $verified | ``$onSheet#R-68`` |"
  'known defect proved by an acceptance' = "| D-01 | x | M | $defect (ticket V1-99) | ``$onSheet#D-01`` |"
  'another document as a proof' = "| R-69 | x | M | $verified | ``docs/tests/behaviours#an honest proof title`` |"
  # The French words of before 12 December are refused in the catalogue being checked.
  'French part note' = "| R-50 | x | M | $verified | ``unit/probe#an honest proof title``<br>``flows/probe_flow#a flow that goes through`` (partie : the screen) |"
  'French revalidation spacing' = "| R-53 | x | M | $verified | ``unit/probe#an honest proof title``<br>``flows/probe_flow#a flow that goes through`` (revalidation : the real screens) |"
  'French risk letter E' = "| R-51 | x | E | $untested | |"
  'French risk letter F' = "| R-52 | x | F | $untested | |"
}
# The rule each level case must trip, so a case cannot pass on another refusal.
$expectedMessage = @{
  'higher proof without a note' = 'sits above the behaviour''s lowest level'
  'higher proof first, comma separated' = 'sits above the behaviour''s lowest level'
  'revalidation note without a reason' = 'malformed note'
  'revalidation on the lowest level' = 'carries a note at or below the lowest proof'
  'only revalidations' = 'every proof carries a note'
  'note on the next proof only' = 'carries a note at or below the lowest proof'
  'part note without a reason' = 'malformed note'
  'part on the lowest level' = 'carries a note at or below the lowest proof'
  'capitalised note' = 'malformed note'
  'note after the separator' = 'sits above the behaviour''s lowest level'
  'plural note' = 'malformed note'
  'misspelt note on the lowest proof' = 'malformed note'
  'note before the first proof' = 'a note does not follow its proof'
  'separator inside a reason' = 'malformed note'
  'data proof above a widget' = 'sits above the behaviour''s lowest level'
  'orphan note after a comma' = 'a note does not follow its proof'
  'orphan note identical to an attached one' = 'a note does not follow its proof'
  'parenthesis inside a reason' = 'malformed note'
  'orphan note under the lowest proof' = 'a note does not follow its proof'
  'reason made of a space entity' = 'malformed note'
  'reason made of spaces and entities' = 'malformed note'
  'upper-case separator inside a reason' = 'malformed note'
  'reason made of a Hangul filler' = 'malformed note'
  'reason made of named space entities' = 'malformed note'
  'reason made of a numeric space entity' = 'malformed note'
  'reason made of punctuation' = 'malformed note'
  'reason made of a zero-width space' = 'malformed note'
  'folder outside the pyramid' = 'no pyramid level for the folder'
  'skipped emulator test' = 'is in no patrolTest'
  'group of emulator tests' = 'is in no patrolTest'
  'emulator test of a skipped group' = 'is in no patrolTest'
  'emulator test in a comment' = 'is in no patrolTest'
  'host test under patrol_test' = 'is in no patrolTest'
  'emulator test among the helpers' = 'a helper is no proof'
  'emulator test under test' = 'is in no test, testWidgets or group title'
  'missing emulator test file' = 'test file not found'
  'emulator test above a host test without a note' = 'sits above the behaviour''s lowest level'
  'acceptance above the emulator without a note' = 'sits above the behaviour''s lowest level'
  'acceptance row to do' = "its result is 'to do', not OK"
  'acceptance row KO' = "its result is 'KO', not OK"
  'acceptance without a date' = "date '' is not"
  'acceptance date in another form' = "date '20/12/2026' is not"
  'acceptance date that does not exist' = "date '2026-02-30' is not"
  'acceptance date in the future' = "date '$later' is not"
  'acceptance without a device' = 'is not a phone and its Android version'
  'acceptance without the Android version' = 'is not a phone and its Android version'
  'acceptance without the phone' = 'is not a phone and its Android version'
  'acceptance with a dash for the phone' = 'is not a phone and its Android version'
  'headset acceptance without the headset' = 'names no headset or car'
  'acceptance without a commit' = "commit '' is not a full commit id"
  'acceptance with a short commit' = "commit '0123456' is not a full commit id"
  'emulator test of a homonym under test' = 'is in no patrolTest'
  'acceptance above golden without a note' = 'sits above the behaviour''s lowest level'
  'acceptance with a device made of an entity' = 'is not a phone and its Android version'
  'acceptance with an upper-case commit' = 'is not a full commit id'
  'acceptance row of another behaviour' = 'must cite its own row'
  'acceptance row absent from the sheet' = 'no row R-68'
  'known defect proved by an acceptance' = 'cannot record a known defect'
  'another document as a proof' = 'no pyramid level for the folder'
  'French part note' = 'malformed note'
  'French revalidation spacing' = 'malformed note'
  'French risk letter E' = 'unknown risk'
  'French risk letter F' = 'unknown risk'
}

$failures = @()
foreach ($key in $expectedMessage.Keys) {
  if (-not $refused.Contains($key)) { $failures += "expected message for an unknown case: $key" }
}
$result = Invoke-Gate ($accepted + $acceptedLevels + $acceptedDevice)
if (-not $result.Passed) { $failures += "honest rows were refused:`n$($result.Output)" }
foreach ($case in $refused.GetEnumerator()) {
  $result = Invoke-Gate ($accepted + $case.Value)
  if ($result.Passed) { $failures += "accepted: $($case.Key)" }
  elseif ($expectedMessage.ContainsKey($case.Key) -and
    -not $result.Output.Contains($expectedMessage[$case.Key])) {
    $failures += "refused for another reason: $($case.Key)`n$($result.Output)"
  }
}

# A sheet that is missing or ambiguous proves nothing.
$sheetCases = @(
  @{ Name = 'missing sheet'; Rows = $null; Expect = 'acceptance sheet not found' },
  @{ Name = 'two rows for one behaviour'; Rows = @($sheetRows[0], $sheetRows[0]); Expect = 'two rows for D-01' },
  @{ Name = 'a row with a missing cell'; Rows = @("| D-01 | $action | OK | 2026-12-20 | $sha |"); Expect = 'expected 6 cells' },
  @{ Name = 'an unknown result'; Rows = @($sheetRows[0], "| D-02 | $action | almost | | | |"); Expect = "unknown result 'almost'" },
  @{ Name = 'a row without an expected result'; Rows = @($sheetRows[0].Replace($action, '')); Expect = 'action → expected result' },
  @{ Name = 'a placeholder for the action'; Rows = @($sheetRows[0].Replace($action, 'x')); Expect = 'action → expected result' },
  @{ Name = 'an action without its result'; Rows = @($sheetRows[0].Replace($action, 'Say the right answer aloud')); Expect = 'action → expected result' },
  @{ Name = 'a placeholder on each side'; Rows = @($sheetRows[0].Replace($action, 'test → works')); Expect = 'action → expected result' },
  @{ Name = 'three parts'; Rows = @($sheetRows[0].Replace($action, "$action → the session goes on")); Expect = 'action → expected result' },
  @{ Name = 'punctuation on each side'; Rows = @($sheetRows[0].Replace($action, '-------------- → ..............')); Expect = 'action → expected result' },
  @{ Name = 'a result in lower case'; Rows = @($sheetRows[0].Replace('| OK |', '| ok |')); Expect = "unknown result 'ok'" },
  @{ Name = 'a row that is no behaviour'; Rows = @($sheetRows[0], "| Locales | $action | to do | | | |"); Expect = "'Locales' is not a behaviour ID" },
  @{ Name = 'a newer result under an unknown ID'; Rows = @($sheetRows[0], "| D-99 | $action | KO | | | |"); Expect = 'D-99: no such behaviour' },
  @{ Name = 'a row inside a comment'; Rows = @('<!--', $sheetRows[0], '-->'); Expect = 'no comment nor code block' },
  @{ Name = 'a row inside a code block'; Rows = @('```', $sheetRows[0], '```'); Expect = 'no comment nor code block' },
  @{ Name = 'a row inside a code block with tildes'; Rows = @('~~~', $sheetRows[0], '~~~'); Expect = 'no comment nor code block' },
  @{ Name = 'a newer indented row'; Rows = @($sheetRows[0], "    | D-01 | $action | KO | | | |"); Expect = 'must start with |' },
  @{ Name = 'a newer quoted row'; Rows = @($sheetRows[0], "> | D-01 | $action | KO | | | |"); Expect = 'must start with |' },
  @{ Name = 'a newer row without the leading bar'; Rows = @($sheetRows[0], "D-01 | $action | KO | | | |"); Expect = 'must start with |' }
)
# The accessory of the behaviours that need one, as the last part of the device cell.
$accessoryCases = @(
  @{ Id = 'TYPE-12'; With = ''; Expect = 'names no keyboard' },
  @{ Id = 'TYPE-12'; With = 'Sony headset'; Expect = 'names no keyboard' },
  @{ Id = 'HF-25'; With = 'Gboard Korean keyboard'; Expect = 'names no headset or car' },
  @{ Id = 'HF-25'; With = 'Cardo'; Expect = 'names no headset or car' },
  @{ Id = 'HF-25'; With = 'Sony WH-1000XM5 headset' },
  @{ Id = 'HF-25'; With = 'Renault Clio car' }
)
foreach ($case in $accessoryCases) {
  $caseSheet = Join-Path $root 'accessory-sheet.md'
  @($sheetHeader, "| $($case.Id) | $action | OK | 2026-12-20 | Galaxy S22, Android 15, $($case.With) | $sha |") | Set-Content -Encoding utf8 $caseSheet
  $result = Invoke-Gate ($accepted + "| $($case.Id) | x | M | $verified | ``$onSheet#$($case.Id)`` |") $gate $caseSheet
  if ($result.Passed -eq [bool]$case.Expect -or ($case.Expect -and -not $result.Output.Contains($case.Expect))) {
    $failures += "accessory '$($case.With)' of $($case.Id): expected $(if ($case.Expect) { "'$($case.Expect)'" } else { 'pass' })`n$($result.Output)"
  }
}
foreach ($case in $sheetCases) {
  $caseSheet = Join-Path $root 'case-sheet.md'
  Remove-Item -Force -ErrorAction SilentlyContinue $caseSheet
  if ($case.Rows) { @($sheetHeader) + $case.Rows | Set-Content -Encoding utf8 $caseSheet }
  $result = Invoke-Gate ($accepted + "| D-01 | x | M | $verified | ``$onSheet#D-01`` |") $gate $caseSheet
  if ($result.Passed) { $failures += "acceptance sheet, $($case.Name): accepted" }
  elseif (-not $result.Output.Contains($case.Expect)) {
    $failures += "acceptance sheet, $($case.Name): refused for another reason than '$($case.Expect)'`n$($result.Output)"
  }
}

# Coverage by feature: rows under a `## n. Title` heading belong to feature n.
# Feature 1 meets the 90 % target (9 of 10, the not-yet-delivered row left
# out); feature 2 is at 2 of 3 (66.7 %).
$proof = "``unit/probe#an honest proof title``"
$featureRows = @('## 1. Alpha') +
  @(1..9 | ForEach-Object { "| F-0$_ | x | M | $verified | $proof |" }) +
  "| F-10 | x | M | $untested | |" +
  "| F-11 | x | M | $pending (V2) | |" +
  '## 2. Beta' +
  "| G-01 | x | M | $verified | $proof |" +
  "| G-02 | x | M | $defect (ticket V1-99) | $proof |" +
  "| G-03 | x | M | $untested | |"
$featureCases = @(
  @{ Name = 'feature below the target, not listed'; Below = @{}; Pass = $false; Expect = 'feature 2 \(Beta\): 2 / 3 = 66.6 %, below the 90 % target' },
  @{ Name = 'listed feature above its floor'; Below = @{ '2' = 60 }; Pass = $true },
  @{ Name = 'listed feature below its floor'; Below = @{ '2' = 70 }; Pass = $false; Expect = 'feature 2 \(Beta\): 66.6 % fell below its floor of 70 %' },
  @{ Name = 'listed feature that reaches the target'; Below = @{ '1' = 80; '2' = 60 }; Pass = $false; Expect = 'feature 1 \(Alpha\): 90 % reaches the 90 % target' },
  @{ Name = 'listed feature without a section'; Below = @{ '2' = 60; '7' = 10 }; Pass = $false; Expect = 'feature 7: listed in \$BelowTarget but no such section' },
  @{ Name = 'listed feature that counts nothing'; Below = @{ '2' = 60; '3' = 10 }; Extra = @('## 3. Gamma', "| H-01 | x | M | $pending (V2) | |"); Pass = $false; Expect = 'feature 3: listed in \$BelowTarget but counts no behaviour' },
  @{ Name = 'row under an unnumbered section'; Below = @{ '2' = 60 }; Extra = @('## Gamma', "| H-02 | x | M | $untested | |"); Pass = $false; Expect = 'H-02: row outside a numbered feature section' },
  @{ Name = 'two sections for one feature'; Below = @{ '2' = 60 }; Extra = @('## 2. Beta again', "| H-03 | x | M | $verified | $proof |"); Pass = $false; Expect = 'feature 2 has two sections' }
)
foreach ($case in $featureCases) {
  $caseGate = New-Gate (Join-Path $root 'feature-gate.ps1') $case.Below
  $result = Invoke-Gate ($accepted + $featureRows + @($case.Extra | Where-Object { $_ })) $caseGate
  if ($result.Passed -ne $case.Pass) {
    $failures += "feature target, $($case.Name): expected $(if ($case.Pass) { 'pass' } else { 'refusal' })`n$($result.Output)"
  }
  if ($case.Expect -and $result.Output -notmatch $case.Expect) {
    $failures += "feature target, $($case.Name): refused for another reason than '$($case.Expect)'`n$($result.Output)"
  }
}

# Comparison with the base commit (-BaseRef), in a throwaway git repository
# whose base holds the honest rows and a gate with a ceiling of 1.
$repo = Join-Path $root 'repo'
New-Item -ItemType Directory -Force -Path (Join-Path $repo 'tool'), (Join-Path $repo 'docs/tests') | Out-Null
New-Gate (Join-Path $repo 'tool/check-behaviours.ps1') @{ '2' = 50 } 1 | Out-Null
$repoCatalogue = Join-Path $repo 'docs/tests/behaviours.md'
(@($header) + $accepted) -join "`n" | Set-Content -Encoding utf8 $repoCatalogue
Push-Location $repo
try {
  git init -q 2>&1 | Out-Null
  git -c user.name=gate -c user.email=gate@example.invalid add -A 2>&1 | Out-Null
  $env:GIT_COMMITTER_DATE = '2026-12-19T12:00:00Z'
  git -c user.name=gate -c user.email=gate@example.invalid commit -q -m base 2>&1 | Out-Null
  $env:GIT_COMMITTER_DATE = $null
  # The tested commit must be in the history of the base: D-01 names the base
  # itself, D-02 a commit nobody has, D-03 one that no branch of the base holds.
  $baseCommit = git rev-parse HEAD
  $strayCommit = git -c user.name=gate -c user.email=gate@example.invalid commit-tree 'HEAD^{tree}' -p HEAD -m stray
  $baseSheet = Join-Path $root 'base-sheet.md'
  $baseSheetRows = @(
    "| D-01 | $action | OK | 2026-12-20 | Galaxy S22, Android 15 | $baseCommit |",
    "| D-02 | $action | OK | 2026-12-20 | Galaxy S22, Android 15 | $sha |",
    "| D-03 | $action | OK | 2026-12-20 | Galaxy S22, Android 15 | $strayCommit |",
    "| D-04 | $action | OK | 2026-12-17 | Galaxy S22, Android 15 | $baseCommit |",
    "| D-05 | $action | OK | 2026-12-18 | Galaxy S22, Android 15 | $baseCommit |")
  function Invoke-BaseGate([string[]]$rows, [int]$ceiling, [string]$baseRow, [bool]$latin1, [string]$withGate = $gate) {
    # A case with its own base row (it stands in for A-01) commits that base on
    # top, runs, then goes back to the honest base.
    $honestBase = git rev-parse HEAD
    if ($baseRow) {
      (@($header) + @($accepted[1..4]) + $baseRow) -join "`n" | Set-Content -Encoding utf8 $repoCatalogue
      git -c user.name=gate -c user.email=gate@example.invalid commit -q -am 'other base' 2>&1 | Out-Null
      if ($LASTEXITCODE -ne 0) { throw "could not commit the other base for this case" }
    }
    try {
      (@($header) + $rows) -join "`n" | Set-Content -Encoding utf8 $repoCatalogue
      @($sheetHeader) + (Select-SheetRows $baseSheetRows $rows) | Set-Content -Encoding utf8 $baseSheet
      $output = if ($latin1) {
        # A console that does not decode UTF-8 (Git Bash on Windows).
        & pwsh -NoProfile -Command "[Console]::OutputEncoding = [System.Text.Encoding]::Latin1; & '$withGate' -Catalogue '$repoCatalogue' -TestRoot '$root' -PatrolRoot '$patrolRoot' -AcceptanceSheet '$baseSheet' -MaxHighUntested $ceiling -BaseRef HEAD; exit `$LASTEXITCODE" 2>&1 | Out-String
      } else {
        & pwsh -NoProfile -File $withGate -Catalogue $repoCatalogue -TestRoot $root -PatrolRoot $patrolRoot -AcceptanceSheet $baseSheet -MaxHighUntested $ceiling -BaseRef HEAD 2>&1 | Out-String
      }
      return @{ Passed = $LASTEXITCODE -eq 0; Output = $output }
    } finally {
      if ($baseRow) { git reset -q --hard $honestBase 2>&1 | Out-Null }
    }
  }
  $honest = $accepted[0..3]
  $baseCases = @(
    @{ Name = 'unchanged rows'; Rows = $accepted; Ceiling = 1; Pass = $true },
    @{ Name = 'acceptance on a commit of the base'; Rows = $accepted + "| D-01 | x | M | $verified | ``$onSheet#D-01`` |"; Ceiling = 1; Pass = $true },
    @{ Name = 'acceptance older than its commit'; Expect = 'D-04: .* is before its commit'; Rows = $accepted + "| D-04 | x | M | $verified | ``$onSheet#D-04`` |"; Ceiling = 1; Pass = $false },
    @{ Name = 'acceptance the day before its commit in UTC'; Rows = $accepted + "| D-05 | x | M | $verified | ``$onSheet#D-05`` |"; Ceiling = 1; Pass = $true },
    # A device proof may complete a host proof, not take its place (nor the sheet an emulator test's).
    @{ Name = 'host proof replaced by the sheet'; Expect = 'D-01: proved by a test under test/ at base'; Base = "| D-01 | x | M | $verified | ``unit/probe#an honest proof title`` |"; Rows = @($accepted[1..4]) + "| D-01 | x | M | $verified | ``$onSheet#D-01`` |"; Ceiling = 1; Pass = $false },
    @{ Name = 'host proof replaced by an emulator test'; Expect = 'D-01: proved by a test under test/ at base'; Base = "| D-01 | x | M | $verified | ``unit/probe#an honest proof title`` |"; Rows = @($accepted[1..4]) + "| D-01 | x | M | $verified | ``patrol_test/probe#a journey on the emulator`` |"; Ceiling = 1; Pass = $false },
    @{ Name = 'emulator proof replaced by the sheet'; Expect = 'D-01: proved by an emulator test at base'; Base = "| D-01 | x | M | $verified | ``patrol_test/probe#a journey on the emulator`` |"; Rows = @($accepted[1..4]) + "| D-01 | x | M | $verified | ``$onSheet#D-01`` |"; Ceiling = 1; Pass = $false },
    @{ Name = 'host proof dropped for device only'; Expect = 'D-01: cited a proof at base, now none'; Base = "| D-01 | x | M | $partial (missing: a phone) | ``unit/probe#an honest proof title`` |"; Rows = @($accepted[1..4]) + "| D-01 | x | M | $device (V1-20) | |"; Ceiling = 1; Pass = $false },
    @{ Name = 'host proof dropped for untested'; Expect = 'D-01: cited a proof at base, now none'; Base = "| D-01 | x | M | $partial (missing: a phone) | ``unit/probe#an honest proof title`` |"; Rows = @($accepted[1..4]) + "| D-01 | x | M | $untested | |"; Ceiling = 1; Pass = $false },
    @{ Name = 'host proof replaced under a stale downgraded reason'; Expect = 'D-01: proved by a test under test/ at base'; Base = "| D-01 | x | M | $verified (downgraded: old, proved since) | ``unit/probe#an honest proof title`` |"; Rows = @($accepted[1..4]) + "| D-01 | x | M | $verified (downgraded: old, proved since) | ``$onSheet#D-01`` |"; Ceiling = 1; Pass = $false },
    @{ Name = 'host proof dropped under a stale downgraded reason'; Expect = 'D-01: cited a proof at base, now none'; Base = "| D-01 | x | M | $partial (downgraded: old) | ``unit/probe#an honest proof title`` |"; Rows = @($accepted[1..4]) + "| D-01 | x | M | $device (downgraded: old) | |"; Ceiling = 1; Pass = $false },
    @{ Name = 'host proof dropped with a new downgraded reason'; Base = "| D-01 | x | M | $partial (missing: a phone) | ``unit/probe#an honest proof title`` |"; Rows = @($accepted[1..4]) + "| D-01 | x | M | $device (downgraded: the host test proved nothing) | |"; Ceiling = 1; Pass = $true },
    @{ Name = 'host proof completed by the sheet'; Base = "| D-01 | x | M | $partial (missing: a phone) | ``unit/probe#an honest proof title`` |"; Rows = @($accepted[1..4]) + "| D-01 | x | M | $verified | ``unit/probe#an honest proof title``<br>``$onSheet#D-01`` (part: a real phone) |"; Ceiling = 1; Pass = $true },
    @{ Name = 'sheet proof replaced by an emulator test'; Base = "| D-01 | x | M | $verified | ``$onSheet#D-01`` |"; Rows = @($accepted[1..4]) + "| D-01 | x | M | $verified | ``patrol_test/probe#a journey on the emulator`` |"; Ceiling = 1; Pass = $true },
    @{ Name = 'host proof replaced with a new downgraded reason'; Base = "| D-01 | x | M | $verified | ``unit/probe#an honest proof title`` |"; Rows = @($accepted[1..4]) + "| D-01 | x | M | $verified (downgraded: the host test proved nothing) | ``$onSheet#D-01`` |"; Ceiling = 1; Pass = $true },
    @{ Name = 'device-only at base proved by the sheet'; Base = "| D-01 | x | M | $device (V1-20) | |"; Rows = @($accepted[1..4]) + "| D-01 | x | M | $verified | ``$onSheet#D-01`` |"; Ceiling = 1; Pass = $true },
    @{ Name = 'acceptance on an unknown commit'; Expect = 'D-02: .* is not in the history of the base'; Rows = $accepted + "| D-02 | x | M | $verified | ``$onSheet#D-02`` |"; Ceiling = 1; Pass = $false },
    @{ Name = 'acceptance on a commit outside the base'; Expect = 'D-03: .* is not in the history of the base'; Rows = $accepted + "| D-03 | x | M | $verified | ``$onSheet#D-03`` |"; Ceiling = 1; Pass = $false },
    @{ Name = 'base H untested removed'; Rows = $honest; Ceiling = 0; Pass = $false },
    @{ Name = 'base H untested moved to M without note'; Rows = $honest + "| A-05 | x | M | $untested | |"; Ceiling = 0; Pass = $false },
    @{ Name = 'base H untested moved to M with reclassified'; Rows = $honest + "| A-05 | x | M | $untested (reclassified: test) | |"; Ceiling = 0; Pass = $true },
    @{ Name = 'base H untested proven'; Rows = $honest + "| A-05 | x | H | $verified | ``unit/probe#an honest proof title`` |"; Ceiling = 0; Pass = $true },
    @{ Name = 'ceiling kept above the real count'; Rows = $honest + "| A-05 | x | H | $verified | ``unit/probe#an honest proof title`` |"; Ceiling = 1; Pass = $false },
    @{ Name = 'new H untested raises the ceiling silently'; Rows = $accepted + "| B-01 | x | H | $untested | |"; Ceiling = 2; Pass = $false },
    @{ Name = 'new H untested noted added'; Rows = $accepted + "| B-01 | x | H | $untested (added: test) | |"; Ceiling = 2; Pass = $true },
    @{ Name = 'existing row downgraded without note'; Rows = @($accepted[1..4]) + "| A-01 | x | H | $untested | |"; Ceiling = 2; Pass = $false },
    @{ Name = 'existing row downgraded noted downgraded'; Rows = @($accepted[1..4]) + "| A-01 | x | H | $untested (downgraded: test) | |"; Ceiling = 2; Pass = $true },
    @{ Name = 'coverage drops: verified row now partial'; Expect = 'covered at base, now'; Rows = @($accepted[1..4]) + "| A-01 | x | M | $partial (missing: test) | ``unit/probe#an honest proof title`` |"; Ceiling = 1; Pass = $false },
    @{ Name = 'coverage drops under a console that does not decode UTF-8'; Latin1 = $true; Expect = 'covered at base, now'; Rows = @($accepted[1..4]) + "| A-01 | x | M | $partial (missing: test) | ``unit/probe#an honest proof title`` |"; Ceiling = 1; Pass = $false },
    @{ Name = 'unchanged rows under a console that does not decode UTF-8'; Latin1 = $true; Rows = $accepted; Ceiling = 1; Pass = $true },
    @{ Name = 'coverage drops with downgraded'; Rows = @($accepted[1..4]) + "| A-01 | x | M | $partial (downgraded: test) | ``unit/probe#an honest proof title`` |"; Ceiling = 1; Pass = $true },
    @{ Name = 'coverage drops: verified row removed'; Expect = 'covered at base, removed'; Rows = @($accepted[1..4]); Ceiling = 1; Pass = $false },
    @{ Name = 'loss hidden by downgraded on a row untested at base'; Expect = 'covered at base, removed'; Rows = @($accepted[1..3]) + "| A-05 | x | H | $untested (downgraded: old) | |"; Ceiling = 1; Pass = $false },
    @{ Name = 'loss hidden by downgraded on a new row'; Expect = 'covered at base, removed'; Rows = @($accepted[1..4]) + "| B-02 | x | M | $partial (downgraded: new) | ``unit/probe#an honest proof title`` |"; Ceiling = 1; Pass = $false },
    @{ Name = 'loss hidden by a gain elsewhere'; Expect = 'covered at base, now'; Rows = @($accepted[1..4]) + "| A-01 | x | M | $partial (missing: test) | ``unit/probe#an honest proof title`` |" + "| B-03 | x | M | $verified | ``unit/probe#an honest proof title`` |"; Ceiling = 1; Pass = $false },
    @{ Name = 'covered row removed, replaced by a new covered row'; Expect = 'covered at base, removed'; Rows = @($accepted[1..4]) + "| B-04 | x | M | $verified | ``unit/probe#an honest proof title`` |"; Ceiling = 1; Pass = $false },
    @{ Name = 'verified row now a known defect stays covered'; Rows = @($accepted[1..4]) + "| A-01 | x | M | $defect (ticket V1-99) | ``unit/probe#an honest proof title`` |"; Ceiling = 1; Pass = $true },
    @{ Name = 'downgraded with a non-breaking space'; Rows = @($accepted[1..4]) + "| A-01 | x | M | $partial (downgraded$([char]0x00A0): test) | ``unit/probe#an honest proof title`` |"; Ceiling = 1; Pass = $true },
    @{ Name = 'stale downgraded note from base excuses nothing'; Expect = 'covered at base, now'; Base = "| A-01 | x | M | $verified (downgraded: old, proved since) | ``unit/probe#an honest proof title`` |"; Rows = @($accepted[1..4]) + "| A-01 | x | M | $partial (downgraded: old, proved since) | ``unit/probe#an honest proof title`` |"; Ceiling = 1; Pass = $false },
    @{ Name = 'fresh downgraded reason over a stale base note'; Base = "| A-01 | x | M | $verified (downgraded: old, proved since) | ``unit/probe#an honest proof title`` |"; Rows = @($accepted[1..4]) + "| A-01 | x | M | $partial (downgraded: the proof takes a shortcut) | ``unit/probe#an honest proof title`` |"; Ceiling = 1; Pass = $true },
    @{ Name = 'downgraded with an empty reason'; Expect = 'covered at base, now'; Rows = @($accepted[1..4]) + "| A-01 | x | M | $partial (downgraded:) | ``unit/probe#an honest proof title`` |"; Ceiling = 1; Pass = $false },
    @{ Name = 'not downgraded is not a downgrade note'; Expect = 'covered at base, now'; Rows = @($accepted[1..4]) + "| A-01 | x | M | $partial (not downgraded: test) | ``unit/probe#an honest proof title`` |"; Ceiling = 1; Pass = $false },
    @{ Name = 'uncovered base row removed shrinks the list'; Expect = 'counted in the coverage at base, removed'; Base = "| A-01 | x | M | $partial (missing: test) | ``unit/probe#an honest proof title`` |"; Rows = @($accepted[1..4]); Ceiling = 1; Pass = $false },
    @{ Name = 'uncovered base row moved to not-yet-delivered'; Expect = 'counted in the coverage at base, now'; Base = "| A-01 | x | M | $partial (missing: test) | ``unit/probe#an honest proof title`` |"; Rows = @($accepted[1..4]) + "| A-01 | x | M | $pending | |"; Ceiling = 1; Pass = $false },
    @{ Name = 'stale reclassified note from base excuses nothing'; Expect = 'counted in the coverage at base, now'; Base = "| A-01 | x | M | $partial (reclassified: stale) | ``unit/probe#an honest proof title`` |"; Rows = @($accepted[1..4]) + "| A-01 | x | M | $pending (reclassified: stale) | |"; Ceiling = 1; Pass = $false },
    @{ Name = 'stale downgraded note raises the ceiling'; Expect = 'the ceiling rose'; Base = "| A-01 | x | H | $partial (downgraded: stale) | ``unit/probe#an honest proof title`` |"; Rows = @($accepted[1..4]) + "| A-01 | x | H | $untested (downgraded: stale) | |"; Ceiling = 2; Pass = $false },
    @{ Name = 'fresh downgraded raises the ceiling by one'; Base = "| A-01 | x | H | $partial (downgraded: stale) | ``unit/probe#an honest proof title`` |"; Rows = @($accepted[1..4]) + "| A-01 | x | H | $untested (downgraded: the proof proves nothing) | |"; Ceiling = 2; Pass = $true },
    @{ Name = 'non-downgraded with a hyphen is not a downgrade note'; Expect = 'covered at base, now'; Rows = @($accepted[1..4]) + "| A-01 | x | M | $partial (non-downgraded: test) | ``unit/probe#an honest proof title`` |"; Ceiling = 1; Pass = $false },
    @{ Name = 'covered row moved to not-yet-delivered with only downgraded'; Expect = 'covered at base, now'; Rows = @($accepted[1..4]) + "| A-01 | x | M | $pending (downgraded: test) | |"; Ceiling = 1; Pass = $false },
    @{ Name = 'covered row moved to not-yet-delivered with reclassified'; Rows = @($accepted[1..4]) + "| A-01 | x | M | $pending (reclassified: moved to V2) | |"; Ceiling = 1; Pass = $true },
    @{ Name = 'a word ending in no does not negate reclassified'; Base = "| A-01 | x | M | $partial (missing: test) | ``unit/probe#an honest proof title`` |"; Rows = @($accepted[1..4]) + "| A-01 | x | M | $pending (casino reclassified: moved to V2) | |"; Ceiling = 1; Pass = $true },
    @{ Name = 'downgraded on a row with no proof at base raises the ceiling'; Expect = 'the ceiling rose'; Base = "| A-01 | x | M | $untested | |"; Rows = @($accepted[1..4]) + "| A-01 | x | H | $untested (downgraded: it matters more) | |"; Ceiling = 2; Pass = $false },
    @{ Name = 'downgraded on a not-shipped row at base raises the ceiling'; Expect = 'the ceiling rose'; Base = "| A-01 | x | L | $pending (V2) | |"; Rows = @($accepted[1..4]) + "| A-01 | x | H | $untested (downgraded: shipped after all) | |"; Ceiling = 2; Pass = $false },
    @{ Name = 'negated added raises the ceiling'; Expect = 'the ceiling rose'; Rows = $accepted + "| B-05 | x | H | $untested (not added: test) | |"; Ceiling = 2; Pass = $false },
    # A base written with the French words of before 12 December: they are read on the base only.
    @{ Name = 'French base: E untested moved to M without note'; Expect = 'High-risk untested at base'; Base = "| A-01 | x | E | $untested | |"; Rows = @($accepted[1..4]) + "| A-01 | x | M | $untested | |"; Ceiling = 1; Pass = $false },
    @{ Name = 'French base: E untested moved to M with reclassified'; Base = "| A-01 | x | E | $untested | |"; Rows = @($accepted[1..4]) + "| A-01 | x | M | $untested (reclassified: test) | |"; Ceiling = 1; Pass = $true },
    @{ Name = 'French base: E untested renamed H, unchanged'; Base = "| A-01 | x | E | $untested | |"; Rows = @($accepted[1..3]) + "| A-05 | x | H | $verified | ``unit/probe#an honest proof title`` |" + "| A-01 | x | H | $untested | |"; Ceiling = 1; Pass = $true },
    @{ Name = 'French note in the checked catalogue counts for nothing'; Expect = 'High-risk untested at base'; Base = "| A-01 | x | E | $untested | |"; Rows = @($accepted[1..4]) + "| A-01 | x | M | $untested (reclassé : test) | |"; Ceiling = 1; Pass = $false },
    @{ Name = 'French base: stale rétrogradé reason renamed downgraded'; Expect = 'covered at base, now'; Base = "| A-01 | x | M | $verified (rétrogradé : old, proved since) | ``unit/probe#an honest proof title`` |"; Rows = @($accepted[1..4]) + "| A-01 | x | M | $partial (downgraded: old, proved since) | ``unit/probe#an honest proof title`` |"; Ceiling = 1; Pass = $false },
    @{ Name = 'French base: stale reclassé reason renamed reclassified'; Expect = 'counted in the coverage at base, now'; Base = "| A-01 | x | M | $partial (reclassé : stale) | ``unit/probe#an honest proof title`` |"; Rows = @($accepted[1..4]) + "| A-01 | x | M | $pending (reclassified: stale) | |"; Ceiling = 1; Pass = $false },
    @{ Name = 'French base: fresh downgraded reason over a stale rétrogradé'; Base = "| A-01 | x | M | $verified (rétrogradé : old, proved since) | ``unit/probe#an honest proof title`` |"; Rows = @($accepted[1..4]) + "| A-01 | x | M | $partial (downgraded: the proof takes a shortcut) | ``unit/probe#an honest proof title`` |"; Ceiling = 1; Pass = $true },
    @{ Name = 'uncovered base row moved to not-yet-delivered with reclassified'; Base = "| A-01 | x | M | $partial (missing: test) | ``unit/probe#an honest proof title`` |"; Rows = @($accepted[1..4]) + "| A-01 | x | M | $pending (reclassified: moved to V2) | |"; Ceiling = 1; Pass = $true }
  )
  # The base gate excuses feature 2 with a floor of 50 %: the list may only
  # shrink and a floor only rise.
  $withThird = $accepted + $featureRows + '## 3. Gamma' + "| H-01 | x | M | $untested | |"
  $baseCases += @(
    @{ Name = 'feature list unchanged'; Below = @{ '2' = 50 }; Rows = $accepted + $featureRows; Ceiling = 1; Pass = $true },
    @{ Name = 'feature floor raised'; Below = @{ '2' = 60 }; Rows = $accepted + $featureRows; Ceiling = 1; Pass = $true },
    @{ Name = 'feature floor lowered'; Below = @{ '2' = 40 }; Rows = $accepted + $featureRows; Ceiling = 1; Pass = $false; Expect = 'feature 2: floor lowered from 50 % to 40 %' },
    @{ Name = 'feature added to the list'; Below = @{ '2' = 50; '3' = 0 }; Rows = $withThird; Ceiling = 1; Pass = $false; Expect = 'feature 3: added to \$BelowTarget' },
    @{ Name = 'feature target lowered'; Below = @{ '2' = 50 }; Target = 60; Rows = $accepted + $featureRows; Ceiling = 1; Pass = $false; Expect = 'feature target lowered from 90 % to 60 %' }
  )
  foreach ($case in $baseCases) {
    $caseGate = if ($case.Below) { New-Gate (Join-Path $root 'feature-gate.ps1') $case.Below } else { $gate }
    if ($case.Target) {
      (Get-Content -Raw -Encoding utf8 $caseGate) -replace '(?m)^\$FeatureTarget = \d+', "`$FeatureTarget = $($case.Target)" |
        Set-Content -Encoding utf8 $caseGate
    }
    $result = Invoke-BaseGate $case.Rows $case.Ceiling $case.Base ([bool]$case.Latin1) $caseGate
    if ($result.Passed -ne $case.Pass) {
      $failures += "base comparison, $($case.Name): expected $(if ($case.Pass) { 'pass' } else { 'refusal' })`n$($result.Output)"
    }
    if ($case.Expect -and $result.Output -notmatch $case.Expect) {
      $failures += "base comparison, $($case.Name): refused for another reason than '$($case.Expect)'`n$($result.Output)"
    }
  }
} finally {
  Pop-Location
}
Remove-Item -Recurse -Force $root, $patrolRoot

if ($failures.Count -gt 0) {
  $failures | ForEach-Object { Write-Host "FAIL: $_" }
  throw "Behaviour gate self-test failed ($($failures.Count))."
}
Write-Host "Behaviour gate self-test passed: honest rows accepted, $($refused.Count) bypasses and $($sheetCases.Count) broken sheets refused, $($featureCases.Count) feature cases and $($baseCases.Count) base comparisons as expected."
