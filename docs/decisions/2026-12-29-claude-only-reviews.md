---
status: accepted
date: 2026-12-29
owners: [Thomas]
supersedes:
  - 2026-11-28-review-corrections-and-cycles.md # partly: one cycle of ten passes
  - 2026-11-30-codex-and-claude-review.md # partly: the Codex half is no longer required
  - 2026-12-08-two-clean-passes.md # partly: the Codex verdicts and the ten passes; two clean passes in a row stay
  - 2026-12-09-review-by-changed-files.md # partly: both engines, one cycle of ten passes
  - 2026-12-12-review-matrix-levels.md # partly: both engines
  - 2026-12-12-codex-review-of-codex-changes.md # partly: Codex reads such a PR only when Thomas asks
  - 2026-12-13-review-escalation-single-engine.md # partly: level N0 and its single engine; the escalation stays
  - 2026-12-13-ai-instructions-reviewer.md # partly: both engines
  - 2026-12-13-notes-for-one-engine.md # partly: the regular comparison of the two engines
---

# Decision — Claude alone is required, Codex becomes an option

## Context

Since 30 November, a PR could merge only with the verdicts of Claude and of
Codex. Codex runs on Thomas's PC, with the quota of his account. On 28 and
29 December, that quota stopped the reviews several times: 218 of the
399 minutes of PR 184 were spent waiting for it, and PR 185 would have waited
over four hours more. On 29 December, more than 70 % of the weekly quota was
used one day after its reset, so waits of several days were coming.

The PR loop also had a limit of ten passes: PR 184 reached it and was closed,
then done again in a shorter form.

## Decision

1. **Only the Claude reviewers are required.** The profiles a PR needs do not
   change: files, size, sensitive zones, Blockers of earlier passes, AI
   instructions. Level N0 (50 changed lines or fewer) only chose an engine; it
   gave the same profiles as N1, so it is removed.
2. **Two clean passes in a row on the head commit stay**: a first full pass,
   then a second one that verifies it, each with every required reviewer.
3. **No limit of ten passes.** If the fifth pass, or any later one, is not
   clean, the session stops, tells Thomas and he decides. The check does not count this.
4. **Codex is an option**, on a sensitive PR, only when Thomas asks. Its rows in
   the review table are optional, can miss any pass, and their findings count
   like the others. The session holds the PR until they are handled.

## Consequences

- A PR no longer depends on Thomas's PC nor on the Codex quota.
- Accepted risk: Codex reported most of the blocking findings
  ([AI review, measured](../ai-review-measured.md)): some defects only it would
  have seen can now reach `main`. CI, the two clean passes and the optional
  Codex review limit this risk without removing it.
- The launcher, its tests and the `codex_notes` stay, for the optional review.
- The matrix moves to version 5 (no `engines`, no very small size). The check
  runs the script of `main`: the PR of this decision is still checked with the
  old rule, so Thomas merges it by hand, over a red `PR / Review report`.

## References

- [Pull request validation](../pr-validation.md#claude-review)
- [`tool/review-matrix.toml`](../../tool/review-matrix.toml),
  [`tool/check_review_report.py`](../../tool/check_review_report.py) and
  [`tool/test_check_review_report.py`](../../tool/test_check_review_report.py)
