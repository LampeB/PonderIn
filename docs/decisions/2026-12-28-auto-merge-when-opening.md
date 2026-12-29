---
status: accepted
date: 2026-12-28
owners: [Thomas]
supersedes:
  - 2026-12-01-review-before-github.md # partly: when the PR opens, when auto-merge is enabled and disabled
  - 2026-12-05-review-table-gate.md # partly: the table is a condition of the merge, not of the opening
---

# Decision — auto-merge enabled when the PR opens, signed commits checked first

## Context

The time reports of the PRs show two avoidable waits around the merge:

- on PRs 130 to 145, 46 % of the validation time was lost because the session
  did not wake up after CI turned green, mostly on PRs 137 and 142. Auto-merge
  was allowed on the repository and written in the specification, to be
  enabled at the end, but the last nine PRs (175 to 183) were all merged by
  hand;
- on PR 183, `main` refused the merge because the commits, made on Thomas's
  PC, were not signed. Nothing had said so before. The new signed commit
  restarted the reviews and CI: 26 minutes.

On 28 December Thomas validated a plan in three steps; this is the first one.
The two others (levels of review, Codex in parallel) change the review rules
and come in later PRs.

## Decision

1. **The session enables auto-merge when it opens the PR**, not at the end.
   The PR opens before pass 1: "before GitHub" (1 December) and "no PR goes
   out" (5 December) now mean before the merge.
   The required `PR / Review report` check keeps the PR closed to merging
   until two clean passes in a row on the head. Auto-merge stays enabled when
   a commit is pushed.
2. **Exception**: a PR that changes anything under `.github/workflows/` (the
   steps of `PR / Review report` come from the PR,
   [decision of 5 December](2026-12-05-review-table-pull-request.md)), or that
   touches a path of a workflow whose checks are not required (auto-merge would
   not wait for them; the specification lists these workflows). There,
   auto-merge is enabled once the two clean passes and the report are in the
   PR, the run of each of these workflows that the PR needs is present and
   green, and no other check is red or pending. It is disabled before pushing a
   commit to such a PR, or one that turns a PR into one.
3. **Signed commits are checked as soon as the PR opens**, by the session
   before pass 1 and by the `PR / Signed commits` job on every push.

## Consequences

- Outside the exception, and unless `main` has moved, nobody has to be
  awake for the merge once the review table is filled. The
  session still does its closing work (time report, folders) when it wakes up.
- To hold a PR, the session must disable auto-merge.
- The merge is made in the name of the account that enabled auto-merge. No
  workflow receives the right to merge.
- `PR / Signed commits` is not added to the required checks: the protection of
  `main` already refuses unsigned commits.
- An app PR still needs the session after the offline E2E, about 20 minutes.
  Making these checks required would remove that wait; it changes the
  protection of `main` and the path filters of these workflows (a required
  check that never starts blocks the PR), so Thomas decides.

## References

- [Pull request validation](../pr-validation.md#auto-merge)
- [Review before GitHub](2026-12-01-review-before-github.md)
- `tool/check_signed_commits.py`, `tool/test_check_signed_commits.py`
