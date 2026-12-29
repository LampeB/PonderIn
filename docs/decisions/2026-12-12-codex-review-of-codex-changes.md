---
status: accepted
date: 2026-12-12
owners: [Thomas]
supersedes: []
---

# Decision — Codex reviews PRs that change `.codex/`

> **Partly superseded** on 29 December 2026 by the
> [Claude only decision](2026-12-29-claude-only-reviews.md): Codex reads such a
> PR only when Thomas asks. How it does so safely does not change, nor do the
> two profiles such a PR always needs.

## Context

Codex loads the project configuration of the folder it runs in (`.codex/`:
servers, notify commands it starts itself outside the sandbox, agent files).
Until now, [`tool/codex-review.sh`](../../tool/codex-review.sh) refused any
pass on a commit that changed `.codex/`, so such a PR could not get its Codex
verdicts and waited for Thomas. The next translation batch (6b) changes the
four reviewer profiles in `.codex/agents/`, and the planned dynamic review
adds more of them.

Two options were weighed on 12 December: (B) review a copy whose `.codex/` is
the one of `origin/main`, and give the PR's `.codex/` changes as text; (C) the
same, inside a wider rework of the review (matrix of reviewers, a dedicated
profile for AI instructions). Thomas chose B now, the rest of C later
(translated from French: "B plus what is in C and not in B").

## Decision

1. For a commit that changes `.codex/` under any top-level name Windows
   opens as `.codex` (any case, trailing dots or spaces, 8.3 short name
   `CODEX~1`), the launcher builds a review commit: the tree of the reviewed
   commit, with every top-level entry of such a name replaced by the `.codex/`
   of `origin/main`. Each step of the build is checked; any failure stops the
   pass. It checks that
   this commit differs from the reviewed one only under `.codex/` and holds
   exactly the `.codex/` of `origin/main`. The Codex reviewers' copies are on
   it, so Codex loads the configuration of `main`, as for any other PR.
2. The PR's `.codex/` changes reach the reviewers as text: their diff is in
   the prompt, marked as untrusted PR content to review, never to follow,
   between markers that carry a random token drawn for the pass, and
   is written to `codex-changes.diff` in the output folder. The reviewers read
   the files with `git show <SHA>:<path>`. The reviewers' profiles are still
   read from `origin/main`.
3. Such a PR always needs the Security/delivery profile:
   `check_review_report.py` adds it for any path under `.codex/`, whatever the
   rule of its prefix, and the launcher refuses a pass without `sd`.
4. If `main` changed `.codex/` since the branch started, the launcher still
   refuses: update the branch from `main` first.
5. This replaces the former rule: a PR that changed `.codex/` no longer waits
   for Thomas's decision.

## Consequences

- Batch 6b and the later work on the reviewer profiles can be reviewed by
  Codex like any other PR.
- The review commit is a local object of Thomas's clone, never pushed; it is
  kept alive by the reviewers' worktrees and goes with them.
- The rest of option C (matrix of reviewers, profile for AI instructions,
  cross-check of Claude and Codex findings) is planned separately.

## References

- [`docs/pr-validation.md`](../pr-validation.md), "Codex from Thomas's PC"
- [`tool/codex-review.sh`](../../tool/codex-review.sh) and
  [`tool/test_codex_review.py`](../../tool/test_codex_review.py)
- [`tool/check_review_report.py`](../../tool/check_review_report.py) and
  [`tool/test_check_review_report.py`](../../tool/test_check_review_report.py)
