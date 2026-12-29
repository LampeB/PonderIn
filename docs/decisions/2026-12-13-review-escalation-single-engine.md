---
status: accepted
date: 2026-12-13
owners: [Thomas]
supersedes: [2026-11-30-codex-and-claude-review.md, 2026-12-09-review-by-changed-files.md, 2026-12-12-review-matrix-levels.md] # partly: both engines on every PR; N1 for PRs of 50 lines or fewer; 0 changed lines counted as small
---

# Decision — more reviewers after a Blocker, a single engine for very small PRs

> **Partly superseded** on 29 December 2026 by the
> [Claude only decision](2026-12-29-claude-only-reviews.md): the required reviewers
> run on Claude only, so level N0 is removed. The escalation stays.

> **Partly superseded** the same day by the
> [AI instructions reviewer decision](2026-12-13-ai-instructions-reviewer.md):
> a fifth profile for PRs that change AI instructions or configuration, so ten
> reviewers at most, and all ten when the matrix or the list of files is
> missing. N0 to N5 do not change for the other PRs.

## Context

Third PR of the dynamic review plan Thomas validated on 12 December, after the
[matrix file and its levels](2026-12-12-review-matrix-levels.md). Two things
were missing. A three-line fix still took a pass on both engines, Codex
included (4 to 7 minutes on Thomas's PC). And a PR kept the same reviewers
even when a pass found a Blocker, the sign of a PR harder than it looked.

In the review tables of PRs 116 to 126, Codex gave 45 Blocker and Important
findings and Claude 4. Claude mostly gives Suggestions, but it is fast and
does not depend on the PC.

## Decision

A **reviewer** is a profile on one engine (Claude or Codex): eight at most.

1. **N0, a level for very small PRs**: 50 changed lines or fewer, outside the
   sensitive zones. Its profiles are those of N1, on one engine: Codex where a
   bug is costly, Claude where a defect is quick to see and fix.

   | Level | Docs | Tests | Tools and CI | App, data, the rest |
   | --- | --- | --- | --- | --- |
   | N0 | pc, Claude only | ct, Codex only | cq, ct, Codex only | pc, cq, ct, Codex only |
   | N1 to N4 | unchanged, both engines | unchanged, both engines | unchanged, both engines | unchanged, both engines |
   | N5 | all four, both engines | all four, both engines | all four, both engines | all four, both engines |

   A mixed PR takes the union: a doc and a test need pc on Claude and ct on
   Codex. A very small PR in a sensitive zone stays at N3.
2. **Escalation.** Each pass that holds a Blocker, from either engine, raises
   the PR for the passes after it, to the next level that adds a reviewer for
   its files, up to N5. Several Blockers in one pass count once. An Important
   finding is fixed but does not raise the PR (Thomas, 12 December).
3. **The check counts the Blockers itself**, in the review table. The steps
   start from the level the final files and size give. The reviewers added
   read `n/a` in the earlier passes, never in the last two. For the session,
   `--required-for` takes `--blocker-passes <n>`.
4. **Safeguards.** The script refuses a matrix where a kind of file loses a
   profile on an engine from one level to the next, or that gives a single
   engine at another level than N0. N5 is set in the script, not in the
   matrix. A PR with 0 changed lines (only binary or renamed files)
   counts as large: the number says nothing about it.

Two clean passes in a row on the head, ten passes at most and the single cycle
do not change, even with a single reviewer.

## Consequences

- Outside the zones, a very small docs PR needs one Claude reviewer; a very
  small test PR, one Codex reviewer.
- With Codex alone, a very small PR waits when the PC is off. The check has no
  exception: merging on Claude instead would be Thomas's decision for that PR.
- Accepted risk: a defect only the other engine would have seen can pass in a
  PR of 50 lines or fewer outside the zones. The count of findings per engine,
  every ten merged PRs, will show it.
- Limits: the check cannot see a Blocker of a pass whose Codex launcher failed
  (written as text under the table), nor at which pass a reviewer should have
  joined. Both stay with the session.
- Next PRs of the plan: a profile for AI instructions, then notes per engine.

## References

- [`docs/pr-validation.md`](../pr-validation.md), "Required reviewers for a PR"
- [`tool/review-matrix.toml`](../../tool/review-matrix.toml),
  [`tool/check_review_report.py`](../../tool/check_review_report.py) and
  [`tool/test_check_review_report.py`](../../tool/test_check_review_report.py)
