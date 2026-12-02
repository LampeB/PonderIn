# Self-test of tool/check-behaviours.ps1: each case below is a way to cheat
# the behaviour gate that a review found. The gate must refuse every one of
# them and accept the honest rows. Fixtures are written to a temporary folder.

$ErrorActionPreference = 'Stop'
$gate = Join-Path $PSScriptRoot 'check-behaviours.ps1'
$root = Join-Path ([System.IO.Path]::GetTempPath()) "behaviour-gate-$PID"
New-Item -ItemType Directory -Force -Path (Join-Path $root 'unit') | Out-Null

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

$verified = [char]::ConvertFromUtf32(0x2705)
$untested = [char]::ConvertFromUtf32(0x274C)
$device = [char]::ConvertFromUtf32(0x1F4F5)
$partial = [char]::ConvertFromUtf32(0x1F7E1)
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
}

$failures = @()
$result = Invoke-Gate $accepted
if (-not $result.Passed) { $failures += "honest rows were refused:`n$($result.Output)" }
foreach ($case in $refused.GetEnumerator()) {
  $result = Invoke-Gate ($accepted + $case.Value)
  if ($result.Passed) { $failures += "accepted: $($case.Key)" }
}
Remove-Item -Recurse -Force $root

if ($failures.Count -gt 0) {
  $failures | ForEach-Object { Write-Host "FAIL: $_" }
  throw "Behaviour gate self-test failed ($($failures.Count))."
}
Write-Host "Behaviour gate self-test passed: honest rows accepted, $($refused.Count) bypasses refused."
