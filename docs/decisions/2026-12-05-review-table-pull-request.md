---
status: accepted
date: 2026-12-05
owners: [Thomas]
supersedes: [2026-12-05-review-table-gate.md] # partly: pull_request_target trigger and its consequences
---

# Decision — the review table check runs on `pull_request`

> **Note of 8 December 2026**: `PR / Review report` is now a mandatory check of
> `main`; what it checks is set by the
> [two clean passes decision](2026-12-08-two-clean-passes.md).

## Context

The `PR / Review report` check of the
[review table decision](2026-12-05-review-table-gate.md) ran on
`pull_request_target`. Since 2 December 2026, GitHub blocks this trigger by
default on public repositories
([announcement](https://github.blog/changelog/2026-11-02-pull_request_target-blocked-by-default-december-2)).
Its first run, on PR #93, ended in `startup_failure` without any job. Two
ways: create an Actions rule that allows `pull_request_target` for this
workflow, or move to `pull_request`, which GitHub recommends when the workflow
needs no secret
([docs](https://docs.github.com/en/actions/reference/security/securely-using-pull_request_target)).

## Decision

Thomas's decision of 5 December 2026: the `review-report.yml` workflow runs on
`pull_request` (opening, push, edit of the description, reopening). The job
checks out the current head of the base branch
(`github.event.pull_request.base.ref`, so `main`): the script and its tests
come from `main`, no secret is used, and the token stays read-only. Only the
steps of the workflow file come from the PR.

## Consequences

- A PR can change the file of the workflow that judges it, just as it could
  already add a job with the same name. The countermeasure stays the same: any
  addition or change under `.github/workflows/` is reviewed, and a "Require
  workflows to pass" ruleset on `main` would close this gap.
- A PR that changes the script is judged by the script of `main`; the PR's
  version is tested by `pr-validation.yml`.
- The check also runs on the PR that fixed it: there is no longer a bootstrap
  checked only locally.
- GitHub does not start a `pull_request` workflow on a PR that conflicts with
  `main`: the check only runs once the conflict is resolved.
- A "Re-run" checks out the head of `main` at that moment, which may differ
  from the one of the first run.
- No Actions setting is needed.
- The rest of the review table decision is unchanged. At that date, the check
  was indicative; it has been mandatory on `main` since 8 December (see the
  note at the top).

## References

- [Pull request validation](../pr-validation.md), section "Review table".
- [Review table decision](2026-12-05-review-table-gate.md).
