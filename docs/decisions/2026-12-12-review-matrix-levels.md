---
status: accepted
date: 2026-12-12
owners: [Thomas]
supersedes: [2026-12-09-review-by-changed-files.md] # partly: point 1, the profiles given by the changed files alone
---

# Decision — required reviewers by size and sensitive zone

> **Partly superseded** on 29 December 2026 by the
> [Claude only decision](2026-12-29-claude-only-reviews.md): the required reviewers
> run on Claude only. The profiles of levels N1 to N4 do not change.

> **Partly superseded** on 13 December 2026 by the
> [escalation and single engine decision](2026-12-13-review-escalation-single-engine.md):
> a level N0 for PRs of 50 changed lines or fewer outside the sensitive zones,
> where one engine can be enough, and more reviewers after each pass with a
> Blocker. A PR with 0 changed lines counts
> as large. Levels N1 to N4 do not change.

## Context

Since 9 December, the reviewers a PR needs follow the type of its files only.
A three-line fix to a test gets the same reviewers as a 2,000-line one, and
`docs/pr-validation.md`, which rules every PR, is read by Product/contract
alone. On 12 December Thomas validated a plan for a dynamic review, in five
PRs. The first one moved the rule, unchanged, into
[`tool/review-matrix.toml`](../../tool/review-matrix.toml). This is the
second.

## Decision

1. **One level for the whole PR**, from its size (lines added plus lines
   deleted, as GitHub counts them) and the sensitive zones it touches:

   | | no sensitive zone | sensitive zone |
   | --- | --- | --- |
   | small: 300 lines or fewer | N1 | N3 |
   | large: more than 300 | N2 | N4 |

2. **A sensitive zone** is what can stop a learner from using the app, or
   block another important function (Thomas's definition). The list of paths
   is the `[sensitive]` table of the matrix file; a small PR changes it.
3. **Profiles by level and kind of file** (pc Product/contract, cq Code
   quality, ct Correctness/tests, sd Security/delivery), each on Claude and
   on Codex:

   | Level | Docs | Tests | Tools and CI | App, data, the rest |
   | --- | --- | --- | --- | --- |
   | N1 | pc | ct | cq, ct | pc, cq, ct |
   | N2 | pc | cq, ct | cq, ct, sd | all four |
   | N3 | pc, sd | cq, ct, sd | all four | all four |
   | N4 | pc, ct, sd | all four | all four | all four |

   N2 is the rule of 9 December. A PR needs the union of the profiles of all
   its files, at its level. From one level to the next, no kind of file loses
   a profile: the script refuses a matrix that breaks this.
4. **In doubt, more reviewers.** An unknown size counts as large. No list of
   files, or a matrix that is missing or wrong, requires all four profiles. A
   path under `.codex/` always requires Security/delivery.
5. **The level never goes down during a review.** A PR that grows or touches
   a zone goes up, and the new profiles read `n/a` in the earlier passes. A PR
   that shrinks keeps the rows of its table.

Two clean passes in a row on the head, ten passes at most and the single cycle
do not change.

## Consequences

- Fewer reviewers: small tests (two profiles to one), small tools outside the
  zones (three to two), small app code outside the zones (four to three,
  without Security/delivery).
- More reviewers: sensitive docs, tools and tests mixed with a sensitive file.
- The same: docs outside the zones, large PRs outside the zones, app code in
  a zone.
- A rename or generated file can inflate the size: more reviewers, never
  fewer. A binary file counts for 0 lines.
- The script of `main` reads the size in the `pull_request` event GitHub gives
  to the job, so [`review-report.yml`](../../.github/workflows/review-report.yml)
  does not change.
- Next PRs of the plan: going up a level after each Blocker and a single
  engine for very small PRs (50 lines or fewer, N1 until then); a profile for
  AI instructions; notes per engine.

## References

- [`docs/pr-validation.md`](../pr-validation.md), "Required reviewers for a PR"
- [`tool/review-matrix.toml`](../../tool/review-matrix.toml),
  [`tool/check_review_report.py`](../../tool/check_review_report.py) and
  [`tool/test_check_review_report.py`](../../tool/test_check_review_report.py)
