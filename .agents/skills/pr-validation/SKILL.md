---
name: pr-validation
description: Run or coordinate PonderIn pull-request validation when a branch is ready for review, including deterministic checks and the independent read-only reviewers the PR requires by its changed files, size and sensitive zones (up to five profiles, on Claude and on Codex; a single engine can be enough for a very small PR outside the sensitive zones), once the PR is open and before the merge. Do not use for ordinary implementation before a reviewable diff exists.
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

Right after opening the PR to `main`, before pass 1 (see "Signed commits" and
"Auto-merge" in the specification):

1. run `python3 tool/check_signed_commits.py <PR number>`; if it
   is red, follow the specification for the reasons it prints, now, since a new
   commit restarts the reviews. After a replacement, put the local branch on the
   signed commit: `git rev-parse HEAD` must give the head of the PR;
2. enable auto-merge, `gh pr merge <PR number> --auto --squash`. Two kinds of
   PR wait: one that changes anything under `.github/workflows/` (enable it
   only after two clean passes on the head, once the table and the report of
   that head are in the PR body), and one that runs a workflow whose
   checks are not required, today `golden.yml` when the PR touches a path it
   lists, `e2e.yml`, `e2e-offline.yml`, `speech-model.yml` (only once the whole run of each,
   started by the PR and not by hand, is green on the head, all its jobs
   included, such as `suites` in `e2e.yml`). A PR of
   both kinds waits for both. Disable it before pushing
   a commit to such a PR, or one that turns a PR into such a PR.

## Codex and Claude review (required, request the Claude half explicitly)

Every PR under the general protocol is reviewed by both Codex and Claude
(decision of 30 November 2026, see the "Codex and Claude review" section of
[the specification](../../../docs/pr-validation.md) and its
[decision](../../../docs/decisions/2026-11-30-codex-and-claude-review.md)),
except a very small PR outside the sensitive zones, which can need a single
engine ([decision of 13 December](../../../docs/decisions/2026-12-13-review-escalation-single-engine.md)). A
**pass** is one verdict per required reviewer (a profile on one engine) on one
head SHA, all launched together: the profiles required on Codex (the launcher
starts them 5 seconds apart) and, in parallel, those required on Claude as fresh
read-only sub-agents of your own session, launched with the **Sonnet** model
(decision of 9 December; your own session keeps its model), each given the
profile's `developer_instructions`, then its `claude_notes` (never its
`codex_notes`), both read on the tip of `origin/main` without rewording (see
"Notes for one engine" in the specification for the command).

**Required reviewers** (decisions of 9, 12 and 13 December, see "Required
reviewers for a PR" in the specification): they follow the changed files, the
size of the PR, the sensitive zones it touches and the passes that held a
Blocker. Before P1, list the changed files
(`git diff --name-only origin/main...HEAD`, plus the old names of renamed
files), count the lines added plus deleted (command in the specification) and
run `python3 tool/check_review_report.py --required-for <list> --lines <n>`;
it prints the rows the check will require, and the level of the PR on stderr.
Launch exactly those reviewers, and pass the output of the same command with
`--short` (the Codex profiles, `pc,cq,ct,sd,ai`) as the third argument of the
Codex launcher; if it prints nothing, do not start the launcher. Re-check after
each commit, with `--blocker-passes <n>` (the passes so far that hold a
Blocker): each of them raises the PR to the next level that adds a reviewer,
and a new kind of file, a sensitive zone or more than 50 or 300 changed lines
can add one too. The cells of an added reviewer in earlier passes read `n/a`.
If the PR shrinks, keep the reviewers already in its table.

**Short reports** (decision of 9 December): ask every reviewer for the verdict
format of the specification, kept short: Blocker and Important findings in full, one
line per Suggestion, one line each for examined areas and limits, no summary
of the diff. The Remote Control session returns only, per profile, the
`X,Y,Z` count, the verdict and the text of each Blocker and Important finding. Do not spawn a separate `claude` process from
a shell.

Requirement on the orchestrator: the Claude half needs a session that can spawn
Claude sub-agents (Claude Code). A Codex session cannot: it hands the Claude half
to a Claude session. A Claude session in the cloud runs the Codex half on Thomas's PC through a
Remote Control session on `E:\Projects`, already approved (procedure in
"Codex from Thomas's PC" of the specification), always with the
launcher of `origin/main`
(`MSYS_NO_PATHCONV=1 git show origin/main:tool/codex-review.sh | bash -s -- wt-<name> <sha> <profiles>`,
with a new worktree per pass), never the one of the PR, even when the PR
changes the launcher (what the new version would add goes in the pass
instructions by hand until the merge); each reviewer gets its own copy of the commit and
reads it in a read-only sandbox with no network, running nothing from the
repository (no Flutter: CI runs the tests). A Codex pass whose launcher did not exit 0 does not count; run it again
in full, never profile by profile, in new folders (`-r<k>`); one Codex pass at
a time on the PC (the launcher holds a lock). A Blocker or an
Important finding in a report it did write still stands: fix it in a new commit. Never write
"Codex not run" without trying; if a required Codex half really cannot run,
the PR does not merge and Thomas decides
([decision of 8 December](../../../docs/decisions/2026-12-08-two-clean-passes.md)).
Never fabricate a report or count one engine twice.

Numbering: pass `k` records iteration `2k-1` for the Codex reports and `2k` for
the Claude reports, identical for all profiles of the pass, and numbers continue across
commits within the PR (at most 20 iterations, so 10 passes, P1 to P10: one
cycle per PR). An older pass
without Codex (before 8 December, or since then an intermediate pass where the
Codex launcher failed) still consumed both numbers. Record the
engine of each verdict in the PR report. GitHub only checks the review table,
not that the reviews ran, so do not skip any half you can run.

## Review round

For one fixed head commit, start one fresh, read-only instance of each
required reviewer, on its engine (see above), among these profiles:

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

Correct all Blocker and Important findings together, from either engine, make one new
commit, then begin a new pass. If all verdicts of the pass are clean, do not change
code: run a second full pass (new verdicts, same reviewers) on the same SHA. Convergence
needs two clean passes in a row. A Blocker or Important finding on the final commit
is fixed in a new commit; never run the reviewers again on the same commit
until two passes come back clean. Count at most twenty iterations (ten
passes) per reviewer in the PR; there is one cycle per PR and the check
refuses a second P1 (Thomas, 9 December 2026: sessions act on GitHub with his
account, so nothing in a PR could prove he opened a cycle). After ten passes
without convergence, stop, close the PR without merging, report, and Thomas
decides. Keep every pass and its findings visible; never renumber them. A
final clean result requires two clean passes in a row on the same head SHA,
each with the verdicts of every required reviewer: one clean pass is not
enough, and the second pass reads the same commit afresh. (History: on
28 November 2026 the user authorized a cycle 2 for the catch-up PR 2 only.)

## Review before the merge, then merge on CI

Since 1 December 2026 (see
[the decision](../../../docs/decisions/2026-12-01-review-before-github.md)),
the review loop runs in the session that prepares the PR, before merge.
GitHub enforces CI: the required checks, an up-to-date branch, signed commits
and resolved conversations. Since 5 December the `PR / Review report` check
reads the review table and is a required check of `main`: auto-merge cannot
merge before it is green. There is no convergence status to publish, no
approval bot and no light path.

Every PR body carries the review table of
[docs/pr-validation.md](../../../docs/pr-validation.md#review-table): one
row per profile and engine (`Product/contract (Claude)` ...), one column per pass
titled `P<n> (<commit>)` with the full 40-character commit id, one `X,Y,Z` cell per report (Blockers, Important findings,
other comments). The rows of the required reviewers are always there; a row
of a reviewer not required is allowed and checked the same way. `-` marks an older pass
where Codex did not run (before 8 December, or since then an intermediate pass
where the launcher failed: the PR says why and lists in text the Blocker and
Important findings of the Codex reports rendered, which stay acquired), for all Codex rows of that column at once;
a Claude row, when there is one, is always filled. The check fails unless the last two columns
are consecutive passes, both name the PR head and hold only
`0,0,Z` in every row of the table (no `-`), and no earlier column on the
head SHA holds a Blocker or an Important finding. The table opens the body: only blank lines and
comments alone on their line (the `<!-- -->` attribution; the
"_Requested by_" line goes after the table) may come before it, each of its
lines starts with `|` in column 0, it holds no HTML and a blank line follows
it; no other line of the body may hold "Reviewer" and `|`. A re-run reads the old
description: edit the description to re-check a fixed table.
Update the table after every pass, the last one included. Also write the
head and base SHA, earlier Blocker and Important findings with their fix and the
Suggestions kept for a human decision, in the same edit as the last pass or
before it: once auto-merge is enabled, GitHub may merge within seconds of the
table turning green. A new commit, including an update from `main`, always
restarts the loop; auto-merge can stay enabled, except on the two kinds of PR
that wait (see "Deterministic gate"). Disable it
(`gh pr merge <PR number> --disable-auto`) to hold a PR, for example while a
question waits for Thomas or reviewer rows are still to add. Never reuse
verdicts from a prior SHA or count interrupted runs.
