---
status: accepted
date: 2026-12-05
owners: [Thomas]
supersedes: [2026-12-01-review-before-github.md] # partly: report not checked by a machine, list of required checks
---

# Decision — a review table checked by CI on every PR

> **Partly superseded** on 8 December 2026 by the
> [two clean passes decision](2026-12-08-two-clean-passes.md): two clean
> passes in a row on the head, eight verdicts each, checked by the script.
> `PR / Review report` is now a mandatory check of `main`. Since 9 December, a
> PR has only one cycle: a second `P1` (back to `P1`) is refused by the check.

> **Partly superseded** on 5 December 2026 by the
> [`pull_request` decision](2026-12-05-review-table-pull-request.md): the check
> runs on `pull_request`, a PR can change the workflow that judges it, and the
> check also runs on its own PR.

> **Partly superseded** on 28 December 2026 by
> [auto-merge enabled when the PR opens](2026-12-28-auto-merge-when-opening.md):
> the PR opens before pass 1, and the table is a condition of the merge.

## Context

Since [1 December](2026-12-01-review-before-github.md), the loop of the four
reviewers happens before GitHub and GitHub only checks CI. Nothing therefore
prevents a merge without review. On 5 December, a reading of the last 40
merged PRs shows that more than a third have no verdict recorded in their
description, including PRs that change a behaviour.

## Decision

Thomas's decision of 5 December 2026: **no PR goes out without a filled-in
review table showing that it can be merged**, and CI checks it.

- The table is in the PR description: one row per reviewer (and per engine),
  one column per pass, one `X,Y,Z` cell per report, where X is the number of
  Bloquants (blocking), Y the number of Importants and Z the number of
  non-blocking comments (Suggestions).
- The `PR / Review report` check (workflow `review-report.yml`, script
  `tool/check_review_report.py`) fails if the table is missing or malformed,
  if the last column does not carry the SHA of the PR head, or if it contains
  a Bloquant or an Important.
- No exemption, small PRs included.

Shaping of the instruction "one row per reviewer, one column per iteration":
each engine has its own rows, and the column of a pass `P<k>` groups
iterations `2k-1` (Codex) and `2k` (Claude) of the existing numbering. Codex
may not be run on a pass (`-` on its four rows), as "Codex and Claude review"
already allows; the four Claude rows are always filled in. Thomas confirmed
this shape (one column per pass) on 5 December 2026. The check does not
verify that a new cycle (back to `P1`) was authorised: this is an accepted
risk, the PR having to say so in plain text.

## Consequences

- Any new commit, an update from `main` included, makes the check fail until a
  new pass is recorded on the new head.
- The check does not prove that the agents ran: it checks that the report
  exists, is up to date and allows the merge.
- The workflow runs on `pull_request_target` with the code of `main`: a PR
  cannot change the script or the workflow that judge it. The PR that
  introduces this check is therefore not checked by it; its table is checked
  locally with the same script.
- A PR can however add a workflow with a job of the same name; any addition or
  change under `.github/workflows/` must therefore be reviewed. A "Require
  workflows to pass" ruleset on `main` would close this gap.
- Thomas adds `PR / Review report` to the mandatory checks of `main` once the
  workflow is merged. Until then, the check is only indicative.

## References

- [Pull request validation](../pr-validation.md), section "Review table".
- [`tool/check_review_report.py`](../../tool/check_review_report.py) and its
  tests [`tool/test_check_review_report.py`](../../tool/test_check_review_report.py).
