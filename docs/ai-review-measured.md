# AI review, measured

In PonderIn, a pull request can merge without a human code review: independent
AI reviewers read it, on Claude and Codex (a very small one outside the
sensitive areas can need a single engine). So the reviewers need measuring like
any other test tool: are their findings worth a stop, and how often does each
engine report one?

This page gives the two counts made so far, their limits and what changed
after them. It sets no rule: [PR validation](pr-validation.md) does.

## The process in five lines

1. Reviewers start without the author's context and read the diff against
   `main`; they are not allowed to change the branch.
2. The files, the size, the sensitive areas and the earlier Blockers of the
   pull request decide which of the five profiles read it (product, code
   quality, correctness, security, AI instructions), and on which engines.
3. Each finding is a Blocker, an Important or a Suggestion. The first two stop
   the merge.
4. Blocker and Important findings are fixed in a new commit, and the review
   starts again on it. Suggestions can stay open for a human decision.
5. Besides green CI, the merge needs two clean passes in a row on the same
   commit, from every required reviewer, recorded in a table at the top of the
   pull request that a CI check reads.

## Count 1: are the blocking findings worth blocking for?

**9 December 2026, PRs 111 to 114.** A Claude session went through every
Blocker and Important finding in the Codex reports kept from these four pull
requests, and judged each one after the fact. (PR 113 was closed without
merging; PR 114 took over its work.)

| Judgement | Findings | Share |
|---|---|---|
| Justified | 31 | 36 % |
| Real remark, but should have been a Suggestion | 48 | 55 % |
| Wrong, or against a decision already made | 8 | 9 % |
| **Total** | **87** | |

More than half of these findings should not have blocked. The 48 fall into four
families:

| Family | Findings |
|---|---|
| Assumes a pull request author who tries to fool the checks (hidden HTML, invisible characters, rewritten workflow) | 26 |
| Hardening without a realistic scenario | 10 |
| Wording that leads to no wrong action, or a document the pull request does not change | 8 |
| Missing test for a branch that works | 4 |

## Count 2: how often does each engine report a blocking finding?

**12 December 2026, PRs 116 to 129.** This count uses the review tables of the
14 pull requests (63 passes). They all came after the classification rule that
answered count 1 (see [What changed](#what-changed)).

| Findings | Codex | Claude |
|---|---|---|
| Blocker | 4 | 0 |
| Important | 53 | 6 |
| Suggestion | 14 | 319 |

The same profile ran on both engines, on the same commit, 160 times. Here is
how often each engine reported at least one Blocker or Important finding. Unlike
in count 1, nobody judged these findings one by one. "Both" means that each
engine reported at least one, not that they found the same defect.

| Case | Times |
|---|---|
| Neither engine | 111 |
| Codex only | 43 |
| Claude only | 2 |
| Both | 4 |

The 43 "Codex only" cases by profile: product 21, correctness 10, code quality
9, security 3.

**What Codex stopped for and Claude did not**, with one example each, all fixed
in the pull request:

- a reference left to something deleted or renamed: the behaviour catalogue
  still cited a deleted test
  ([PR 117](https://github.com/LampeB/PonderIn/pull/117));
- a quoted value that does not match its source: a menu called "View" when the
  page says "Display" ([PR 122](https://github.com/LampeB/PonderIn/pull/122));
- a sentence stronger than the facts: the README said that every pull request
  runs the whole test suite
  ([PR 123](https://github.com/LampeB/PonderIn/pull/123));
- edge cases of a script: a check that refuses tests that cannot fail let
  some of them through
  ([PR 119](https://github.com/LampeB/PonderIn/pull/119), pass 1).

**What Claude stopped for.** The first two are the two "Claude only" cases; in
the third, both engines stopped, for different reasons:

- a shade of meaning in a translation: "no longer a target" was too strong,
  since the 90 % floor stays
  ([PR 122](https://github.com/LampeB/PonderIn/pull/122), pass 2);
- a pointer to a section by its old name
  ([PR 122](https://github.com/LampeB/PonderIn/pull/122), pass 3);
- a label that exists in the translation file but is not the one the screen
  shows ([PR 127](https://github.com/LampeB/PonderIn/pull/127), pass 1).

## What changed

| Date | Change | Link with the counts |
|---|---|---|
| 9 December | [How to classify](pr-validation.md#verdict-format): pull requests are written in good faith, a Blocker or an Important needs a concrete scenario checked in the code, and the four families above are Suggestions | answers count 1 |
| 12 December | Notes per engine, added to the instructions of each pass. Claude: search the repository for every deleted or renamed name, compare every quoted value with its source, check every strong claim. Codex: compare a translation with the original, check which label the screen really shows | answers count 2; in the profiles since 13 December ([decision](decisions/2026-12-13-notes-for-one-engine.md)) |
| 13 December | [Escalation and single engine](decisions/2026-12-13-review-escalation-single-engine.md): a pass with a Blocker adds reviewers to the next ones; a very small pull request outside the sensitive areas can need one engine only, Codex for code, tests and tools, Claude for docs | based on the first of these review tables (PRs 116 to 126) |

Above 50 changed lines, or in a sensitive area, both engines stay required.
Codex reports most of the blocking findings, but not all: in passes 2 and 3 of
PR 122, which only the product profile read, Claude reported an Important
finding and Codex none.

## Limits

- **The judge is not neutral.** In count 1, a Claude session judged the Codex
  findings. Nobody outside the project checked its judgement.
- **Count 1 counts findings, not distinct defects.** The same defect raised by
  three reviewers counts three times. The passes whose reports were not kept
  are missing.
- **Count 2 does not judge the findings.** It says that an engine stopped the
  pull request, not that it was right. At least one Codex finding was a
  misreading ([PR 123](https://github.com/LampeB/PonderIn/pull/123), pass 3).
- **"Did not stop" is not "did not see".** An engine may have reported the same
  defect as a Suggestion; the table does not show it.
- **The single engine for very small docs is a choice, not a result.** A docs
  pull request of 50 changed lines or fewer, outside the sensitive areas, needs
  Claude alone, unless a pass finds a Blocker. Yet 10 of the 43 "Codex only"
  cases come from PRs 121 to 126, larger docs pull requests. The
  [decision](decisions/2026-12-13-review-escalation-single-engine.md) accepts
  that risk.
- **One pull request weighs a lot.** 19 of the 43 "Codex only" cases come from
  [PR 119](https://github.com/LampeB/PonderIn/pull/119), a script that reads
  Dart code with patterns.
- **The sample is narrow.** Only one of these 14 pull requests changes app code
  ([PR 117](https://github.com/LampeB/PonderIn/pull/117)); the others change
  docs, tests or tools. Other models could give other figures.
- **No measure of the effect yet.** Nothing here proves that the changes above
  work.

## Check it yourself

The table at the top of each pull request from 116 to 129 gives, for each
reviewer and each pass, the number of Blocker, Important and Suggestion
findings. Adding them up gives the figures of count 2. Cells without a figure
are left out: `n/a` (reviewer not needed yet) in PR 118 and `—` (Codex not run)
in PR 122, pass 5. Those tables still use the French names of the profiles. The
reports behind count 1 are not public; only its result is given here.

The next count is planned after ten more merged pull requests. Each Blocker or
Important finding is now noted with its engine, whether the other engine saw
it, and whether it was justified, so the next count can judge the findings of
both.
