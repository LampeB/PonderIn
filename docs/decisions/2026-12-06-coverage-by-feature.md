---
status: accepted
date: 2026-12-06
owners: [Thomas]
supersedes: ["the decision of 5 December 2026 to keep a single global app floor (docs/plans/2026-12-02-tests-by-behaviour.md)"]
---

# Decision — coverage targets per feature

## Context

On 5 December Thomas kept one global floor for the app: 90 % of the lines of
the whole app, no floor per folder
([plan "tests by behaviour"](../plans/2026-12-02-tests-by-behaviour.md#thomass-decisions-of-5-december)).
On 6 December he noted that several features of the
[behaviour catalogue](../tests/behaviours.md) were below 90 % while the global
rate was above it, and that the tiers of the test pyramid were meant per
feature, not for the project as a whole. A plan in four PRs (coverage by
feature, golden tests, E2E without accounts, E2E of the missing features) was
presented to him and validated; this record holds the two decisions it rests
on (recorded on 13 December, with its PR 1).

## Decision

1. **Behaviours, per feature, blocking.** Each feature of the catalogue (a
   `## n.` section) has at least 90 % of its counted behaviours covered (✅ or
   🐞). CI fails a PR below that, from PR 1. A feature that cannot reach 90 %
   on the host yet is listed in `tool/check-behaviours.ps1` with a floor at
   its current rate and the reason; the list may only shrink and a floor only
   rise. On 13 December: 13 hands-free (three rows need a real phone), 19
   reminders (three rows are device-only, PR 4 of the plan proves two in
   E2E), 22 bundled content (one row is a human proofreading).
   Since 23 December none is left: that row, CONT-04, is now a cross-review by
   Claude and Codex (Thomas's decision of 21 December).
2. **Lines, per feature, displayed then blocking.** The lines of each
   feature's code ([`feature-code.toml`](../tests/feature-code.toml)) are
   covered at 95 % for its logic (`lib/domain`, `lib/core`) and at 90 % for
   its screens and data (`lib/presentation`, `lib/data`); `lib/services`
   keeps its 90 %. CI shows these numbers first, and blocks on them once the
   gaps are closed.

The global 90 % line floor (`tool/check-coverage.ps1`) stays; these targets
are added to it.

## Consequences

- `tool/check-behaviours.ps1` computes and checks the rate of each feature;
  `tool/feature_line_coverage.py` prints the lines of each feature in the CI
  summary.
- Closing the line gaps per feature is a separate PR, costed once the numbers
  are known.

## References

- [Writing tests §1.1](../tests/writing-tests.md#11-coverage-rules)
- [The CI check](../tests/behaviours.md#the-ci-check)
