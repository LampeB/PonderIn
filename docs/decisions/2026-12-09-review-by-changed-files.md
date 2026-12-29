---
status: accepted
date: 2026-12-09
owners: [Thomas]
supersedes: [2026-12-08-two-clean-passes.md] # partly: the eight verdicts per pass become the reviewers required by the PR's files, on Claude and Codex
---

# Decision — lighter review: reviewers by PR, short reports, Claude on Sonnet

> **Partly superseded** on 29 December 2026 by the
> [Claude only decision](2026-12-29-claude-only-reviews.md): the required reviewers
> run on Claude only, and the cycle of ten passes is gone.

> **Partly superseded** on 13 December 2026 by the
> [escalation and single engine decision](2026-12-13-review-escalation-single-engine.md):
> a PR of 50 changed lines or fewer outside the sensitive zones can need a
> single engine, and each pass with a Blocker adds reviewers.

> **Partly superseded** on 12 December 2026 by the
> [decision on size and sensitive zones](2026-12-12-review-matrix-levels.md):
> the profiles of point 1 also follow the size of the PR and the sensitive
> zones it touches. Points 2 to 4 do not change.

## Context

On 9 December, Thomas had almost used up his tokens for the week. The count
for the week of 5 to 9 December (about 436 Claude reviews and 104 Codex
reviews over 22 PRs, up to 15 passes for PR 112) shows that the biggest
spending comes from very long threads, which re-read their whole history
(260,000 to 330,000 tokens) at every action. Each pass adds eight full
reports to that thread.

Thomas, on 9 December, about the proposed savings (translated from French):
"1, 2, 3 and 5, but for 3 I suggest we adapt the reviewers to what the PR
does; if there's no need for a code review, then no code reviewer".

## Decision

1. **Reviewers by the PR's files.** The script of the `PR / Review report`
   check derives the required profiles from the changed files (names before
   and after a rename), first matching rule:
   - `.github/`, `tool/`, `.codex/`, `.agents/`, `.claude/`: Code quality,
     Correctness/tests and Security/delivery;
   - `test/`, `patrol_test/`, `test_data/`, `integration_test/`: Code quality
     and Correctness/tests;
   - `docs/` and any other `.md` file: Product/contract;
   - any other file (app code, data, configuration): all four.

   The PR requires the union of these profiles, each on Claude **and** on
   Codex. Without a file list (or if GitHub does not give it in full), all
   four are required. The rule of two clean passes in a row on the head, the
   ceiling of ten passes and the single cycle do not change. The session runs
   the profiles printed by `python3 tool/check_review_report.py
   --required-for <list>`; with `--short`, the same command gives the third
   argument of the Codex launcher (`pc,cq,ct,sd`). A profile added by a later
   commit carries `n/a` in earlier passes, never in the last two.
2. **Short reports.** Each reviewer only returns the verdict format,
   tightened: Bloquants (blocking) and Importants in full, one line per
   Suggestion, one line for the areas examined and one for the limits, with
   no summary of the diff. The Remote Control session only returns the count,
   the verdict and the text of the Bloquants and Importants.
3. **Claude reviewers on Sonnet.** The Claude review sub-agents run on the
   Sonnet model; the session that writes the code keeps its own model.
4. **A new thread per PR** (coordinator side, no code): after each merge, the
   thread is closed and the next PR starts from a new thread with a short
   handover note.

## Consequences

- A docs-only PR is reviewed by two reviewers (Product/contract on Claude and
  Codex) instead of eight; a tooling PR by six.
- A reviewer present in the table without being required is checked like the
  others: a Bloquant or an Important there also blocks the merge.
- Known limit: the workflow steps come from the PR (see
  [the 5 December decision](2026-12-05-review-table-pull-request.md)); a PR
  that touched the step that lists the files goes through `.github/` anyway,
  and therefore through three reviewers.
- Rule no. 6 of the project instructions ("8 verdicts") is reworded after the
  merge.
