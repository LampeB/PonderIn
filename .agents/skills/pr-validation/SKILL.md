---
name: pr-validation
description: Run or coordinate Ponderin pull-request validation when a branch is ready for review, including deterministic checks and four independent read-only reviews. Do not use for ordinary implementation before a reviewable diff exists.
---

# Pull-request validation

Read [the validation specification](../../../docs/pr-validation.md) before
starting. It is the source of truth for reviewer types, finding severities and
the convergence rule.

For the sole PR #2 baseline integration, the user's 28 November exception in
[the decision](../../../docs/decisions/2026-11-28-main-integration-exception.md)
closes cycle 2 after pass 10 without convergence. Follow its separate
integration-v1 attestation and unchanged CI/approval/protection gates; do not
start more integration review rounds or fabricate clean reports. All other
PRs use the normal protocol below. General audits produce separate work items
and focused correction PRs.

## Deterministic gate

Run `tool/check-pr-policy.ps1 -BaseRef <base>` before review. The GitHub PR
workflow also runs formatting on changed first-party Dart files, Flutter
analysis, tests with coverage, dependency review, secret scanning and workflow
linting. Do not claim the PR is ready when a mandatory check is red.

## Codex and Claude review (required, request the Claude half explicitly)

Every PR under the general protocol is reviewed by both Codex and Claude
(decision of 30 November 2026, see the "Revue Codex et Claude" section of
[the specification](../../../docs/pr-validation.md) and its
[decision](../../../docs/decisions/2026-11-30-codex-and-claude-review.md)). A
**pass** is eight verdicts on one head SHA, launched in parallel: the four
profiles on Codex, then the same four on Claude as fresh read-only sub-agents of
your own session, each given the profile's `developer_instructions` read from
the base commit without rewording. Do not spawn a separate `claude` process from
a shell.

Requirement on the orchestrator: the Claude half needs a session that can spawn
Claude sub-agents (Claude Code). A Codex session cannot: it hands the Claude half
to a Claude session or leaves the status `pending`, and never fabricates a report
or counts Codex twice.

Numbering: pass `k` records iteration `2k-1` for the Codex reports and `2k` for
the Claude reports, identical for the four profiles, and numbers continue across
commits within the cycle (at most 20 iterations, so 10 passes). The evidence JSON
accepts no `engine` field: put `codex/` or `claude/` at the start of the
`instance_id` and `[codex]` or `[claude]` on the first line of `report_text`. The
bot checks eight reports, not the engine behind them, so nothing enforces the
Claude half mechanically: do not skip it.

## Review round

For one fixed head commit, start one fresh, read-only instance of each project
reviewer on each engine (see above):

- `pr_product_contract_reviewer`
- `pr_code_quality_reviewer`
- `pr_correctness_tests_reviewer`
- `pr_security_delivery_reviewer`

Collect all eight verdicts before changing code. Preserve the required finding type:
`Bloquant`, `Important` or `Suggestion`. Deduplicate equivalent findings but
never silently downgrade a Bloquant or Important.

Keep reviewers free to follow unexpected evidence within their broad roles.
Attention points are non-exhaustive and may evolve between rounds. Ask for a
short account of examined areas and limits, not a checklist that implies an
exhaustive review. Freeze instructions during each eight-verdict pass.

## Correction batch

Assign stable finding IDs and explicit file ownership, then use the
[finding corrector profile](../../../.codex/agents/pr-finding-corrector.toml).
Give correctors the consolidated reports and affected contracts. Require them
to identify the underlying invariant, search sibling cases and shared callers,
and check the effects of their fix before returning the batch. Keep this
investigation proportional to the concrete risk; it does not authorize new
product decisions or unrelated rewrites. Preserve findings, related cases,
fixes, actual validation and remaining limits in the review ledger.

Correct all Bloquants and Importants together, from either engine, make one new
commit, then begin a new pass. If all eight verdicts are clean, do not change
code: the pass has converged. Count at most twenty iterations (ten passes) per
reviewer in one explicitly numbered cycle. Stop without convergence and ask
for a human decision before starting another cycle. Keep earlier cycles and
their findings visible; do not silently renumber them. A final clean result
requires, in the same cycle and on the same SHA, a clean Codex verdict and a
clean Claude verdict from each of the four profiles. The user authorized cycle 2
on 28 November 2026.

## Required convergence status

Publish `PR / Independent agent reviews` on the current PR head SHA using
GitHub commit statuses. Keep it pending until all eight verdicts (four profiles,
Codex and Claude) are clean on that exact SHA. A new commit always starts
pending; never reuse verdicts from a prior SHA or count interrupted runs.
Record the four profiles, iteration counts and final verdicts in the PR body.
Record the cycle as well: version-2 evidence binds its `review_cycle` to each
report's `cycle`, and iterations remain 1–20 within that cycle. Only then
publish success. GitHub requires the CI checks and the convergence status.
The merge procedure also requires an automated approval for the current SHA
and evidence digest. The validated-PR GitHub Actions bot may issue that approval
only after checking the owner-attested convergence evidence and required CI
for the exact current SHA. It performs no extra Copilot code review.
