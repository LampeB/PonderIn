# Test suite

Single entry point for testing in this repository.

- [Writing tests](writing-tests.md) — the test pyramid, fixtures and rules for each layer.
- [V1 behaviours](behaviours.md) — every V1 behaviour with its risk, status and
  the tests that prove it; checked in CI by `tool/check-behaviours.ps1`.
- [V1 acceptance on a phone](v1-acceptance.md) — results of the behaviours only a
  phone can prove; a complete `OK` row counts as a proof.
- [Backend inventory](backend-inventory.md) — Edge functions, tables, SQL
  functions and migrations with their tests (lists B2 and B3), and the
  critical files of the app and the backend.
- [Test scenarios](test-scenarios.md) — the scenario list the suites implement.
- [E2E account runbook](../runbooks/e2e-account.md) — activation and isolation
  of the Patrol accounts.

## Test pyramids

Two pyramids, bottom to top: the Flutter app and the backend (Supabase).
Targets, CI floors and rules live in
[writing-tests.md §1](writing-tests.md#1-the-test-pyramids); no target is below
90 %, and list targets (journeys, screens, tables, functions) aim at 100 %.
For the app, CI enforces the global floor and 90 % of behaviours covered in
each feature; the line coverage of each feature is displayed (not blocking yet).

**App**

| # | Layer | Folder | CI | Target |
|---|---|---|---|---|
| 1 | Unit (`U`) | `test/unit/`, `test/seed/` | every PR | 95 % of `lib/domain` + `lib/core`, 90 % of `lib/services` |
| 2 | Widget (`W`) | `test/widget/` | every PR | 90 % of `lib/presentation` |
| 3 | Data (`D`) | `test/integration/` | every PR | 90 % of `lib/data` |
| 4 | Flow (`F`) | `test/flows/` | every PR | every V1 journey |
| 5 | Device E2E (`E`) | `patrol_test/` | Android nightly and on demand; also on the PRs that touch the app or its assets (offline suite: no network, reminders, hands-free) or the suites themselves (the others); iOS weekly proposed, to discuss with lot E of the behaviour plan | every critical journey |
| 6 | Golden (`G`) | `test/golden/` | PRs that touch the app or its assets, nightly and on demand (`golden.yml`) | every V1 journey screen, 3 sizes, light and dark: 49 screens, 294 captures; dialogs not captured yet ([writing guide §5.1](writing-tests.md#51-golden-layer-testgolden)) |

Global floor for layers 1–4: 90 % of lines without generated code.

**Backend**

| # | Layer | Folder | CI | Target |
|---|---|---|---|---|
| B1 | Server unit (`SU`) | `supabase/functions/_shared/*_test.ts` | every PR | 90 % of `_shared/` |
| B2 | Edge function (`SF`) | `supabase/functions/_shared/*_test.ts` | every PR | 7/7 functions, 90 % of their own code |
| B3 | Database (`SD`) | `supabase/tests/` | every PR | every table, SQL function and migration; 90 % of PL/pgSQL function statements, all together and each one |
| B4 | Local Supabase (`SL`) | `supabase/tests/local_stack.py` | backend PRs + nightly | every account journey, bucket and Edge function (7/7), sensitive REST rules |
| B5 | Contract (`SC`) — planned | to create | backend PRs + nightly | every remote datasource method |
| B6 | Backend E2E (`SE`) | `patrol_test/accounts/` | V2 | deferred to V2 |

The backend layers B1–B4 run in the `PR / Provider boundaries` job of
`.github/workflows/pr-validation.yml`. Its step
`python3 tool/check-deno-coverage.py` runs the Deno tests with coverage, writes
the line table to the job summary and fails below the B1 and B2 floors, the
95 % floor of the backend critical files, or when a test fails. One of them,
in `handler_refusals_test.ts`, compares the functions with a refusal test (or
the 410 test) to `deployable-functions.json`: list B2 cannot lose a function.
Run it locally from the repository root (Deno v2.9.6).

B4 runs in the same job when the PR touches `supabase/`, `lib/data/` or the
stack's tooling, and every night on `main` (`local-supabase-nightly.yml`).
Locally (Docker): `python3 tool/local-supabase.py install <folder>` downloads
the pinned Supabase CLI 3.2.0 (set `SUPABASE_CLI` to the path it prints), then
`python3 tool/local-supabase.py start <workdir>` starts the stack and
`python3 supabase/tests/local_stack.py <workdir>` runs the cases;
`stop <workdir>` removes it. `<workdir>` is a disposable folder outside the
repository. The stack needs the network at start: Docker images, and the Node
type definitions that the Edge runtime fetches from npm for bundles that
import `node:` modules.

The real speech model (142 MB) is outside the layers: `speech-model.yml`
downloads it every night, on demand and on the PRs that touch the engine
(`packages/ponderin_whisper/`), this check or the dependencies, with the app's
code and pinned values
(`tool/check_speech_model.dart`), then transcribes an English clip with the
native engine built for the CI computer (`tool/check_speech_model_native.py`).
The host tests use a small fixture, so they cannot see a wrong pinned value.

## Test report

Every CI job that runs the app, Edge function or Android E2E tests also
writes a JSON report with the number of tests, their result and their time,
per level. It is the input of the test dashboard
([plan](../plans/2026-12-04-test-dashboard.md)): the page is delivered (see
[Test dashboard page](#test-dashboard-page)) and published every night (see
[Nightly publication](#nightly-publication)).
[`tool/test_report.py`](../../tool/test_report.py) converts the runner outputs;
its tests are `tool/test_test_report.py`.

| Level | Platform | Source | Workflow, artifact |
|---|---|---|---|
| `unit` (`test/unit/`, `test/seed/`, root), `widget`, `data` (`test/integration/`), `flow`; `golden` (`test/golden/`, counted as skipped: only `golden.yml` runs them) | `host` | `flutter test --file-reporter json:…` | `test.yml` and `pr-validation.yml`, `test-report-flutter` |
| `server` (B1, B2) | `deno` | `deno test --junit-path` through `DENO_JUNIT_PATH` in `tool/check-deno-coverage.py` | `pr-validation.yml`, `test-report-server` |
| `golden` (`test/golden/`) | `host` | `flutter test --tags golden --run-skipped --file-reporter json:…` | `golden.yml`, `test-report-golden` |
| `e2e` | `android` | Patrol's Android JUnit files, read from the sanitized `e2e-reports/` | `e2e.yml`, `test-report-e2e-android-<job>`, kept 7 days like those reports |
| `e2e` | `android` | `run_offline.sh`'s JUnit files, one per test | `e2e-offline.yml`, `test-report-e2e-offline`, kept 7 days |

The `e2e` reports of `e2e.yml` come from the V1 suites, which need no account
([E2E suites of V1](../nightly-e2e.md)). Thomas decided on 5 December that the dashboard counts them as the
app's E2E layer (see the [dashboard plan](../plans/2026-12-04-test-dashboard.md)).
A test file outside the pyramid's folders (for example at the root of
`test/`) counts under `unit`. The coverage step runs even when the
bundle check before it fails, so a failed Deno test keeps its own entry.

Not measured yet: the database (B3) and local Supabase (B4) scripts, which
have no per-test output, iOS E2E, which has no CI run, and the Python tests
of the repository tooling. The other Flutter
runs (due day away from UTC, STT diagnostics) repeat tests already counted
and are left out.

Report format (`schema` 1): the run (`run_url`, `workflow`, `commit` and
`branch`, those of the PR head on a pull request, `generated_at`),
`sources` (the sorted inputs: `flutter`, `server-deno`, `e2e-android`), `levels`
(one line per level and platform, in the order of the app pyramid, then
`server`: `tests`, `passed`, `failed`, `skipped`, `duration_ms`, the sum
of the test times, and `average_ms`) and `tests` (`key`, `level`, `platform`,
`file`, `name`, `status` among `passed`, `failed`, `skipped`, `duration_ms`,
and `message`, cut to 2000 characters plus an ellipsis, for a failure only;
`retried` for the tests of a retried E2E suite, see below). The key
`file|name|platform` never contains a run id, so a test can be followed from
one run to the next. A file that does not compile counts as one failed test
named `loading <file>`. A runner that wrote no readable result (Deno type
error, a step before the tests failed, Patrol stopped before its JUnit, a
file cut short, a Flutter run without its final `done` event) counts as one
failed test named `no test results`; for Flutter it is counted at `unit`/`host`
with the file `test/`, as a broken run rather than a failure of one layer. A
Flutter test started but never finished is failed. A runner whose outcome,
passed by the workflow with `--runner-outcome`, is anything but `success`
(`failure`, or `cancelled` for a job stopped by its timeout or replaced by a
newer push) while its results show no failed test (a Deno module that throws
while loading is left out of its JUnit) adds one failed test named
`runner failed`. So a broken run is never an empty or green level. An E2E
suite retried once by `tool/e2e/run.sh` passes `--retried <reason>`: each of its
tests carries `retried`, the reason its first attempt failed, and the nightly
page shows a suite green on that second attempt as flaky in a banner.
`e2e-offline.yml` passes it too when `tool/e2e/run_offline.sh` retried a
scenario or the app build, but the nightly page does not read that report. Two
tests with the same name in one file get `#2`, `#3` after their name, in run
order, so that every key is unique. A manual E2E run of the umbrella target
`patrol_test/quiz_all_test.dart` files its cases under that file, so their
keys differ from the nightly per-suite runs. Deno steps (`t.step`) belong to their test, which carries
the message of a failed step.
`python3 tool/test_report.py merge <report>... -o <out>` joins reports and
numbers repeated keys the same way; its `inputs` list keeps the `sources`,
run and commit of each input, since they may come from different runs.

### Test dashboard page

[`tool/test_dashboard.py`](../../tool/test_dashboard.py) turns a report into
one static HTML page, readable without JavaScript (tabs are CSS, charts are
inline SVG with a tooltip per night), light or dark with the system by
default, with a theme picker when JavaScript runs. The page is in English, for an
international audience; the catalogue's feature and behaviour names are shown as
[behaviours.md](behaviours.md) writes them, in English. Its
tests are `tool/test_test_dashboard.py`. It takes the look of the dashboard
Thomas provided ([example plan](../plans/2026-12-05-dashboard-example-look.md)):
its stylesheets verbatim (`tool/test_dashboard_example.css`,
`tool/test_dashboard_themes.css`), its header with the “Display” menu, a
row of KPI tiles above the tabs (pass rate with its bar and change, passed,
failed, skipped, chronic, behaviours verified, High-risk without a test) and
its pill tabs.

The overview is a board of blocks
([widgets plan](../plans/2026-12-05-dashboard-widgets.md)). Without
JavaScript it shows the default layout (`DEFAULT_LAYOUT` in the tool). With
it, “Customise” lets the reader add, remove, move (drag, or the row and
column arrows), size (⅓, ½, ⅔, full of a 6-column grid) and rename blocks, add
empty spaces and go back to the default layout, and a menu picks the colour
theme (system, light, dark and ten named palettes; text colours keep a
4.5:1 contrast in each). Both stay in that browser's `localStorage`
(`ponderin-tests:layout`, `ponderin-tests:theme`); a saved layout keeps only
known blocks, each once but generic ones, with valid values (an empty board stays empty;
“Default layout” brings the default back). After each change, keyboard focus returns to the same
control. A block the reader has never been offered (`ponderin-tests:seen`)
joins a saved, non-empty layout once, on a new row at the end.

In “Customise”, a block with settings shows its menus under its bar
(`OPTIONS` in the tool), kept with the block in the saved layout: how many
items a list shows and its threshold. A menu shows only where it changes the block (`when`: the
number's flaky and chronic thresholds for those numbers, the chart's filter
for the pass rate, the table's measure for a column per level or platform,
the list's flip threshold for flaky tests and its nights for chronic ones). The page holds every variant and shows the default one, so
without JavaScript nothing changes.

Generic blocks ([generic widgets plan](../plans/2026-12-05-dashboard-generic-widgets.md),
`MULTI` in the tool) can be added several times, each with its settings, and
their title follows them:

- **Number**: every number of the night, or one of them (pass rate, passed,
  failed, skipped, flaky, chronic, behaviours verified, High-risk without a
  test), with the flaky and chronic thresholds;
- **Chart**: the pass rate or the verified behaviours, night after night,
  over 7, 14 or 30 nights; the pass rate of every test, of one level or of one
  platform;
- **Table**: a row per feature, risk, level and platform, level or
  platform; a column per level or per platform, each cell one measure
  (behaviours tested “by behaviour”, tests, failures, pass rate, total
  time) with a column for all of them and a total row (by behaviour and by
  level, one stacked bar per row instead, as below), or a column per
  measure (tests, failures, rate, total and average time; by level or platform
  the rate night after night, by feature or risk the behaviours tested
  tonight). Tests that prove no behaviour have their own row (except by behaviour); by
  feature or risk, a test counts in the row of each feature (or risk) it
  proves a behaviour of: with a column per level or platform the total row
  counts it once; by measures there is no total row, and the note says the
  rows do not add up. A level has
  the Pyramid's name in rows and columns, but by behaviour the columns keep
  the catalogue's (Intégration = Données, said in the table's note).
  Platforms come in one order (host, Deno, Android, iOS, then any other in
  the report), named alike in rows and columns; by behaviour, a column per
  platform has its own note (only host tests are cited as proofs). By
  behaviour, every view counts a behaviour only through a test at its lowest
  pyramid level, and a test higher up counts nowhere for now; from lot R2 of
  the [revalidations plan](../plans/2026-12-07-revalidations.md), a higher
  test marked "part" (another part of the outcome; French "partie" until
  12 December 2026) counts too, and one
  marked "revalidation" (the same check redone) never does;
- **List**: new failures and recovered tests together, new failures,
  recovered tests, flaky tests (at least 2, 3 or 4 flips), chronic failures
  (red at least 3, 5 or 7 nights in a row) or the most frequent errors, 3, 5,
  10, 20 or every item; a note says when nothing is left.

The tiles, the two charts, the Pyramid, the coverage by feature and level,
the changes since the night before, the most frequent errors and the flaky
tests are their presets (the tiles left the default layout for the KPI row,
`RETIRED`: a saved layout keeps them); a saved layout reads those blocks as their generic
block (`RENAMED`), place, width, title and settings kept (a list keeps its old
default count when the reader chose none). The page holds each generic block's every variant
once, in a `<template>` the script clones; the default layout's cards hold
only the variants their settings choose, and the script drops from a card
what its settings hide (a card is built again when they change). The list of
blocks seen keeps a generic block's preset, so that a new preset still joins
a saved board once, with its settings; a list that kept a generic block's type
gets that type's presets instead, and a block of the saved board that is not
generic counts as seen under the name it was saved with. A preset never joins a board twice:
not next to a block of its type that shows the same (a setting left out
counts as its default). The script,
[`tool/test_dashboard_board.js`](../../tool/test_dashboard_board.js), is
inlined in the page; `node --test tool/test_test_dashboard_board.mjs` tests
its layout and settings rules.

```
python3 tool/test_dashboard.py page --report <report.json> --history <history.json> -o <index.html>
python3 tool/test_dashboard.py demo -o <folder>   # invented data and its index.html, for a look
```

`demo` writes 30 invented nights (`history.json`), the night after them
(`report.json`, with a new failure and a recovered test) and the page built
from both (`index.html`); `page --night 2026-12-05` on the first two rebuilds
it.

`page` adds the night to the compact history (one line per night, one
character per test: `P` passed, `F` failed, `S` skipped, `-` absent; the
level and coverage counts of the night; newest first, 365 nights at most,
tests no kept night ran are dropped) and writes it back. The night defaults
to the report date; a night older than the newest recorded one is refused,
because the page always compares a night with the one before it. The page
shows:

- KPI tiles above the tabs: pass rate (bar, change since the night before), passed, failed
  (new), skipped, chronic (red 7 nights or more), behaviours verified, High-risk behaviours
  without a test; the Number block (“Tonight’s numbers”) adds flaky (by default at least 3 pass/fail flips over 14 nights), chronic
  (by default red 7 nights or more), behaviours verified, High-risk behaviours without a
  test against the ceiling of `tool/check-behaviours.ps1`;
- **Pyramid**: per level and platform, tests, failures, pass rate
  (passed / (passed + failed)), total and average time, and the rate over the
  last 30 nights, and a note naming the layers not measured yet;
- **Coverage**: per feature of the [behaviour catalogue](behaviours.md),
  behaviours, with a test (✅, 🟡, 🐞), verified (✅), High-risk without a test
  in red, behaviours whose cited tests fail tonight, and the verified share
  night after night. A behaviour's tests are tonight's tests whose file and
  title its proofs cite;
- **Coverage by feature and level**: per feature, one bar stacked by
  pyramid level, in the pyramid's order (Unit yellow, Widget pink,
  Integration green, Flow blue, E2E orange, Golden violet, with a legend),
  then “All levels” as “n / N” and its share, measured “by behaviour”:
  n behaviours of the feature have at least one test, cited by their proofs,
  that ran tonight (passed or failed; a skipped test does not count). A
  behaviour counts once, in the lowest level that tests it (by level or
  platform, a row counts a behaviour only through a test at its lowest level).
  Until lot R2 of the [revalidations plan](../plans/2026-12-07-revalidations.md),
  the page counts no higher test; from R2, a higher test marked "part"
  (another part of the outcome; "partie" until 12 December 2026) counts too, and one marked "revalidation"
  (the same check redone) never does. The counts by level
  are written under each bar, and each segment names its level and count on
  hover and for screen readers. Golden stays at 0, since
  the nightly run skips the `test/golden/` tests (only `golden.yml` runs them). E2E counts the `patrol_test/`
  tests that proofs cite. A behaviour proved only by the [phone acceptance sheet](v1-acceptance.md) has no
  nightly test: it counts by its status in Coverage, in no level here, and the Behaviours tab names the sheet. A line-coverage measure needs a files → feature
  table first;
- since the night before: new failures (tests that did not fail the night
  before, first-seen tests included) and recovered tests; flaky tests with
  their last 7 nights (the list adds tests with 2 flips, marked “maybe
  flaky”; the words “flaky” and “maybe flaky” follow the
  fixed recipe, 3 flips or more, whatever threshold the settings pick); the most frequent errors: failure signatures by number of
  tests, with their levels;
- **Failures**: grouped by message signature (numbers, ids, e-mails, URLs,
  tokens and paths removed, UUIDs included), the message of the first test
  with e-mails, URLs and tokens removed (never for E2E: see below), with scope, red streak, behaviours, each test's last 7 nights and
  a command to rerun it (for E2E, the local command of
  [Patrol](#e2e-tests--patrol-real-device) with a device);
- **Behaviours**: every catalogue line with tonight's result of its tests;
- **Archive**: one row per recorded night.

Every value from the report is escaped, and CI run links are kept only
toward `https://github.com/`.

### Nightly publication

[`.github/workflows/test-dashboard-nightly.yml`](../../.github/workflows/test-dashboard-nightly.yml)
runs every night at 19:17 UTC (04:17 in Seoul) on `main`, and on demand:

1. it reuses `test.yml` (host Flutter tests, floors, report) and runs the
   Edge function tests as `pr-validation.yml` does;
2. [`tool/test_dashboard_reports.sh`](../../tool/test_dashboard_reports.sh)
   collects their reports (a level whose job wrote none becomes a broken run)
   and those of the last nightly Android E2E run of the past 24 hours, the
   one `e2e-nightly.yml` dispatches with the target `all`; manual E2E runs
   are left out, and no E2E run means no E2E level that night, while a run
   that wrote no report, or runs that cannot be listed, become a broken E2E
   run;
3. `tool/test_report.py merge` joins them, `tool/test_dashboard.py page`
   updates `tests/history.json` and writes `tests/index.html` on the
   `gh-pages` branch, and the job pushes that folder only. The other
   `gh-pages` pages are never touched.

A red night is published too. The page is public, at
`https://lampeb.github.io/PonderIn/tests/`. Decision of lot 3: E2E failure
messages are never published, because those suites then ran on the hosted
Supabase project with real test accounts; the page keeps their signature
and links the E2E run, whose reports stay 7 days. Other messages lose
their e-mails, URLs, Supabase hosts and tokens (JWT, `sb_secret_`,
`sb_publishable_`, `Bearer`). The Edge function steps copy those of
`pr-validation.yml`: change both together.
Test values shaped like secrets are assembled from pieces, so the secret
scan stays quiet; the one fake JWT committed whole in lot 3 is listed in
[`.gitleaksignore`](../../.gitleaksignore).

## Verify a change before opening a PR

Pull-request validation (`.github/workflows/pr-validation.yml`, job
`flutter-quality`, Flutter 3.44.9) runs these steps in this order. Run the same
ones locally from the repository root:

```
flutter pub get
pwsh -NoProfile -File tool/check-pr-policy.ps1 -BaseRef <base commit sha>
pwsh -NoProfile -File tool/test-check-behaviours.ps1
pwsh -NoProfile -File tool/check-behaviours.ps1 -BaseRef <base commit sha>
python3 -m unittest discover -s tool -p 'test_check_empty_tests.py'
python3 tool/check_empty_tests.py
pwsh -NoProfile -File tool/check-whisper-license.ps1
flutter analyze
flutter test --coverage
pwsh -NoProfile -File tool/check-coverage.ps1
```

The workflow adds two steps between the tests and the coverage floor. The
first runs the due-day tests (`progress_repository_test.dart`,
`smart_lists_test.dart`) again under `TZ=Pacific/Kiritimati` and
`TZ=America/Los_Angeles`: a card is due from the start of its local day, and
in UTC that rule cannot fail. The second is a
`--dart-define=STT_DIAGNOSTICS=true` run of four STT diagnostics test files and
a release-gate executable. Copy them from the workflow when you touch the due
day or speech code. The coverage floor is enforced by `tool/check-coverage.ps1`, in both
this workflow and `test.yml`: 90 % of lines without generated code
(`*.g.dart`, `*.freezed.dart`) and Drift table classes, measured at 90.2 % in CI
(14684 of 16280 lines, 8 fewer than locally) on 2 December 2026. CI covers a few lines fewer than a local
run, so check the CI summary, not only the local figure, when near the floor. The script also prints the total including generated code,
for information only. Right after the policy check, `tool/check-behaviours.ps1`
checks the [behaviour catalogue](behaviours.md) against the base commit: every
cited test title exists, statuses agree with their proofs, and the number of
High-risk behaviours without a test never grows (`test.yml` runs it without a
base). `tool/check_empty_tests.py` then fails on a Dart test that cannot fail
(rule in [writing tests §1.4](writing-tests.md#14-rules)). CI also builds
the debug APK and an iOS simulator build, and runs the Patrol suites below on
an emulator.

## E2E tests — Patrol (real device)

The suites of V1 need no account and no secret (V1-18). When they run, what
each one proves, their artefacts and limits:
[E2E suites of V1](../nightly-e2e.md).

Scenarios are written as readable **given / when / then** steps from a shared
step library (`patrol_test/helpers/steps.dart`), selecting widgets by stable keys
(`lib/core/widget_keys.dart`) rather than localized text. STT is mocked via
`SttSimulator` (`lib/core/stt_simulator.dart`), which is runtime-controllable, so
a step can state intent — `given.theLearnerWillAnswerCorrectly()` — and one run
covers both correct and wrong cases.

Run a suite on a connected Android emulator:
```
patrol test --target patrol_test/quiz_test.dart \
            --dart-define-from-file=patrol_test/e2e.env.json -d <device-id>
```

| File | Scenarios |
|------|-----------|
| `navigation_test.dart` | Bottom navigation · session setup route · Rows of Me · list detail navigation |
| `user_flows_test.dart` | Create/edit/delete a list through the UI · study the resulting list in typing and flashcard modes |
| `today_test.dart` | Today → one tap studies the list · Today → the current lesson |
| `lesson_prerequisites_test.dart` | An unrelated list cannot unlock a lesson · real graduated prerequisite vocabulary unlocks and opens it |
| `language_pairs_test.dart` | EN→KO and KO→FR pair selection · forward typing sessions validate the selected pair |
| `quiz_test.dart` | Voice all-correct→100% · Voice all-wrong→0% · Hands-free auto→100% · Cartes known→100% · Cartes forgotten→0% |
| `quiz_ecrire_test.dart` | Écrire correct/wrong · KO→FR · per-card verdicts · selected 10-card count |
| `script_course_test.dart` | A hangul group opens from the Path · a full practice keeps its best score |

Every scenario uses `isolatedPatrolTest`: a verified reset of the app before it
starts (database, preferences, app folders, notifications: Android no longer
wipes the app data between scenarios), followed by its explicit `given.*`
fixtures. The scenarios with an account are in `patrol_test/accounts/`, outside V1.

Real-STT ("nosim") timeout/retry checks are exercised manually on-device (leave
the simulator off — don't call a `given.theLearnerWillAnswer…` step).

### Offline suite

`patrol_test/offline/`:

- `no_network_test.dart` (OFF-01, OFF-05, LIFE-01 to LIFE-04): a fresh install
  works in airplane mode and keeps everything, and the same journey with the
  network on sends no packet ([offline proof](offline-proof.md));
- `reminders_test.dart` (REM-14 to REM-16): the daily reminder is shown at its
  time, a tap on it opens the app, and it is still shown after a phone restart;
- `hands_free_test.dart` (HF-23, HF-24): a hands-free session, with simulated
  answers, pauses when the screen is locked and when the phone rings or is in a
  call, then resumes and answers each card once.

It runs in `e2e-offline.yml`, every night at 00:47 Asia/Seoul, by hand and on
the PRs that touch the app or its assets; on a started emulator:
`bash tool/e2e/run_offline.sh`. How it works:
[writing guide §2.10](writing-tests.md#210-offline-suite-patrol_testoffline).
The nightly dashboard does not read its results yet.

### Env files

| File | Use |
|------|-----|
| `patrol_test/e2e.env.json` | Settings of every V1 E2E build, no secret; committed |
| `test.accounts.env.json` | For the suites with an account (outside V1). Generated by `python3 tool/e2e/provision.py`; contains one account per scenario and deterministic test settings |
| `test.env.json.example` | Schematic format only; provisioning generates the complete account map |
| `test.nosim.env.json` | Private copy of `patrol_test/e2e.env.json` with the simulator off, for real STT |

---

## Unit & integration tests — Flutter test (host)

Run with:
```
flutter test
```

The integration regressions also cover delayed authentication profiles after
an account switch (`test/unit/auth/auth_notifier_test.dart`), real seeded Korean
prerequisites (`test/unit/grammar/grammar_provider_test.dart`), canonical sync
acknowledgements and tombstones (`test/integration/push_sync_test.dart`), and
offline/reconnect scheduling (`test/unit/sync/push_on_reconnect_test.dart`).
Widget tests verify paper-sheet/flashcard contrast in both themes and stop
pond tickers when reduced motion or an inactive subtree requires it.
`supabase/tests/vocabulary_tombstones.sql` exercises server-side tombstone
dominance under the real authenticated role; these host/SQL checks do not
replace validation on two physical devices.

`test/unit/incoming_link_dispatcher_test.dart` simulates both initial-link
delivery mechanisms and a later warm link. The shared session bootstrap is
exercised with the real header selector and the cold-import route. Explicit
layout regressions use 568 × 320 for splash and 320 × 568 with doubled text
for feedback, including reaching Continue by scrolling.
The welcome-to-auth route is exercised using Tab/Enter through both sign-up
and sign-in, including form submission. With no list, Today's
button opens the real library.
Authentication tests map real Supabase HTTP failures to language-independent
reasons and exercise their FR/EN/KO form messages. The auth streak HTTP path
and shared arithmetic cover both Paris DST transitions. A real SQLite concept
due in both directions is presented as two cards on Today.
Completion tests suspend the mastery read, leave or restart the quiz, then
reopen SQLite; the finished session remains owned by its captured account.
The streak HTTP tests carry its civil date through midnight and preserve a
newer remote profile. Successive imports retain each result in its own route.
Compact pair and source sheets expose the scroll cue before a gesture in FR/EN/KO.

### Native device-speech stop confirmation

After an Android build has initialized the pinned Gradle distribution, run
`pwsh -File tool/test-device-speech.ps1`. The Android CI check runs this too.
Seven JVM scenarios compile the production `DeviceSpeech.kt` and
`OfflineSpeechEngine.kt` (which offline recognizer has the language) with controlled
Android/Flutter doubles and exercise the speed sent to Android, rejection, missing terminal events,
retry, stale callbacks, initialization, client ownership and engine reuse.
The harness lives in `tool/native-tests/device-speech/`; it uses Gradle's
bundled Kotlin compiler and adds no runtime or test dependency. These checks
do not exercise an OEM speech engine or physical audio. Dart channel/widget
tests and the Android/iOS builds remain separate checks.

### `test/unit/fsrs_algorithm_test.dart` (23 tests)
Spaced-repetition scheduling (FSRS algorithm).

- new card: Again / Hard / Good / Easy ratings
- new card: nextReview relative to now
- new card: stability is positive after first rating
- new card: difficulty stays in [1, 10] for all ratings
- learning card: Again keeps in learning
- learning card: Good graduates to review
- learning card: Easy graduates to review
- learning card: rep count increments
- review card: Again → relearning, lapses increment
- review card: Good → stays in review
- review card: Easy → longer interval than Good
- review card: stability increases on successful recall
- relearning card: Again stays in relearning
- relearning card: Good graduates back to review
- retrievability: new card has 0 retrievability
- retrievability: recently reviewed card has high retrievability
- difficulty clamped: repeated Easy does not push below 1
- difficulty clamped: repeated Again does not push above 10
- calendar days: a UTC time adds whole 24-hour days; a local time keeps its
  clock time on the n-th calendar day (V1-26)

### `test/unit/answer_validator_test.dart` (13 tests)
Fuzzy answer matching (Dice-coefficient bigrams).

- blank string is always incorrect
- identical string is exact
- case-insensitive match is exact
- Korean exact match
- accented string matches itself exactly
- accepts any word in a multi-answer list
- matchedWord reflects the best match
- extra trailing char is correctable (threshold 0.85)
- completely wrong answer is incorrect
- closer match scores higher than distant match
- driving mode accepts same valid answers as typing mode
- exact match has score close to 1.0
- wrong answer has lower score than correct answer

### `test/unit/core/hangul_decomposer_test.dart` (14 tests)
`HangulDecomposer` in `lib/core/utils/hangul_decomposer.dart`.

- decompose: single syllable no-jong (`가`→`ㄱㅏ`), with-jong (`한`→`ㅎㅏㄴ`)
- decompose: multi-syllable (`안녕`→`ㅇㅏㄴㄴㅕㅇ`), non-Hangul passthrough, mixed
- decompose: empty string, first/last in Unicode block (boundary values), space/punctuation passthrough
- containsHangul: pure Hangul, mixed, Latin-only, empty, digits/punctuation

### `test/unit/core/string_ext_test.dart` (15 tests)
`StringExt` in `lib/core/extensions/string_ext.dart`.

- normalized: trim, lowercase, trim+lowercase together, empty string
- removeAccents: all 27 accented→ASCII pairs, unaccented unchanged, mixed, Korean unchanged
- isKorean / isFrench: pure Hangul, mixed, Latin-only, empty

### `test/unit/core/hard_coded_text_test.dart` (2 tests)
UI-02: reads the code under `lib/` as Dart source (`package:analyzer`) and
fails on a displayed text written in the code instead of the translation files.

- no V1 screen shows a text written in the code (text widgets, tooltips,
  labels, hints, screen-reader texts, dialog buttons, share subjects, Android
  notification channels, the strings given to the app's own widgets, a key
  shown without `.tr()`, a raw error or its `.message` shown as is); the test
  tools, the STT lab and the debug-only DEV branches are left out
- the analysis itself sees a hard-coded text, a raw error, a key shown as is,
  a `??` fallback and adjacent strings, and lets a translation key read with
  `.tr()`, a debug-only branch and the name PonderIn through

### `test/unit/core/fsrs_time_zone_test.dart` (2 tests)
A card graded in one time zone and read in another (SRS-11): Paris, Tokyo and
New York, each to each. The test process changes zone in place
(`test/helpers/time_zone.dart`, Linux and macOS; reported as skipped on
Windows, where Dart ignores the TZ variable).

- at every hour of a winter and a summer day, the card is due on the next local
  day of the zone of arrival, neither the same day nor a day late
- graded again two days later in the zone of arrival, it counts two days elapsed
  and its next review is a whole number of local days ahead, at the same time

### `test/unit/core/result_test.dart` (10 tests)
`Result<T>` sealed class in `lib/core/errors/failure.dart`.

- isSuccess/isFailure: complementarity for both variants
- valueOrNull: Success→value, Failure→null, nullable type parameter
- exceptionOrNull: Success→null, Failure→exception instance
- fold: correct branch called, wrong branch not called, return value threaded

### `test/unit/domain/subscription_type_test.dart` (8 tests)
`SubscriptionType` in `lib/domain/entities/subscription_type.dart`.

- hasAccess: free→false, student/premium→true
- displayLabel: all three values
- fromString: known values, null, unknown string→free

### `test/unit/auth/sign_up_usecase_test.dart` (9 tests)
`SignUpUseCase` in `lib/domain/usecases/auth/sign_up_usecase.dart`.

- validation failures: empty, 2-char, whitespace-only, hyphen, at-sign, space, accent
- validation successes: exactly 3 chars, alphanumeric+underscore
- normalisation: uppercase→lowercase, mixed-case→lowercase

### `test/unit/quiz/submit_answer_usecase_test.dart` (11 tests)
`SubmitAnswerUseCase` in `lib/domain/usecases/quiz/submit_answer_usecase.dart`.

- timesShown: always increments by 1 regardless of rating
- timesCorrect: Again→no increment, Hard/Good/Easy→increments
- masteryLevel: 0 when reps=0, calculated correctly when reps>0
- FSRS delegation: new+Good→learning, learning+Good→review, FSRS reps/state set
- isSynced: always false after update

### `test/unit/quiz/clock_change_test.dart` (5 tests)
Scheduling across a change of time (SRS-10), run in a child process whose
time zone is Europe/Paris (`test/fixtures/time_zone/clock_change_probe.dart`).

- graded at midday around both clock changes, a card is due the next day
- graded at 23:30 the evening before summer time, or at 00:30 on winter time
  day, a card is due the next calendar day, not a day late or the same day (V1-26)
- an interval of 7 or 30 days lands on the 7th or 30th calendar day at the
  same clock time; a time in the skipped hour moves one hour later, same day
- a learning, review or relearning card graded "again" or "good" across both
  clock changes lands on the calendar day of its interval, at the same time

### `test/unit/data/variant_progress_dto_test.dart` (9 tests)
`VariantProgressDto.toRemoteMap()` in `lib/data/models/variant_progress_dto.dart`.

- field names: all snake_case keys present, no camelCase
- enum serialization: frToKo/koToFr/newCard/review
- nullable dates: null→null in map, non-null→ISO 8601 string

### `test/integration/vocabulary_repository_test.dart` (32 tests)
Import/export, Drift DB operations, and word count correctness.

- importFromJson: returns Success, inserts concepts and variants, streams data, handles errors; a write failing midway rolls the whole import back (IO-12); words are saved in NFC (WORD-04)
- exportToJson: Failure for unknown id, correct data, round-trip preserves everything
- createConcept / deleteConcept: appears/disappears in watchConcepts
- wordCount: add 3→3, delete 1→2, delete all→0

### `test/integration/storage_full_test.dart` (3 tests)
The phone's storage is full (LIFE-16): SQLite itself refuses to grow the
database file (`max_page_count`).

- a grade, an added word and an import are each refused as a whole, with a
  storage failure; every row saved before stays and the file stays sound; the
  next write passes once there is room again

### `test/integration/vocabulary_list_test.dart` (11 tests)
List CRUD, soft-delete, and stream ordering.

- createList: appears in watchMyLists, wordCount=0, distinct IDs
- updateList: name visible, updatedAt changes (>1s wait, second precision), isSynced=false, createdAt preserved
- deleteList: disappears from watchMyLists, raw row has isDeleted=true, its concepts are soft-deleted too (mastery-loss decision 2026-07-04)
- watchMyLists ordering: most recently updated appears first (updatedAt DESC)

### `test/integration/concept_variant_test.dart` (30 tests)
Concept CRUD, variant CRUD, cascade behaviour.

- addConceptWithVariants: atomic insert of 2 variants, wordCount++, langCodes correct
- updateConcept: notes/category visible, updatedAt changes (>1s wait, second precision)
- deleteConcept: disappears from watchConcepts, wordCount--, variants NOT cascade-deleted
- variant CRUD: createVariant, updateVariant (word, isSynced=false), deleteVariant (isDeleted=true)
- editing a word (WORD-08): a new text on either side removes the progress of the whole pair, keeps the review history; same words, register or language only keep it; a word stored decomposed and saved again keeps it
- words saved in NFC (WORD-04): a pair added, a variant created or edited in decomposed form is saved composed; the same word pasted decomposed is a duplicate

### `test/integration/progress_repository_test.dart` (26 tests)
Progress/FSRS layer over in-memory DB.

- getProgress: new-card defaults, existing record unchanged
- updateProgress: all FSRS fields persisted, isSynced=false, readback matches
- getDueCards: new cards returned, excludes future, includes past-due, respects limit, direction isolation
- watchDueCount: 0 when empty, 1 after null nextReview, 0 after future nextReview
- FSRS state transitions: new+Again→learning, new+Good→learning, learning+Good→review, review+Again→relearning
- bidirectional progress isolation: separate rows per direction, no cross-contamination

<a id="flow-layer"></a>

### `test/flows/` — Flow layer
The real `PonderInApp` on the host, launched by `test/helpers/flow_app.dart`:
in-memory Drift database (or a database file, when a test relaunches the app
with `relaunchFlowApp`; with a `FlowCrashRecorder`, the relaunch can open a
copy of that file taken in the middle of a write, as after an OS kill), real
bundled seed content, no network. Since V1-04 the app runs with no account:
Supabase is never initialised, and each launch opens on a local profile
(`launchFlowApp` writes one, or a `seed` hook prepares the database before the
app starts); device voice and the OS reminder scheduler are recording fakes.

- `first_launch_flow_test.dart`: the first launch asks for the two languages,
  offline, then Start seeds the lists of that pair only and opens the alphabet
  (Korean) or Today; left before Start it asks again, and a learner with their
  own list never sees it; for each of the six V1 directions, choosing it seeds
  its lists and a first flashcard session completes and is recorded
- `opening_pages_flow_test.dart`: the first launch, a failed opening and the
  page not found, on a small phone with doubled text in French, English and
  Korean, then their names, targets and contrast in both themes
- `quiz_history_flow_test.dart`: a session with mistakes shows its score, then
  appears with that score in My sessions
- `grammar_lesson_flow_test.dart`: a locked lesson leads to its vocabulary;
  once that vocabulary is known, the lesson opens and its typed drill counts
  toward rule mastery
- `reminder_flow_test.dart`: from Me, the daily reminder is moved,
  turned off and allowed; each choice reaches the scheduler and is saved; a
  reminder turned off stays off after a relaunch; a reminder touched in the open
  app shows Today, unless a session, a dive, a hangul exercise,
  a lesson or a dialog is on
- `dive_flow_test.dart`: a dive into the missed words from the summary, then
  into the due cards from Today, shows the words, and leaves the review dates,
  the answers, the sessions and the streak as they were
- `own_list_flow_test.dart`: a new list gets two typed words and is studied
  at once
- `import_list_flow_test.dart`: an exported list file is imported from the
  lists screen; a damaged file is refused with a translated message and adds
  nothing
- `export_import_flow_test.dart`: an English → Korean list exported from
  its page reaches the share sheet as one JSON file, and importing that file
  gives back the same pair and words; an empty file and another app's file
  are refused with their own translated message and add nothing (V1-10)
- `settings_flow_test.dart`: the theme and the app language change the whole
  app from Me, and the daily reminder is scheduled again in the new
  language
- `relaunch_flow_test.dart`: the app is closed cleanly (not killed) and
  opened again on the same database file and saved preferences; a new list, its words, a finished
  session and its review dates are back; starter lists are not seeded again,
  an edited starter word and a deleted starter list stay so; the chosen
  theme, app language, voice speed, reminder and direction are kept; a
  4-day streak is still 4 days after a relaunch (local study days)
- `hands_free_flow_test.dart`: with cards due, "Changer" on Today
  starts the review in the chosen mode (hands free, voice, typing, cards); a
  hands-free review runs to its summary without a touch, with the speech
  simulator (`SttSimulator`) answering right: each word is read in its own
  language, each answer is stored as "good", and the session shows in the
  history
- `word_change_flow_test.dart`: words typed with Hangul, accents and both
  apostrophes are saved and shown as typed; a word pasted in decomposed
  form is saved composed (NFC, WORD-04) and the same word typed normally is
  accepted; a studied word rewritten in its
  list shows its new form in the next typed session, and its old form is
  refused, and it starts again from zero while the other words keep their
  progress (WORD-08, V1-08);
  a deleted word leaves the next review and the home count of cards to
  review
- `spaced_review_flow_test.dart`: time passes by moving the stored review
  dates back (progress, sessions, answers; not study days or the streak), and
  the app is opened again on the same database after 30 days and after the
  clock is set back; a card known today is not due the same day, then from the
  start of the day of its date, before its exact time, the home screen counts
  it and the daily review proposes it (that test waits for the next day when
  midnight is less than two minutes away, since the due cards are read
  against the system clock); after 30 days away
  every card is due and the review runs to its summary; with the phone clock
  set two days back, a new review schedules no card in the past
- `time_zone_flow_test.dart`: the app is closed in Paris, opened again in Tokyo
  then in New York on the same database file; every card is there with the same
  review instants, the home screen counts the due ones and the streak follows
  the local days, also when the learner lands on the day before (SRS-11)
- `list_delete_flow_test.dart`: cancelling a list deletion removes nothing;
  confirming it removes the list and its progress, and every other list,
  starter lists included, keeps its words and progress, and a practice of
  the remaining list asks its own cards only
- `double_tap_flow_test.dart`: "Je savais" tapped twice, and again while the
  card leaves, grades the card once; "Valider" and "Continuer" tapped twice
  in a typed session record one answer and skip no card
- `two_directions_flow_test.dart`: French → Korean and Korean → French are
  each studied once from the list their Today screen names;
  once ten cards of one and four of the other are due (the six other
  Korean → French cards are dated far ahead, and a reviewed card waits
  two days or more, so the test may run across midnight), the Today screen
  of each direction shows its own path (list studied last, current lesson) and its
  own count, never the other's, its daily review asks those cards and no
  other, and switching back finds the first direction's path
  and count unchanged
- `killed_app_flow_test.dart`: an import and a list deletion are recorded
  write by write; whichever write the app is killed after, the list is
  absent or whole (import) or whole or deleted with all its concepts, word
  forms and progress (deletion), never half; each kill is read from a
  throwaway copy, so the relaunch opens what the kill left, journal included; relaunched from the middle of either, the app
  shows no such list and imports the file whole again, or still shows the
  list with its words. Three cards graded then "Quitter", or then a kill,
  keep their three grades after a relaunch; the killed session is not
  recorded and My sessions stays empty
- `content_update_flow_test.dart`: a new release's starter content (a word
  added to the greetings list, two words corrected), served in place of the
  bundled files with the registry `version` raised; on an install already
  seeded, it adds its word and keeps the word the learner rewrote and the
  one they deleted (LIFE-14, LIFE-15); a relaunch with the same version
  changes nothing
- `storage_full_flow_test.dart`: the storage runs out (`FlowStorage` refuses
  every write); a flashcard session says that part of it is not saved, goes on
  and repeats it on the summary, as it does when only the end of the session
  is refused; the add dialog says the word is not saved, keeps it typed and
  saves it once there is room again; an import says that nothing was
  imported; what was saved before stays (LIFE-16)
- `interface_language_flow_test.dart`: English, then Korean, chosen in the
  settings; each tab, the set-up of a session, a new list with its words and a
  flashcard session to its summary show no French interface text (the
  strings of `fr.json` that the language translates differently, anywhere
  in a painted text, tooltip or screen-reader label, at each scroll
  position) and no overflow; the flow app's languages and French fallback
  are those PonderInLocalization ships
- `interface_language_journeys_flow_test.dart`: English, then Korean, from
  the first launch (the interface language saved before it, as the phone's
  choice): every V1 journey (preparation,
  home, a new list with its menus and dialogs, write, voice and hands-free
  sessions to their summary, export and import, My sessions, Me and
  reminders, a grammar lesson, Level 0 hangul) shows no French interface text
  and some text of the chosen language (shared checker:
  `test/helpers/interface_language.dart`); on a 320 × 568 screen with text at
  200 %, no walked screen overflows, from editing a word and the cards,
  write, voice and hands-free sessions to the import message (V1-27; the
  profile overflowed until V1-06 removed its name and subscription card);
  measured with the shipped fonts (V1-07), a list page keeps room for its
  words
- `streak_flow_test.dart`: the streak on the home screen is computed on the
  device from the local study days of the local profile (no server chain in
  V1): a first session starts it at 1 and a second session the same day
  keeps it; four days studied up to yesterday grow to five; after a missed
  day it shows 0, then 1; the app's study day clock
  (`launchFlowApp(clock:)`) stays at noon of the day the tests start, so
  they may run across midnight
- `offline_flow_test.dart`: without network, a V1 journey (home, a list and
  its words, a flashcard session to its summary) sends no request at all
  (`flowRequests` stays empty); every interface font painted on the journey,
  the Hangul one included, is found in the app's assets (V1-07); no screen of
  the journey speaks of synchronisation (no offline banner since V1-06)
- `accessibility_flow_test.dart`: Flutter's screen-reader name, tap size and
  text contrast guidelines, and a focus check (every tappable element takes
  the keyboard focus), on each main tab and on the screens opened from them
  (an empty then a filled list page and its menu, a session from its set-up
  to its summary, the Lists tab with that list, a card of the cards mode,
  My sessions and that session's summary, Me with a streak, the voice settings,
  reminders, Level 0, a grammar lesson), each scrolled down to its end, in
  the light and the dark theme (V1-11)
- `navigation_flow_test.dart`: with no account, the sign-in screens are
  never shown and every screen opens; an unknown address shows a translated
  page with a button home (V1-06); the system Back on each tab
  root returns to home, on home it closes the app, and on a stacked screen
  it returns to the previous one (V1-25)
- `v1_scope_flow_test.dart`: a first launch offers no account and creates a
  local profile; since V1-06 no screen outside V1: Me
  has no account, subscription or sign-out section; Me,
  the add-word dialog and a list's menu offer no sign-out,
  Premium, AI or share link; `/social`, `/paywall` and `/import` show the
  not-found page; a fourth own list is created (the word cap is checked in
  `test/integration/paywall_gate_test.dart`); since V1-05 the app makes no call to the link plugin (no `ponderin://` link listened for)
- `local_profile_flow_test.dart`: a first V1 launch on a database with two
  former accounts takes over the most recent one; the other owner's lists
  stay hidden (even by address) and its rows are unchanged

### `test/golden/` — Golden layer
Reference captures of every screen of the V1 journeys, at three sizes, light
and dark, driven by the flow app; how they are written, run and updated is in
the [writing guide §5.1](writing-tests.md#51-golden-layer-testgolden). Each
journey is a `group` of six tests (`small`, `phone`, `tablet` × `light`,
`dark`); its captures are in `test/golden/goldens/<screen>/`.

- `lists_golden_test.dart`: a first launch (Today, Prepare a session and what to
  study, starter lists,
  the lists screen with its import link), then a list the learner makes (its
  form, empty, the add dialog, its words, its edit mode, its menu with export, the session set-up)
- `opening_golden_test.dart`: the first launch, a failed opening, an unknown
  address
- `session_golden_test.dart`: a card session (question, answer, summary),
  then the home screen with its streak, My sessions and the two ponds; a written
  session (question, right and wrong answer); a voice question; a hands-free
  session paused; a dive from Today
- `review_golden_test.dart`: a starter list, then its cards due on the home
  screen, the review prepared from there, and the home screen after a
  relaunch
- `lessons_golden_test.dart`: the Path, a locked lesson, a grammar lesson (an example, its
  summary, a check, the set-up of its exercises), the letters of a
  hangul group, the hangul table, a hangul exercise and its verdict
- `profile_golden_test.dart`: Me, reminders, the voice settings, the app
  language picker and the home screen in English

| Feature | Screens |
|---|---|
| 1. App upgrade, 2. Relaunch | `02-home-after-relaunch` |
| 3. Startup and offline | `03-home-first-launch` |
| 4. Today | `04-prepare-first-session`, `04-what-to-study` |
| 5. Lists | `05-lists`, `05-new-list` |
| 6. Words | `06-add-word`, `06-list-words`, `06-edit-list` |
| 7. Import and export | `07-list-menu` |
| 8. Preparing a session | `08-prepare-session` |
| 9. Session | `09-summary` |
| 10. Cards | `10-card-question`, `10-card-answer` |
| 11. Write | `11-write-question`, `11-write-right`, `11-write-wrong` |
| 12. Voice | `12-voice-question`, `12-voice-answer` |
| 13. Hands-free | `13-hands-free-paused` |
| 14. Spaced review | `14-home-cards-due`, `14-prepare-review` |
| 15. Streak | `15-home-streak` |
| 16. Grammar | `16-path`, `16-path-closed`, `16-lesson`, `16-lesson-example`, `16-lesson-summary`, `16-lesson-check`, `16-prepare-lesson` |
| 17. Hangul level 0 | `17-hangul-group`, `17-hangul-table`, `17-hangul-exercise`, `17-hangul-verdict` |
| 18. Progress | `18-my-sessions`, `18-mastered-words`, `18-past-session`, `18-pond-words`, `18-pond-rules` |
| 19. Reminders | `19-reminders` |
| 20. Settings | `20-me`, `20-voice` |
| 21. Interface and language | `21-app-language`, `21-home-in-english` |
| 22. Bundled content | `22-starter-list` |
| 23. Dive | `23-dive` |

---

The latest full host-test count and coverage are recorded in
[PROJECT_STATUS.md](../../PROJECT_STATUS.md); rerun `flutter test` for the current
checkout. The Patrol E2E suite above runs separately on a device.

---

## App bugs found and fixed by these tests

| Bug | File | Fix |
|-----|------|-----|
| `updateConcept` silently failed: missing `createdAt` in companion caused Drift NOT NULL violation | `lib/data/repositories/vocabulary_repository_impl.dart` | Added `createdAt: Value(updated.createdAt)` to the companion |
| `getDueCards` returned future-scheduled cards as new cards: `existingVariantIds` only included due rows, so future-scheduled variants fell into `newVariantIds` | `lib/data/repositories/progress_repository_impl.dart` + `lib/data/datasources/local/daos/progress_dao.dart` | Added `getExistingVariantIds` DAO method; `getDueCards` now uses it to distinguish truly-new from scheduled-future |
| `updateProgress` passed through caller's `isSynced` value instead of always forcing `false` | `lib/data/repositories/progress_repository_impl.dart` | Added `copyWith(isSynced: false, updatedAt: DateTime.now())` before upsert |
