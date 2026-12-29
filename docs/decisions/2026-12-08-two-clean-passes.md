---
status: accepted
date: 2026-12-08
owners: [Thomas]
supersedes: [2026-11-28-review-corrections-and-cycles.md, 2026-11-30-codex-and-claude-review.md, 2026-12-01-review-before-github.md, 2026-12-05-review-table-gate.md] # partly: a single clean pass, merge on Claude alone, last column only, a single cycle per PR (no new cycle)
---

# Decision — two clean passes in a row out of 8, checked by the script

> **Partly superseded** on 29 December 2026 by the
> [Claude only decision](2026-12-29-claude-only-reviews.md): the Codex verdicts are
> no longer required and the limit of ten passes is gone. Two clean passes in a
> row on the head stay.

> **Partly superseded** on 9 December 2026 by the
> [lighter review decision](2026-12-09-review-by-changed-files.md): the eight
> verdicts become those of the profiles required by the PR's files, each on
> Claude and Codex; the rest (two clean passes in a row, one cycle, ten
> passes) does not change.

## Context

On 8 December, PR no. 112 almost merged on a single clean pass (P8) that came
right after a pass that was not clean (P7). The `PR / Review report` check
only looked at the last column of the review table, and the rule "two clean
passes in a row" rested only on the session. The same day, the Codex review
was marked "not run" although it can run from Thomas's PC.

Thomas, on 8 December (translated from French):

- "P8 is clean but P7 isn't, so we don't have the 2 consecutive clean review
  passes, this shouldn't go through."
- "it's a check that normally needs no AI, you should be able to have a fixed
  hard-coded rule that analyses it with a script"
- "This rule is one of the most important elements of our review process,
  which skips human review; without it we lose reliability"
- "It should be 8 out of 8, 4 Claude and 4 Codex"
- "another thread managed to run it, why can't you? […] this will have to be
  fixed"

On 9 December, Thomas added two choices: "yes, let's forget the small Dart
tests" (the Codex reviewers read without running anything) and "No more new
cycles" (a single review cycle per PR, P1 to P10).

## Decision

A PR only merges after **two clean passes in a row on its head, with eight
verdicts each** (four Claude, four Codex). The `tool/check_review_report.py`
script, run by `PR / Review report`, checks it without AI. It refuses:

- a table without the four Codex rows;
- a table with only one pass;
- passes that do not follow each other from `P1`, more than ten passes, or a
  second `P1`: a PR has only one cycle (Thomas's choice of 9 December; the
  sessions act on GitHub with his account, so nothing in the PR would prove
  that he opened a cycle). After ten passes without two clean ones in a row,
  the PR is closed and Thomas decides;
- a second-to-last or last column that does not carry the SHA of the head;
- a `-` (Codex not run) in one of the last two columns;
- a Bloquant (blocking) or an Important in one of the last two columns;
- a Bloquant or an Important on the head commit in an older pass: a finding on
  the final commit is fixed by a new commit, not by running the reviewers
  again until two passes come back clean;
- a table that does not open the description (only blank lines and comments
  alone on their line may precede it: the script does not interpret Markdown,
  it fails by default), that contains HTML or that is stuck to the next line;
  another line containing "Relecteur" and `|`, wherever it is.

`-` stays allowed on older passes: before 8 December, or since then, an
intermediate pass where the Codex launcher failed or could not start. The PR
then gives the reason, and cites as text the Bloquants and Importants of the
returned Codex reports, which stand.

Codex is started from Thomas's PC, through a Remote Control session approved
once by Thomas, without his consent at each pass
([procedure](../pr-validation.md#codex-from-thomass-pc)). The launch script is
versioned (`tool/codex-review.sh`) and reads the profiles at the tip of
`origin/main` (never the branch under review). Each Codex reviewer reads its
own copy of the commit, checked separately before and after the pass: if the
sandbox weakens, a reviewer cannot change another one's folder without the
pass failing. A session does not mark "Codex not run" without having tried.
If Codex really cannot run, the PR waits: Thomas decides.

### Limits of the script

A failed Codex run has no column of its own: its Bloquants and Importants
stand (they are fixed by a new commit, and the PR cites them as text), but
only the session can honour that.

The script reads the table; it does not check that the counts and SHAs
written are true: a description rewritten without its old columns escapes the
script, as do false counts. Nor does it check that a new commit fixes the
findings: an empty commit or a mere update from `main` does not reset the
count, and the PR gives for each Bloquant and Important the commit that fixes
it. Finally, it refuses another line containing "Relecteur" and `|` as it is
written: a word hidden by an HTML entity or an invisible character escapes
it. The table that opens the description stays the only one it judges. It
does not know dates: it accepts `-` on any pass except the last two, and the
eight verdicts of intermediate passes remain the session's responsibility.

The check itself has two limits, known and out of the script's reach. Its
steps come from the PR (`pull_request` trigger, see the
[5 December decision](2026-12-05-review-table-pull-request.md)): a PR that
changes `review-report.yml` could make it always green, hence the review of
any change under `.github/workflows/`. And the sessions act on GitHub with
Thomas's account: nothing a PR shows proves that he did it himself, hence a
single cycle per PR. Enforcing the workflow of `main` needs a repository
setting that Thomas sets; it is a separate batch, which he decides.

The Codex launcher (`tool/codex-review.sh`) exits with an error if a Codex
pass is incomplete, did not read the announced commit or changed the reviewed
folder: such a pass does not count. Since 9 December (Thomas's choice), the
Codex reviewers read without running anything, in a read-only sandbox without
network, and CI runs the tests. The prompt forbids them to run the PR's code;
the sandbox bounds the effect of a breach (no writes, no network) without
preventing it.

## Consequences

- A PR that is clean at the first attempt still needs two passes on the same
  commit. A fix between the two resets the count.
- The rule applies as soon as this decision is merged: the script comes from
  `main`, so every open PR is judged with it.
- The session can no longer merge on the four Claude verdicts alone.
- Bootstrapping: before this decision is merged, `main` has neither the Codex
  launcher nor the new script. For the PR that brings them (and it alone), the
  launcher is taken from the reviewed commit
  (`MSYS_NO_PATHCONV=1 git show <SHA>:tool/codex-review.sh`), and the table is
  also checked with the PR's script; the output of that check is written in
  the PR description, on top of the `PR / Review report` check that still
  runs with the script of `main`.

## References

- [Validation process](../pr-validation.md), "Review loop", "Codex and Claude
  review" and "Review table".
- `tool/check_review_report.py` and `tool/test_check_review_report.py`; `tool/codex-review.sh` and `tool/test_codex_review.py` (run by PR validation).
- PR no. 112: cycle 2, passes 4 and 5, first PR merged after two clean passes in a row out of 8 (before the table placement rule, which its description does not follow).
