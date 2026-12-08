# Self-test of tool/check-behaviours.ps1: each case below is a way to cheat
# the behaviour gate that a review found. The gate must refuse every one of
# them and accept the honest rows. Fixtures are written to a temporary folder.

$ErrorActionPreference = 'Stop'
$gate = Join-Path $PSScriptRoot 'check-behaviours.ps1'
$root = Join-Path ([System.IO.Path]::GetTempPath()) "behaviour-gate-$PID"
New-Item -ItemType Directory -Force -Path (Join-Path $root 'unit'), (Join-Path $root 'flows'), (Join-Path $root 'helpers') | Out-Null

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

$verified = [char]::ConvertFromUtf32(0x2705)
$defect = [char]::ConvertFromUtf32(0x1F41E)
$untested = [char]::ConvertFromUtf32(0x274C)
$device = [char]::ConvertFromUtf32(0x1F4F5)
$partial = [char]::ConvertFromUtf32(0x1F7E1)
$pending = [char]::ConvertFromUtf32(0x23F3)
$header = "| ID | B | R | S | P |`n|---|---|---|---|---|"

function Invoke-Gate([string[]]$rows) {
  $catalogue = Join-Path $root 'catalogue.md'
  (@($header) + $rows) -join "`n" | Set-Content -Encoding utf8 $catalogue
  $output = & pwsh -NoProfile -File $gate -Catalogue $catalogue -TestRoot $root -MaxHighUntested 1 2>&1 | Out-String
  return @{ Passed = $LASTEXITCODE -eq 0; Output = $output }
}

$accepted = @(
  "| A-01 | x | M | $verified | ``unit/probe#an honest proof title`` |",
  "| A-02 | x | M | $verified | ``unit/probe#keeps working without lists`` |",
  "| A-03 | x | M | $verified | ``unit/probe#a title that is split across two lines`` |",
  "| A-04 | x | M | $verified | ``unit/probe#a torn-off body test title`` |",
  "| A-05 | x | E | $untested | |"
)
# Honest proofs on several pyramid levels: the one above the lowest says what it adds, or that it redoes the same check.
$acceptedLevels = @(
  "| A-06 | x | M | $verified | ``unit/probe#an honest proof title``<br>``flows/probe_flow#a flow that goes through`` (revalidation : the real screens) |",
  "| A-07 | x | M | $verified | ``flows/probe_flow#a flow that goes through`` |",
  "| A-08 | x | M | $verified | ``flows/probe_flow#a flow that goes through`` (revalidation$([char]0x00A0): the real screens), ``unit/probe#an honest proof title`` |",
  "| A-09 | x | M | $verified | ``root_probe#a test at the root of the test folder``<br>``flows/probe_flow#a flow that goes through`` (revalidation : the real screens) |",
  "| A-10 | x | M | $verified | ``unit/probe#an honest proof title``<br>``flows/probe_flow#a flow that goes through`` (partie : the screen shows it) |",
  "| A-12 | x | M | $verified | ``widget/probe_widget#a widget that shows the result``<br>``integration/probe_data#a real query under the screen`` (partie : the real query) |",
  "| A-13 | x | M | $verified | ``golden/probe_golden#a golden capture of the screen`` (revalidation : the capture)<br>``seed/probe_seed#a seed file that holds the rule`` |",
  "| A-11 | x | M | $verified | ``unit/probe#an honest proof title``, ``flows/probe_flow#a flow that goes through`` (partie$([char]0x00A0): the screen) |"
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
  'indented row' = "  | R-14 | x | E | $untested | |"
  'quoted row' = "> | R-15 | x | E | $untested | |"
  'row without leading bar' = "R-16 | x | E | $untested | |"
  'bad ID' = "| R17 | x | E | $untested | |"
  'ceiling exceeded' = "| R-18 | x | E | $untested | |"
  'library @TestOn' = "| R-19 | x | M | $verified | ``unit/platform_only#a test limited to the browser`` |"
  'parent folder in path' = "| R-20 | x | M | $verified | ``unit/../unit/probe#an honest proof title`` |"
  'backslash in path' = "| R-21 | x | M | $verified | ``unit\probe#an honest proof title`` |"
  'higher proof without a note' = "| R-22 | x | M | $verified | ``unit/probe#an honest proof title``<br>``flows/probe_flow#a flow that goes through`` |"
  'higher proof first, comma separated' = "| R-23 | x | M | $verified | ``flows/probe_flow#a flow that goes through``, ``unit/probe#an honest proof title`` |"
  'revalidation note without a reason' = "| R-24 | x | M | $verified | ``unit/probe#an honest proof title`` (revalidation :) |"
  'revalidation on the lowest level' = "| R-25 | x | M | $verified | ``unit/probe#an honest proof title``<br>``unit/probe#keeps working without lists`` (revalidation : x) |"
  'only revalidations' = "| R-26 | x | M | $verified | ``flows/probe_flow#a flow that goes through`` (revalidation : y) |"
  'note on the next proof only' = "| R-27 | x | M | $verified | ``flows/probe_flow#a flow that goes through``<br>``unit/probe#an honest proof title`` (revalidation : z) |"
  'part note without a reason' = "| R-29 | x | M | $verified | ``unit/probe#an honest proof title`` (partie :) |"
  'part on the lowest level' = "| R-30 | x | M | $verified | ``unit/probe#an honest proof title``<br>``unit/probe#keeps working without lists`` (partie : x) |"
  'capitalised note' = "| R-31 | x | M | $verified | ``unit/probe#an honest proof title`` (Revalidation : x) |"
  'orphan note under the lowest proof' = "| R-34 | x | M | $verified | ``unit/probe#an honest proof title``<br>(revalidation : x) |"
  'data proof above a widget' = "| R-35 | x | M | $verified | ``widget/probe_widget#a widget that shows the result``<br>``integration/probe_data#a real query under the screen`` |"
  'orphan note after a comma' = "| R-36 | x | M | $verified | ``unit/probe#an honest proof title``, (revalidation : x) |"
  'orphan note identical to an attached one' = "| R-37 | x | M | $verified | ``flows/probe_flow#a flow that goes through`` (revalidation : r)<br>``unit/probe#an honest proof title``<br>(revalidation : r) |"
  'parenthesis inside a reason' = "| R-38 | x | M | $verified | ``unit/probe#an honest proof title``<br>``flows/probe_flow#a flow that goes through`` (partie : the rule (V1-09) applied) |"
  'note before the first proof' = "| R-39 | x | M | $verified | (revalidation : x) ``unit/probe#an honest proof title`` |"
  'separator inside a reason' = "| R-40 | x | M | $verified | ``unit/probe#an honest proof title``<br>``flows/probe_flow#a flow that goes through`` (partie : x <br> y) |"
  'misspelt note on the lowest proof' = "| R-41 | x | M | $verified | ``unit/probe#an honest proof title`` (partiee : typo) |"
  'plural note' = "| R-33 | x | M | $verified | ``unit/probe#an honest proof title`` (revalidations : x) |"
  'note after the separator' = "| R-32 | x | M | $verified | ``unit/probe#an honest proof title``<br>``flows/probe_flow#a flow that goes through``<br>(revalidation : x) |"
  'reason made of a space entity' = "| R-42 | x | M | $verified | ``unit/probe#an honest proof title``<br>``flows/probe_flow#a flow that goes through`` (partie : &nbsp;) |"
  'reason made of spaces and entities' = "| R-43 | x | M | $verified | ``unit/probe#an honest proof title``<br>``flows/probe_flow#a flow that goes through`` (revalidation : &#160; &NBSP;) |"
  'reason made of a numeric space entity' = "| R-45 | x | M | $verified | ``unit/probe#an honest proof title``<br>``flows/probe_flow#a flow that goes through`` (partie : &#8194;&#8203;) |"
  'reason made of punctuation' = "| R-46 | x | M | $verified | ``unit/probe#an honest proof title``<br>``flows/probe_flow#a flow that goes through`` (partie : - …) |"
  'reason made of a zero-width space' = "| R-47 | x | M | $verified | ``unit/probe#an honest proof title``<br>``flows/probe_flow#a flow that goes through`` (partie : $([char]0x200B)) |"
  'reason made of named space entities' = "| R-48 | x | M | $verified | ``unit/probe#an honest proof title``<br>``flows/probe_flow#a flow that goes through`` (partie : &Tab;&NewLine;&NonBreakingSpace;&#x200B;) |"
  'reason made of a Hangul filler' = "| R-49 | x | M | $verified | ``unit/probe#an honest proof title``<br>``flows/probe_flow#a flow that goes through`` (partie : $([char]0x3164)$([char]0x115F)) |"
  'upper-case separator inside a reason' = "| R-44 | x | M | $verified | ``unit/probe#an honest proof title``<br>``flows/probe_flow#a flow that goes through`` (partie : x <BR> y) |"
  'folder outside the pyramid' = "| R-28 | x | M | $verified | ``helpers/probe#a helper outside the pyramid`` |"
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
}

$failures = @()
foreach ($key in $expectedMessage.Keys) {
  if (-not $refused.Contains($key)) { $failures += "expected message for an unknown case: $key" }
}
$result = Invoke-Gate ($accepted + $acceptedLevels)
if (-not $result.Passed) { $failures += "honest rows were refused:`n$($result.Output)" }
foreach ($case in $refused.GetEnumerator()) {
  $result = Invoke-Gate ($accepted + $case.Value)
  if ($result.Passed) { $failures += "accepted: $($case.Key)" }
  elseif ($expectedMessage.ContainsKey($case.Key) -and
    -not $result.Output.Contains($expectedMessage[$case.Key])) {
    $failures += "refused for another reason: $($case.Key)`n$($result.Output)"
  }
}

# Comparison with the base commit (-BaseRef), in a throwaway git repository
# whose base holds the honest rows and a gate with a ceiling of 1.
$repo = Join-Path $root 'repo'
New-Item -ItemType Directory -Force -Path (Join-Path $repo 'tool'), (Join-Path $repo 'docs/tests') | Out-Null
(Get-Content -Raw -Encoding utf8 $gate) -replace '\[int\]\$MaxHighUntested = \d+', '[int]$MaxHighUntested = 1' |
  Set-Content -Encoding utf8 (Join-Path $repo 'tool/check-behaviours.ps1')
$repoCatalogue = Join-Path $repo 'docs/tests/behaviours.md'
(@($header) + $accepted) -join "`n" | Set-Content -Encoding utf8 $repoCatalogue
Push-Location $repo
try {
  git init -q 2>&1 | Out-Null
  git -c user.name=gate -c user.email=gate@example.invalid add -A 2>&1 | Out-Null
  git -c user.name=gate -c user.email=gate@example.invalid commit -q -m base 2>&1 | Out-Null
  function Invoke-BaseGate([string[]]$rows, [int]$ceiling, [string]$baseRow, [bool]$latin1) {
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
      $output = if ($latin1) {
        # A console that does not decode UTF-8 (Git Bash on Windows).
        & pwsh -NoProfile -Command "[Console]::OutputEncoding = [System.Text.Encoding]::Latin1; & '$gate' -Catalogue '$repoCatalogue' -TestRoot '$root' -MaxHighUntested $ceiling -BaseRef HEAD; exit `$LASTEXITCODE" 2>&1 | Out-String
      } else {
        & pwsh -NoProfile -File $gate -Catalogue $repoCatalogue -TestRoot $root -MaxHighUntested $ceiling -BaseRef HEAD 2>&1 | Out-String
      }
      return @{ Passed = $LASTEXITCODE -eq 0; Output = $output }
    } finally {
      if ($baseRow) { git reset -q --hard $honestBase 2>&1 | Out-Null }
    }
  }
  $honest = $accepted[0..3]
  $baseCases = @(
    @{ Name = 'unchanged rows'; Rows = $accepted; Ceiling = 1; Pass = $true },
    @{ Name = 'base E untested removed'; Rows = $honest; Ceiling = 0; Pass = $false },
    @{ Name = 'base E untested moved to M without note'; Rows = $honest + "| A-05 | x | M | $untested | |"; Ceiling = 0; Pass = $false },
    @{ Name = 'base E untested moved to M with reclassé'; Rows = $honest + "| A-05 | x | M | $untested (reclassé : test) | |"; Ceiling = 0; Pass = $true },
    @{ Name = 'base E untested proven'; Rows = $honest + "| A-05 | x | E | $verified | ``unit/probe#an honest proof title`` |"; Ceiling = 0; Pass = $true },
    @{ Name = 'ceiling kept above the real count'; Rows = $honest + "| A-05 | x | E | $verified | ``unit/probe#an honest proof title`` |"; Ceiling = 1; Pass = $false },
    @{ Name = 'new E untested raises the ceiling silently'; Rows = $accepted + "| B-01 | x | E | $untested | |"; Ceiling = 2; Pass = $false },
    @{ Name = 'new E untested noted ajouté'; Rows = $accepted + "| B-01 | x | E | $untested (ajouté : test) | |"; Ceiling = 2; Pass = $true },
    @{ Name = 'existing row downgraded without note'; Rows = @($accepted[1..4]) + "| A-01 | x | E | $untested | |"; Ceiling = 2; Pass = $false },
    @{ Name = 'existing row downgraded noted rétrogradé'; Rows = @($accepted[1..4]) + "| A-01 | x | E | $untested (rétrogradé : test) | |"; Ceiling = 2; Pass = $true },
    @{ Name = 'coverage drops: verified row now partial'; Expect = 'covered at base, now'; Rows = @($accepted[1..4]) + "| A-01 | x | M | $partial (manque : test) | ``unit/probe#an honest proof title`` |"; Ceiling = 1; Pass = $false },
    @{ Name = 'coverage drops under a console that does not decode UTF-8'; Latin1 = $true; Expect = 'covered at base, now'; Rows = @($accepted[1..4]) + "| A-01 | x | M | $partial (manque : test) | ``unit/probe#an honest proof title`` |"; Ceiling = 1; Pass = $false },
    @{ Name = 'unchanged rows under a console that does not decode UTF-8'; Latin1 = $true; Rows = $accepted; Ceiling = 1; Pass = $true },
    @{ Name = 'coverage drops with rétrogradé'; Rows = @($accepted[1..4]) + "| A-01 | x | M | $partial (rétrogradé : test) | ``unit/probe#an honest proof title`` |"; Ceiling = 1; Pass = $true },
    @{ Name = 'coverage drops: verified row removed'; Expect = 'covered at base, removed'; Rows = @($accepted[1..4]); Ceiling = 1; Pass = $false },
    @{ Name = 'loss hidden by rétrogradé on a row untested at base'; Expect = 'covered at base, removed'; Rows = @($accepted[1..3]) + "| A-05 | x | E | $untested (rétrogradé : ancien) | |"; Ceiling = 1; Pass = $false },
    @{ Name = 'loss hidden by rétrogradé on a new row'; Expect = 'covered at base, removed'; Rows = @($accepted[1..4]) + "| B-02 | x | M | $partial (rétrogradé : neuf) | ``unit/probe#an honest proof title`` |"; Ceiling = 1; Pass = $false },
    @{ Name = 'loss hidden by a gain elsewhere'; Expect = 'covered at base, now'; Rows = @($accepted[1..4]) + "| A-01 | x | M | $partial (manque : test) | ``unit/probe#an honest proof title`` |" + "| B-03 | x | M | $verified | ``unit/probe#an honest proof title`` |"; Ceiling = 1; Pass = $false },
    @{ Name = 'covered row removed, replaced by a new covered row'; Expect = 'covered at base, removed'; Rows = @($accepted[1..4]) + "| B-04 | x | M | $verified | ``unit/probe#an honest proof title`` |"; Ceiling = 1; Pass = $false },
    @{ Name = 'verified row now a known defect stays covered'; Rows = @($accepted[1..4]) + "| A-01 | x | M | $defect (ticket V1-99) | ``unit/probe#an honest proof title`` |"; Ceiling = 1; Pass = $true },
    @{ Name = 'rétrogradé with a non-breaking space'; Rows = @($accepted[1..4]) + "| A-01 | x | M | $partial (rétrogradé$([char]0x00A0): test) | ``unit/probe#an honest proof title`` |"; Ceiling = 1; Pass = $true },
    @{ Name = 'stale rétrogradé note from base excuses nothing'; Expect = 'covered at base, now'; Base = "| A-01 | x | M | $verified (rétrogradé : ancien, prouvé depuis) | ``unit/probe#an honest proof title`` |"; Rows = @($accepted[1..4]) + "| A-01 | x | M | $partial (rétrogradé : ancien, prouvé depuis) | ``unit/probe#an honest proof title`` |"; Ceiling = 1; Pass = $false },
    @{ Name = 'fresh rétrogradé reason over a stale base note'; Base = "| A-01 | x | M | $verified (rétrogradé : ancien, prouvé depuis) | ``unit/probe#an honest proof title`` |"; Rows = @($accepted[1..4]) + "| A-01 | x | M | $partial (rétrogradé : la preuve passe par un raccourci) | ``unit/probe#an honest proof title`` |"; Ceiling = 1; Pass = $true },
    @{ Name = 'rétrogradé with an empty reason'; Expect = 'covered at base, now'; Rows = @($accepted[1..4]) + "| A-01 | x | M | $partial (rétrogradé :) | ``unit/probe#an honest proof title`` |"; Ceiling = 1; Pass = $false },
    @{ Name = 'non rétrogradé is not a downgrade note'; Expect = 'covered at base, now'; Rows = @($accepted[1..4]) + "| A-01 | x | M | $partial (non rétrogradé : test) | ``unit/probe#an honest proof title`` |"; Ceiling = 1; Pass = $false },
    @{ Name = 'uncovered base row removed shrinks the list'; Expect = 'counted in the coverage at base, removed'; Base = "| A-01 | x | M | $partial (manque : test) | ``unit/probe#an honest proof title`` |"; Rows = @($accepted[1..4]); Ceiling = 1; Pass = $false },
    @{ Name = 'uncovered base row moved to not-yet-delivered'; Expect = 'counted in the coverage at base, now'; Base = "| A-01 | x | M | $partial (manque : test) | ``unit/probe#an honest proof title`` |"; Rows = @($accepted[1..4]) + "| A-01 | x | M | $pending | |"; Ceiling = 1; Pass = $false },
    @{ Name = 'stale reclassé note from base excuses nothing'; Expect = 'counted in the coverage at base, now'; Base = "| A-01 | x | M | $partial (reclassé : vieux) | ``unit/probe#an honest proof title`` |"; Rows = @($accepted[1..4]) + "| A-01 | x | M | $pending (reclassé : vieux) | |"; Ceiling = 1; Pass = $false },
    @{ Name = 'stale rétrogradé note raises the ceiling'; Expect = 'the ceiling rose'; Base = "| A-01 | x | E | $partial (rétrogradé : vieux) | ``unit/probe#an honest proof title`` |"; Rows = @($accepted[1..4]) + "| A-01 | x | E | $untested (rétrogradé : vieux) | |"; Ceiling = 2; Pass = $false },
    @{ Name = 'fresh rétrogradé raises the ceiling by one'; Base = "| A-01 | x | E | $partial (rétrogradé : vieux) | ``unit/probe#an honest proof title`` |"; Rows = @($accepted[1..4]) + "| A-01 | x | E | $untested (rétrogradé : la preuve ne prouve rien) | |"; Ceiling = 2; Pass = $true },
    @{ Name = 'non-rétrogradé with a hyphen is not a downgrade note'; Expect = 'covered at base, now'; Rows = @($accepted[1..4]) + "| A-01 | x | M | $partial (non-rétrogradé : test) | ``unit/probe#an honest proof title`` |"; Ceiling = 1; Pass = $false },
    @{ Name = 'covered row moved to not-yet-delivered with only rétrogradé'; Expect = 'covered at base, now'; Rows = @($accepted[1..4]) + "| A-01 | x | M | $pending (rétrogradé : test) | |"; Ceiling = 1; Pass = $false },
    @{ Name = 'covered row moved to not-yet-delivered with reclassé'; Rows = @($accepted[1..4]) + "| A-01 | x | M | $pending (reclassé : repoussé en V2) | |"; Ceiling = 1; Pass = $true },
    @{ Name = 'negated ajouté raises the ceiling'; Expect = 'the ceiling rose'; Rows = $accepted + "| B-05 | x | E | $untested (pas ajouté : test) | |"; Ceiling = 2; Pass = $false },
    @{ Name = 'uncovered base row moved to not-yet-delivered with reclassé'; Base = "| A-01 | x | M | $partial (manque : test) | ``unit/probe#an honest proof title`` |"; Rows = @($accepted[1..4]) + "| A-01 | x | M | $pending (reclassé : repoussé en V2) | |"; Ceiling = 1; Pass = $true }
  )
  foreach ($case in $baseCases) {
    $result = Invoke-BaseGate $case.Rows $case.Ceiling $case.Base ([bool]$case.Latin1)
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
Remove-Item -Recurse -Force $root

if ($failures.Count -gt 0) {
  $failures | ForEach-Object { Write-Host "FAIL: $_" }
  throw "Behaviour gate self-test failed ($($failures.Count))."
}
Write-Host "Behaviour gate self-test passed: honest rows accepted, $($refused.Count) bypasses refused, $($baseCases.Count) base comparisons as expected."
