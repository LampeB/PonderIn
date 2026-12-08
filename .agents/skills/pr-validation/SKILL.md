---
name: pr-validation
description: Run or coordinate Ponderin pull-request validation when a branch is ready for review, including deterministic checks and four independent read-only review profiles run on Claude and on Codex (eight verdicts per pass) before GitHub. Do not use for ordinary implementation before a reviewable diff exists.
---

# Pull-request validation

Read [the validation specification](../../../docs/pr-validation.md) before
starting. It is the source of truth for reviewer types, finding severities and
the convergence rule.

PR #2, the baseline integration, was merged under the 28 November exception in
[the decision](../../../docs/decisions/2026-11-28-main-integration-exception.md);
its attestation was retired with the approval bot. All PRs now use the normal
protocol below. General audits produce separate work items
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
**pass** is eight verdicts on one head SHA, launched
in parallel: the four profiles on Codex, then the same four on Claude as fresh read-only sub-agents of
your own session, each given the profile's `developer_instructions` read from
the base commit without rewording. Do not spawn a separate `claude` process from
a shell.

Requirement on the orchestrator: the Claude half needs a session that can spawn
Claude sub-agents (Claude Code). A Codex session cannot: it hands the Claude half
to a Claude session. A Claude session in the cloud runs the Codex half on Thomas's PC through a
Remote Control session on `E:\Projects`, already approved (procedure in
"Codex depuis le PC de Thomas" of the specification), always with the
launcher of `origin/main`
(`MSYS_NO_PATHCONV=1 git show origin/main:tool/codex-review.sh | bash -s -- wt-<name> <sha>`,
with a new worktree per pass; only the PR that brings the launcher, before it
is on main, runs the version of the commit it reviews),
never the one of the PR; each reviewer gets its own copy of the commit and
reads it in a read-only sandbox with no network, running nothing from the
repository (no Flutter: CI runs the tests). A Codex pass whose launcher did not exit 0 does not count; run it again
in full, never profile by profile, in new folders (`-r<k>`); one Codex pass at
a time on the PC (the launcher holds a lock). A Bloquant or an
Important in a report it did write still stands: fix it in a new commit. Never write
"Codex non lancé" without trying; if Codex really cannot run, the PR does not
merge and Thomas decides
([decision of 8 December](../../../docs/decisions/2026-12-08-two-clean-passes.md)).
Never fabricate a report or count one engine twice.

Numbering: pass `k` records iteration `2k-1` for the Codex reports and `2k` for
the Claude reports, identical for the four profiles, and numbers continue across
commits within the cycle (at most 20 iterations, so 10 passes). An older pass
without Codex (before 8 December, or since then an intermediate pass where the
Codex launcher failed) still consumed both numbers. Record the
engine of each verdict in the PR report. GitHub only checks the review table,
not that the reviews ran, so do not skip any half you can run.

## Review round

For one fixed head commit, start one fresh, read-only instance of each project
reviewer on each engine (see above):

- `pr_product_contract_reviewer`
- `pr_code_quality_reviewer`
- `pr_correctness_tests_reviewer`
- `pr_security_delivery_reviewer`

Collect all verdicts of the pass before changing code. Preserve the required finding type:
`Bloquant`, `Important` or `Suggestion`. Deduplicate equivalent findings but
never silently downgrade a Bloquant or Important.

Keep reviewers free to follow unexpected evidence within their broad roles.
Attention points are non-exhaustive and may evolve between rounds. Ask for a
short account of examined areas and limits, not a checklist that implies an
exhaustive review. Freeze instructions during each pass.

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
commit, then begin a new pass. If all verdicts of the pass are clean, do not change
code: run a second full pass (eight new verdicts) on the same SHA. Convergence
needs two clean passes in a row. A Bloquant or Important on the final commit
is fixed in a new commit; never run the reviewers again on the same commit
until two passes come back clean, unless Thomas opens a new cycle. Count at most twenty iterations (ten passes) per
reviewer in one explicitly numbered cycle. Stop without convergence and ask
for a human decision before starting another cycle. Keep earlier cycles and
their findings visible; do not silently renumber them. A final clean result
requires two clean passes in a row, in the same cycle and on the same head SHA,
each with the eight verdicts (four Claude, four Codex): one clean pass is not
enough, and the second pass reads the same commit afresh. Each new cycle needs
Thomas's explicit authorization for that PR: he adds the label
`review-cycle-<k>` to the PR himself, and `PR / Review report` refuses a cycle
without it (a thread never adds that label). (History: on 28 November 2026 the
user authorized cycle 2 for the catch-up PR 2 only; it authorizes nothing else.)

## Review before GitHub, then merge on CI

Since 1 December 2026 (see
[the decision](../../../docs/decisions/2026-12-01-review-before-github.md)),
the review loop runs in the session that prepares the PR, before merge.
GitHub enforces CI: the required checks, an up-to-date branch, signed commits
and resolved conversations. Since 5 December the `PR / Review report` check
reads the review table and is a required check of `main`; confirm it is
green yourself before enabling auto-merge. There is no convergence status to publish, no
approval bot and no light path.

Every PR body carries the review table of
[docs/pr-validation.md](../../../docs/pr-validation.md#tableau-de-revue): one
row per profile and engine (`Produit/contrat (Claude)` ...), one column per pass
titled `P<n> (<commit>)` with the full 40-character commit id, one `X,Y,Z` cell per report (Bloquants, Importants,
other comments). The eight rows are always there. `-` marks an older pass
where Codex did not run (before 8 December, or since then an intermediate pass
where the launcher failed: the PR says why and lists in text the Bloquants and
Importants of the Codex reports rendered, which stay acquired), for all four
Codex rows of that column at once;
Claude rows are always filled. The check fails unless the last two columns
are consecutive passes of one cycle, both name the PR head and hold only
`0,0,Z`, Codex included (no `-`), and no earlier column of the cycle on the
head SHA holds a Bloquant or an Important. The table opens the body: only blank lines and
comments alone on their line (the `<!-- -->` attribution; the
"_Requested by_" line goes after the table) may come before it, each of its
lines starts with `|` in column 0, it holds no HTML and a blank line follows
it; no other line of the body may hold "Relecteur" and `|`. A re-run reads the old
description: edit the description to re-check a fixed table.
Update the table after every pass, the last one included. Also write the
head and base SHA, earlier Bloquants and Importants with their fix and the
Suggestions kept for a human decision. Then
enable auto-merge once `PR / Review report` is green. A new commit always restarts the loop: disable auto-merge
before pushing any commit, including an update from `main`, and re-enable it
only after convergence on the new head. Never reuse
verdicts from a prior SHA or count interrupted runs.
