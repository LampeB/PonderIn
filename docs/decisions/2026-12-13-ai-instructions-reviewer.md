---
status: accepted
date: 2026-12-13
owners: [Thomas]
supersedes: [2026-12-13-review-escalation-single-engine.md] # partly: eight reviewers at most, the four profiles when the matrix or the file list is missing
---

# Decision — a reviewer for AI instructions and configuration

> **Partly superseded** on 29 December 2026 by the
> [Claude only decision](2026-12-29-claude-only-reviews.md): the fifth profile is
> required on Claude only.

## Context

Fourth PR of the dynamic review plan Thomas validated on 12 December, after
the [matrix file and its levels](2026-12-12-review-matrix-levels.md) and the
[escalation](2026-12-13-review-escalation-single-engine.md).

Ponderin is built mostly by AI agents. What they are told (`AGENTS.md`, the
skills, the reviewer profiles, the review rules) decides how every PR is
written and reviewed, but no profile had that as its mission. Such a change
was read by profiles made for product, code, tests and security.

## Decision

1. **A fifth profile, AI instructions/configuration** (short name `ai`, in
   [`.codex/agents/pr-ai-instructions-reviewer.toml`](../../.codex/agents/pr-ai-instructions-reviewer.toml)).
   It looks for an instruction weakened, lost, ambiguous or contradictory, a
   decision of Thomas dropped, a reviewer that could be relaxed, a
   configuration that gives too many rights, and instructions that differ
   between Claude and Codex without a reason.
2. **It is added by path, not by level.** One changed file of the `[ai]` table
   of [`tool/review-matrix.toml`](../../tool/review-matrix.toml) adds it, on
   Claude and on Codex, at every level: `.codex/`, `.claude/`, `.agents/`
   (skills included), any `AGENTS.md` or `CLAUDE.md` (and their override forms
   `AGENTS.override.md` and `CLAUDE.local.md`), `docs/pr-validation.md`
   (it tells the reviewers how to classify a finding), the matrix itself and
   `tool/codex-review.sh` (it writes the Codex prompt). These paths count as a
   sensitive zone, so the PR is at least N3 and keeps both engines. For
   `.codex/`, the script and the launcher require the profile whatever the
   matrix says, as they already do for Security/delivery.
3. **The other PRs do not change.** They need the same reviewers as before, and
   N5, the top of the escalation, stays the four general profiles on both
   engines.
4. **In doubt, all ten reviewers.** Without the list of files, or with a
   missing or wrong matrix, the five profiles are required on both engines.
   The matrix cannot give the fifth profile to a kind of file, and a matrix
   without its `[ai]` table is refused.

Like the others, the profile is read from `main`. The PR that brings it is
reviewed by the four earlier profiles, with the script and launcher of before.

## Consequences

- A PR that changes `AGENTS.md` alone needs six reviewers instead of four; one
  that changes a skill or a reviewer profile, ten instead of eight.
- The tests of the review table script join the sensitive zones: the check
  runs them from `main`, so a broken one would block every PR.
- `tool/check_review_report.py` is not on the list: it is code, read by the
  four general profiles.
- The other names under which Windows opens the three folders (`.codex.`,
  `CODEX~1`) count as the folder, in the script as in the launcher.
- A list of files that exists but cannot be read now counts as missing.
- Limit: the warning of
  [`review-report.yml`](../../.github/workflows/review-report.yml) for an
  incomplete list of files still says "all four profiles". The check itself
  asks for the five.
- Next PR of the plan: notes per engine in the profiles.

## References

- [`docs/pr-validation.md`](../pr-validation.md), "Required reviewers for a PR"
- [`tool/check_review_report.py`](../../tool/check_review_report.py) and
  [`tool/test_check_review_report.py`](../../tool/test_check_review_report.py)
- [`tool/codex-review.sh`](../../tool/codex-review.sh) and
  [`tool/test_codex_review.py`](../../tool/test_codex_review.py)
