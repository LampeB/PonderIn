---
name: pr-validation
description: Run or coordinate PonderIn pull-request validation when a branch is ready for review, including deterministic checks and the independent read-only reviewers the PR requires by its changed files, size and sensitive zones (up to five profiles, on Claude; Codex only when Thomas asks), before the merge. Do not use for ordinary implementation before a reviewable diff exists.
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

Run `tool/check-pr-policy.ps1 -BaseRef <base>` before the first push of the
branch, and again before review. The GitHub PR
workflow also runs formatting on changed first-party Dart files, Flutter
analysis, tests with coverage, dependency review, secret scanning and workflow
linting. Do not claim the PR is ready when a mandatory check is red.

Right after opening the PR to `main`, before pass 1, apply two sections of the
specification:

1. "Signed commits": run `python3 tool/check_signed_commits.py <PR number>` and
   fix a red result before the reviews;
2. "Auto-merge": enable it now, or later if the PR is one of the exceptions
   listed there.

## Claude review (required)

Every PR under the general protocol is reviewed by Claude
([decision of 29 December 2026](../../../docs/decisions/2026-12-29-claude-only-reviews.md),
see "Claude review" in [the specification](../../../docs/pr-validation.md)). A
**pass** is one verdict per required reviewer (a profile) on one head SHA, all
launched together as fresh read-only sub-agents of your own session, with the
**Sonnet** model (decision of 9 December; your own session keeps its model).
For a PR that changes `.codex/`, also give them the request of "Claude review"
in the specification. Give each one the profile's `developer_instructions`, then its `claude_notes`
(never its `codex_notes`), both read on the tip of `origin/main` without
rewording (see "Notes for one engine" in the specification for the command).

**Codex is an option, never required.** Run it only when Thomas asks for it on
a sensitive PR, as described in "Optional Codex review" and "Codex from
Thomas's PC" of the specification: launcher of `origin/main`, never the one of
the PR, through a Remote Control session on `E:\Projects`. Disable
auto-merge before you start it, since the check does not wait for Codex, and
enable it again once its findings are handled or it cannot run. Never wait for it
otherwise. A Blocker or an Important finding it reports counts like any other.

**Required reviewers** (decisions of 9, 12, 13 and 29 December, see "Required
reviewers for a PR" in the specification): they follow the changed files, the
size of the PR, the sensitive zones it touches and the passes that held a
Blocker. Before P1, list the changed files
(`git diff --name-only origin/main...HEAD`, plus the old names of renamed
files), count the lines added plus deleted (command in the specification) and
run `python3 tool/check_review_report.py --required-for <list> --lines <n>`;
it prints the rows the check will require, and the level of the PR on stderr.
Launch exactly those reviewers. Re-check after
each commit, with `--blocker-passes <n>` (the passes so far that hold a
Blocker): each of them raises the PR to the next level that adds a reviewer,
and a new kind of file, a sensitive zone or more than 300 changed lines can
add one too. The cells of an added reviewer in earlier passes read `n/a`.
If the PR shrinks, keep the reviewers already in its table.

**Short reports** (decision of 9 December): ask every reviewer for the verdict
format of the specification, kept short: Blocker and Important findings in full, one
line per Suggestion, one line each for examined areas and limits, no summary
of the diff. Do not spawn a separate `claude` process from a shell.

Requirement on the orchestrator: the review needs a session that can spawn
Claude sub-agents (Claude Code). A Codex session cannot: it hands the review to
a Claude session. Never fabricate a report. GitHub only checks the review
table, not that the reviews ran.

Passes are numbered P1, P2, P3... across the commits of the PR, without
restarting and without a maximum.

## Review round

For one fixed head commit, start one fresh, read-only instance of each
required reviewer, among these profiles:

- `pr_product_contract_reviewer`
- `pr_code_quality_reviewer`
- `pr_correctness_tests_reviewer`
- `pr_security_delivery_reviewer`
- `pr_ai_instructions_reviewer`, for a PR that changes what AI agents are told
  or allowed to do (`[ai]` list of `tool/review-matrix.toml`)

Collect all verdicts of the pass before changing code. Preserve the required finding type:
`Blocker`, `Important` or `Suggestion`. Deduplicate equivalent findings but
never silently downgrade a Blocker or Important finding.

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

Correct all Blocker and Important findings together, make one new
commit, then begin a new pass. If all verdicts of the pass are clean, do not change
code: run a second full pass (new verdicts, same reviewers) on the same SHA. Convergence
needs two clean passes in a row. A Blocker or Important finding on the final commit
is fixed in a new commit; never run the reviewers again on the same commit
until two passes come back clean. There is no maximum number of passes, but if
the fifth pass, or any later one, is not clean, stop, tell Thomas what keeps
coming back and let him decide. Keep every pass and its findings visible; never renumber them. A
final clean result requires two clean passes in a row on the same head SHA,
each with the verdicts of every required reviewer: one clean pass is not
enough, and the second pass reads the same commit afresh.

## Review before the merge, then merge on CI

Since 1 December 2026 (see
[the decision](../../../docs/decisions/2026-12-01-review-before-github.md)),
the review loop runs in the session that prepares the PR, before merge.
GitHub enforces CI: the required checks, an up-to-date branch, signed commits
and resolved conversations. Since 5 December the `PR / Review report` check
reads the review table and is a required check of `main`: auto-merge
cannot merge before it is green. There is no convergence status to publish, no
approval bot and no light path.

Every PR body carries the review table of
[docs/pr-validation.md](../../../docs/pr-validation.md#review-table): one
row per profile (`Product/contract (Claude)` ...), one column per pass
titled `P<n> (<commit>)` with the full 40-character commit id, one `X,Y,Z` cell per report (Blockers, Important findings,
other comments). The rows of the required reviewers are always there; a row
of a reviewer not required, or a `(Codex)` row, is allowed and checked the same
way. `-` is allowed only in a `(Codex)` row, for a pass Codex did not read; a
Claude row is always filled. The check fails unless the last two columns
are consecutive passes, both name the PR head and hold only
`0,0,Z` in every row of the table (or `-` in a `(Codex)` row), and no earlier column on the
head SHA holds a Blocker or an Important finding. The table opens the body: only blank lines and
comments alone on their line (the `<!-- -->` attribution; the
"_Requested by_" line goes after the table) may come before it, each of its
lines starts with `|` in column 0, it holds no HTML and a blank line follows
it; no other line of the body may hold "Reviewer" and `|`. A re-run reads the old
description: edit the description to re-check a fixed table.
Update the table after every pass, the last one included. Also write the
head and base SHA, earlier Blocker and Important findings with their fix and the
Suggestions kept for a human decision, before the last edit of the table or with
it: with auto-merge enabled, GitHub may merge within seconds. A new commit,
including an update from `main`, always restarts the loop; "Auto-merge" in the
specification says when to disable it first and how to hold a PR. Never reuse
verdicts from a prior SHA or count interrupted runs.
