# Ponderin — test strategy

> **En bref (FR) :** Ponderin est une app Flutter construite avec des agents IA,
> sous un filet de tests strict. Deux pyramides de tests (app et backend), un
> catalogue de comportements contrôlé en CI, un plancher de couverture à 90 %,
> une relecture de chaque PR par quatre agents indépendants et un tableau de
> bord des tests publié chaque nuit. Ce fichier résume la démarche ; le détail
> technique est dans [`docs/tests/`](docs/tests/README.md).

Ponderin is a side project in which most of the code is written by AI agents
(Claude Code, Codex). The human role is to own the plan, the decisions and the
quality bar. This page explains that quality bar: what is tested, how it is
measured, how every change is reviewed and where the results are published.

**Live test dashboard:** <https://lampeb.github.io/PonderIn/tests/>
(published every night from `main`).

## At a glance

Figures from the nightly run of 5 December 2026. The dashboard has the
current ones.

| | |
|---|---|
| Automated tests per run | ~1,900: 806 unit, 477 widget, 438 data, 52 flow (Flutter, host), 108 server (Deno) |
| Plus, on every PR | SQL tests on the database schema, row-level security and migrations; a local Supabase stack for backend changes |
| App line coverage | CI fails below **90 %** (generated code excluded) |
| V1 behaviour catalogue | 291 user-visible behaviours, each with a risk level and its proving tests; **0 high-risk behaviour without a test**, enforced by CI |
| PR review | 4 independent AI reviewer agents per PR, read-only, until all 4 are clean on the same commit |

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
| Device E2E (Patrol, Android) | `patrol_test/` | nightly and on demand | every critical journey |
| Golden | `test/golden/` | planned | every V1 journey screen |

**Backend (Supabase)**

| Layer | Folder | Runs | Target |
|---|---|---|---|
| Server unit | `supabase/functions/_shared/*_test.ts` | every PR | 90 % of `_shared/` |
| Edge functions | `supabase/functions/_shared/*_test.ts` | every PR | 7/7 functions, 90 % of their own code |
| Database | `supabase/tests/` | every PR | every table, SQL function and migration; 90 % of PL/pgSQL statements |
| Local Supabase stack | `supabase/tests/local_stack.py` | backend PRs and nightly | every account journey, bucket and Edge function |
| Contract | to create | planned | every remote data source method |

Coverage rules: no target below 90 %, line floors only go up, top layers are
measured as lists (a journey either has its test or not), and a short list of
critical files must stay at 95 % each.
Details: [writing tests §1](docs/tests/writing-tests.md#1-the-test-pyramids).

## 2. Tests measured by behaviour

Line coverage says what code ran, not what the user can rely on. So the main
measure for V1 is a [catalogue of behaviours](docs/tests/behaviours.md): one
row per action and observable result ("given … when … then …"), with its risk
(high, medium, low), its status (verified, partial, known defect, untested,
device only, not delivered) and references to the tests that prove it.

`tool/check-behaviours.ps1` checks the catalogue on every PR:

- each cited test must exist and be active (not skipped);
- a verified row needs a proof, an untested row must not claim one;
- the number of untested **high-risk** behaviours has a ceiling that can only
  go down. It reached **0** on 5 December 2026.

## 3. Mechanical gates in CI

[`pr-validation.yml`](.github/workflows/pr-validation.yml) must be green
before a merge. `main` is protected: up-to-date branch, signed commits,
resolved conversations, no force-push.

- Flutter analysis, format and the host suite with its **90 % coverage floor**
  ([`tool/check-coverage.ps1`](tool/check-coverage.ps1)).
- The behaviour catalogue check above.
- Deno tests with coverage floors per layer and per critical file
  ([`tool/check-deno-coverage.py`](tool/check-deno-coverage.py)).
- SQL tests with a 90 % floor on PL/pgSQL statements
  ([`tool/check-sql-coverage.py`](tool/check-sql-coverage.py)).
- Android and iOS simulator builds, dependency review, secret scan (gitleaks).
- A repository policy check: no build output or private configuration
  committed, and documentation updated with code
  ([`tool/check-pr-policy.ps1`](tool/check-pr-policy.ps1)).

## 4. AI review loop: four independent agents

CI checks what is deterministic. Reviewer agents look for judgement errors
that CI cannot express. Full spec: [PR validation](docs/pr-validation.md).

| Reviewer | Looks for |
|---|---|
| Product, contract and experience | a documented decision contradicted, stale docs, localisation, accessibility, small screens |
| Code quality, architecture and performance | duplication, wrong layer boundaries, needless abstractions, avoidable rebuilds or I/O |
| Correctness and tests | regressions, edge cases, persistence bugs, missing or fragile tests |
| Security and delivery | secrets, permissions, risky CI workflows or dependencies |

How the loop works:

1. Each reviewer starts **without the author's context**, reads the diff
   against `main` and cannot change the branch.
2. Each one returns a typed verdict: `Blocking`, `Important` or `Suggestion`.
3. All findings of a pass are merged, then fixed in one commit.
4. Any new commit resets every verdict: the loop runs again on the new commit.
5. The PR is ready only when **all four are clean on the same commit**. A
   cycle is capped at 10 passes; past that, a human decides.

The PR body records the reviewed commit and each verdict. An example:
[PR #91](https://github.com/LampeB/PonderIn/pull/91). The profiles live in
[`.codex/agents/`](.codex/agents/), and every process change is a dated
decision in [`docs/decisions/`](docs/decisions/README.md).

## 5. Reporting

- **Test report per run.** Every CI job that runs tests writes one JSON
  report: tests, result and time per level
  ([`tool/test_report.py`](tool/test_report.py)).
- **Nightly dashboard.** [`tool/test_dashboard.py`](tool/test_dashboard.py)
  turns the reports into a static page: pass rate night after night, the
  pyramid, coverage by feature and level, new failures, flaky and chronic
  tests, most frequent errors. It works without JavaScript; with it, the
  board can be customised. <https://lampeb.github.io/PonderIn/tests/>
- **Device acceptance (recette).** Manual and Patrol runs on a real Android
  phone against a dedicated test environment
  ([runbook](docs/runbooks/recette-staging.md)).

## 6. Known gaps

The strategy is written down before it is complete. Open items:

- Device E2E suites still depend on test accounts and are paused until the
  offline V1 suite lands; iOS E2E is not in CI yet.
- Golden and contract layers are planned, not built.
- Some medium- and low-risk behaviours are still untested or partly tested;
  the CI summary of each run shows the table by risk.

## Read next

- [Test suite documentation](docs/tests/README.md): commands, report format,
  dashboard internals.
- [Writing tests](docs/tests/writing-tests.md): fixtures and rules for each
  layer.
- [Backend inventory](docs/tests/backend-inventory.md): every Edge function,
  table and SQL function with its tests.
- [Test plans](docs/README.md): how the pyramid, the behaviour catalogue and
  the dashboard were delivered, one PR at a time.
