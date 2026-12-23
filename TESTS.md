# PonderIn — test strategy

> **In short:** PonderIn is a Flutter app built with AI agents, under a
> strict test net. Two test pyramids (app and backend), a behaviour catalogue
> checked in CI, a 90 % coverage floor, a merge rule based on review by 1 to 4
> independent agent profiles depending on the files changed (checked in CI
> since 5 December, see §4) and a test dashboard planned every night. This
> file summarises the approach; the technical detail is in
> [`docs/tests/`](docs/tests/README.md).

This page is a summary for visitors. It sets no rule of its own: the
[test documentation](docs/tests/README.md),
[writing tests](docs/tests/writing-tests.md) and
[PR validation](docs/pr-validation.md) are the reference if they differ.

PonderIn is a side project in which most of the code is written by AI agents
(Claude Code, Codex). The human role is to own the plan, the decisions and the
quality bar. This page explains that quality bar: what is tested, how it is
measured, how changes are meant to be reviewed (and how
consistently that was done) and where the results are published.

**Live test dashboard:** <https://lampeb.github.io/PonderIn/tests/>
(scheduled every night from `main`; first publication on 5 December 2026).

## At a glance

Figures of 13 December 2026 on `main` (commit `043d82e`): Flutter tests,
line coverage and behaviours from its
[CI run](https://github.com/LampeB/PonderIn/actions/runs/49053539428), Deno
tests from the validation of
[PR #134](https://github.com/LampeB/PonderIn/pull/134), whose last commit has
the same files. The dashboard shows the last published night, so it can lag
`main` by a day.

| | |
|---|---|
| Flutter and Deno tests per run | 2,065 (run of PR #134, before the tests of PR #143): 836 unit, 580 widget, 480 data, 61 flow (Flutter, host), 108 server (Deno); 12 Flutter tests skipped |
| Plus, on every PR | SQL tests on the database schema, row-level security and migrations; a local Supabase stack for backend changes |
| App line coverage | **91.3 %** (15,889 of 17,398 lines, generated code and Drift tables excluded); CI fails below **90 %** |
| V1 behaviour catalogue | 292 user-visible behaviours, each with a risk level and, when tested, its proving tests; **no high-risk behaviour marked untested** (CI ceiling at 0 since [PR #87](https://github.com/LampeB/PonderIn/pull/87)) |
| Behaviour coverage | **94.8 %**: of the 289 behaviours already delivered, 274 are either verified (245) or a known defect recorded by a test (29); the 15 others do not count (6 partly verified, 2 untested, 7 provable only on a device). CI also requires **90 % in each feature**, except three features listed with a floor (13 hands-free, 19 reminders, 22 bundled content) |
| PR review | merge rule: up to 5 independent AI reviewer profiles, read-only, chosen by the files the PR changes, its size, the sensitive zones it touches and its earlier Blockers, on Claude and Codex (at most 10 verdicts per pass; a single engine can be enough up to 50 changed lines outside the sensitive zones), two clean passes in a row on the head commit, no finding on the head in an earlier pass, one cycle of at most 10 passes per PR; review table opens the description; Codex launcher fails on an incomplete pass or another commit (`tool/test_codex_review.py`, in PR validation, with fake cygpath and codex in a throwaway clone) |

## 1. Two test pyramids

The rule is to prove a behaviour at the **lowest layer that can prove it**:
most behaviour is provable far below a device or a running server.

**App (Flutter)**

| Layer | Folder | Runs | Target |
|---|---|---|---|
| Unit | `test/unit/`, `test/seed/` | every PR | 95 % of `lib/domain` + `lib/core`, 90 % of `lib/services` |
| Widget | `test/widget/` | every PR | 90 % of `lib/presentation` |
| Data (Drift on real SQLite) | `test/integration/` | every PR | 90 % of `lib/data` |
| Flow (whole app on the host) | `test/flows/` | every PR | every V1 journey |
| Device E2E (Patrol, Android) | `patrol_test/` | a journey with no network, reminders and interrupted hands-free sessions (`patrol_test/offline/`): nightly and on the PRs that touch the app or its assets; account suites: on demand, nightly runs gated (see §6) | every critical journey |
| Golden (Linux reference) | `test/golden/` | PRs touching the UI, nightly, on demand | every V1 journey screen (dialogs not captured yet) |

**Backend (Supabase)**

| Layer | Folder | Runs | Target |
|---|---|---|---|
| Server unit | `supabase/functions/_shared/*_test.ts` | every PR | 90 % of `_shared/` |
| Edge functions | `supabase/functions/_shared/*_test.ts` | every PR | 7/7 functions, 90 % of their own code |
| Database | `supabase/tests/` | every PR | every table, SQL function and migration; 90 % of PL/pgSQL statements |
| Local Supabase stack | `supabase/tests/local_stack.py` | backend PRs and nightly | every account journey, bucket and Edge function |
| Contract | to create | planned | every remote data source method |

Coverage rules: no target below 90 %, and top layers are measured as lists (a
journey either has its test or not). On the app side, CI enforces 90 % of
all app lines and, since Thomas's decision of 6 December (added to that
global floor, which stays), 90 % of behaviours covered in each
feature of the catalogue, the main measure of the app; the line coverage of
each feature (95 % logic, 90 % services, screens and data) is shown in the CI
summary and becomes blocking once the gaps are closed. On the backend side, CI enforces the server-unit,
Edge-function and PL/pgSQL floors, 95 % per critical backend file, and the
lists already complete: 7/7 Edge functions, the access matrix, the replay of
every migration and a test for every called SQL function. Details of what is
enforced and what is still a target are in writing-tests §1.1.
Details: [writing tests §1](docs/tests/writing-tests.md#1-the-test-pyramids).

## 2. Tests measured by behaviour

Line coverage says what code ran, not what the user can rely on. So the main
measure for V1 is a [catalogue of behaviours](docs/tests/behaviours.md): one
row per action and observable result ("given … when … then …"), with its risk
(high, medium, low), its status (verified, partial, known defect, untested,
device only, not delivered) and references to the tests that prove it.

`tool/check-behaviours.ps1` checks the catalogue on every PR:

- each cited test must exist and be active (not skipped), under `test/` or, for
  an emulator test, `patrol_test/`;
- a result on a phone counts only if its row in the
  [acceptance sheet](docs/tests/v1-acceptance.md) holds `OK`, the date, the
  device and the tested commit;
- a verified row needs a proof, an untested row must not claim one;
- a proof above the behaviour's lowest pyramid level says what it adds:
  "(part: …)" for another part of the outcome (it counts), or
  "(revalidation: …)" for the same check redone higher (it does not count)
  (until 12 December 2026 these notes were French, "(partie : …)" and
  "(revalidation : …)"; the risk letters, formerly E/M/F, are H/M/L);
- the number of **high-risk** behaviours marked untested (❌) has a ceiling.
  Each new proof lowers it; it may rise by one only for a row noted "added:"
  (newly found) or "downgraded:" (a proof that proved
  nothing), formerly "ajouté :" and "rétrogradé :", visible in
  review. It reached **0** on 5 December 2026. "Not marked
  untested" is not "fully proven": partial rows and known defects are listed
  in §6.

## 3. Mechanical gates in CI

[`pr-validation.yml`](.github/workflows/pr-validation.yml) and the push test
workflow ([`test.yml`](.github/workflows/test.yml)) must be green before a
merge. `main` is protected: up-to-date branch, signed commits,
resolved conversations, no force-push.

- Flutter analysis, format and the host suite with its **90 % coverage floor**
  ([`tool/check-coverage.ps1`](tool/check-coverage.ps1)).
- The behaviour catalogue check above.
- Every Dart test can fail: no test without a check, no `expect(true, …)`
  or `expect(x, x)`
  ([`tool/check_empty_tests.py`](tool/check_empty_tests.py), since
  9 December 2026, no allow list).
- Content gates: the seed validity test checks every curriculum file against
  its format contract, and each grammar rule's test vectors run against its
  language module ([content authoring](docs/seed-content-authoring.md)).
- Deno tests with coverage floors per layer and per critical file
  ([`tool/check-deno-coverage.py`](tool/check-deno-coverage.py)).
- SQL tests with a 90 % floor on PL/pgSQL statements
  ([`tool/check-sql-coverage.py`](tool/check-sql-coverage.py)).
- Android and iOS simulator builds, dependency review, secret scan (gitleaks),
  workflow security checks, and a license boundary check for the Whisper
  engine. The full list is in the workflow file.
- A repository policy check: no build output or private configuration
  committed, and documentation updated with code
  ([`tool/check-pr-policy.ps1`](tool/check-pr-policy.ps1)).
- Separate from the workflows above: the review table check
  `PR / Review report` ([`review-report.yml`](.github/workflows/review-report.yml)),
  described in §4, with its current status.

## 4. AI review loop: up to five independent agents

CI checks what is deterministic. Reviewer agents look for judgement errors
that CI cannot express. Full spec: [PR validation](docs/pr-validation.md).
What the reviewers report and how the two engines differ, with figures:
[AI review, measured](docs/ai-review-measured.md).

| Reviewer | Looks for |
|---|---|
| Product, contract and experience | a documented decision contradicted, stale docs, localisation, accessibility, small screens |
| Code quality, architecture and performance | duplication, wrong layer boundaries, needless abstractions, avoidable rebuilds or I/O |
| Correctness and tests | regressions, edge cases, persistence bugs, missing or fragile tests |
| Security and delivery | secrets, permissions, risky CI workflows or dependencies |
| AI instructions and configuration | only for a PR that changes what AI agents are told or allowed to do: a rule weakened or lost, a reviewer relaxed, too many rights |

Each profile the PR needs (by the files it changes, since 9 December:
[decision](docs/decisions/2026-12-09-review-by-changed-files.md); also by its
size and the sensitive zones it touches, since 12 December:
[decision](docs/decisions/2026-12-12-review-matrix-levels.md)) runs on
Claude and on Codex (at most ten reports per pass). Since 13 December, a PR
of 50 changed lines or fewer outside those zones needs a single engine per kind
of file, and each pass with a Blocker adds reviewers to the next ones
([decision](docs/decisions/2026-12-13-review-escalation-single-engine.md)), and
a PR that changes AI instructions needs the fifth profile
([decision](docs/decisions/2026-12-13-ai-instructions-reviewer.md)). Since
8 December, Codex runs on Thomas's PC through a Remote Control session
([decision](docs/decisions/2026-12-08-two-clean-passes.md)).

How the loop works:

1. Each reviewer starts **without the author's context**, reads the diff
   against `main` and is instructed not to change the branch (Claude:
   read-only by instruction, with a sub-agent type without write tools when
   one exists; Codex: read-only sandbox without network).
2. Each finding is typed Blocker, Important or Suggestion; each reviewer
   ends with a verdict, `CLEAN` or `BLOCKED`. Blocker and Important
   findings stop the merge.
3. All findings of a pass are merged, then fixed in one commit.
4. Any new commit resets every verdict: the loop runs again on the new commit.
5. The PR is ready only after **two clean passes in a row on its head
   commit**, each with the verdicts of every reviewer the PR
   requires (at most ten). A finding on the head is fixed in a new
   commit, not by running the reviewers again. A PR has one cycle, capped at
   10 passes; past that, the PR is closed and a human decides.

The PR body records the reviewed commit, each pass and each verdict, as in
[PR #81](https://github.com/LampeB/PonderIn/pull/81) (three passes, Claude
only). From the merge of the gate on 5 December
([PR #94](https://github.com/LampeB/PonderIn/pull/94)), the PR body must also
carry a review table: one row per reviewer profile and engine (Claude and
Codex), one column per pass, and `X,Y,Z` counts (Blocker, Important,
Suggestion). The `PR / Review report` check
([decision](docs/decisions/2026-12-05-review-table-gate.md)) fails the PR
unless, since 8 December, the last two columns are consecutive passes on the
PR head with the verdicts of every required reviewer (see above) and no
Blocker or Important finding
([decision](docs/decisions/2026-12-08-two-clean-passes.md)). It runs `main`'s script, but a PR can edit the workflow file that
calls it ([trigger decision](docs/decisions/2026-12-05-review-table-pull-request.md)),
so workflow changes are reviewed. It is a required check of `main`
(seen on 8 December). It checks the
report, not that the agents ran. Every PR merged from
[#96](https://github.com/LampeB/PonderIn/pull/96) to
[#134](https://github.com/LampeB/PonderIn/pull/134) (13 December) carries its
review table. Before this check, the loop was only a rule kept by the session
preparing the PR, and more than a third of the 40 PRs merged up to
5 December had no recorded pass in their body. The profiles live in
[`.codex/agents/`](.codex/agents/), and every process change is a dated
decision in [`docs/decisions/`](docs/decisions/README.md).

## 5. Reporting

- **Test report per run.** Flutter, Deno and Android E2E runs write one JSON
  report each: tests, result and time per level (SQL and local Supabase
  suites have no per-test output yet)
  ([`tool/test_report.py`](tool/test_report.py)).
- **Nightly dashboard.** [`tool/test_dashboard.py`](tool/test_dashboard.py)
  turns the reports into a static page: pass rate night after night, the
  pyramid, coverage by feature and level, new failures, flaky and chronic
  tests, most frequent errors. It works without JavaScript; with it, the
  board can be customised. <https://lampeb.github.io/PonderIn/tests/> The
  published page is rebuilt from the latest night, so it can lag the
  features of the tool on `main`.
- **Release build.** `build-apk.yml`, on manual dispatch, validates the Android release build
  without any key and inspects the APK (permissions, native SDKs:
  [`tool/inspect_apk.py`](tool/inspect_apk.py)). iOS delivery is deferred until
  archive, signing and device testing are validated.
- **Device acceptance (recette).** Manual runs of a release build on an
  Android phone, pointed at the hosted dev/test Supabase project through a
  staging relay
  ([runbook](docs/runbooks/recette-staging.md)).

## 6. Known gaps

The strategy is written down before it is complete. Open items:

- Most Device E2E suites still depend on Supabase test accounts: they run on
  demand, and their nightly run stays gated until the offline V1 suite is
  complete. It has a journey with no network, the reminders and the interrupted
  hands-free sessions so far
  (`patrol_test/offline/`, every night and on the PRs that touch the app or
  its assets).
  iOS E2E is not in CI yet.
- The contract layer is planned, not built. The golden layer runs in its own
  workflow; the nightly dashboard does not read its report yet.
- Behaviour catalogue on 13 December 2026: of 149 high-risk behaviours, 130 are
  verified, 2 partly verified, 15 have a known defect recorded by a test and
  2 are device only. 2 of 122 medium-risk and none of 21 low-risk behaviours
  are untested. The CI summary of each run shows the
  current table by risk.

## Read next

- [Test suite documentation](docs/tests/README.md): commands, report format,
  dashboard internals.
- [Writing tests](docs/tests/writing-tests.md): fixtures and rules for each
  layer.
- [Backend inventory](docs/tests/backend-inventory.md): every Edge function,
  table and SQL function with its tests.
- [Test plans](docs/README.md): how the pyramid, the behaviour catalogue and
  the dashboard were delivered, one PR at a time.
