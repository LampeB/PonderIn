---
status: accepted
date: 2026-11-30
owners:
  - Thomas
supersedes: []
---

# Decision — every PR is reviewed by Codex and by Claude

> **Partly superseded** on 29 December 2026 by the
> [Claude only decision](2026-12-29-claude-only-reviews.md): Codex is no longer required. Every
> PR is reviewed by Claude, and Codex is an option Thomas asks for.

> **Partly superseded** on 13 December 2026 by the
> [escalation and single engine decision](2026-12-13-review-escalation-single-engine.md):
> a PR of 50 changed lines or fewer outside the sensitive zones can need a
> single engine.

> **Partly superseded** on 8 December 2026 by the
> [two clean passes decision](2026-12-08-two-clean-passes.md): two clean
> passes in a row on the head, eight verdicts each, checked by the script.

> **Partly superseded** on 1 December 2026 by the
> [review before GitHub](2026-12-01-review-before-github.md): the `pending`
> status and the approval bot are removed, and a PR can merge on a Claude-only
> review when Codex is not run. The follow-up "enforce the engine in the bot"
> is moot.

## Context

The validation protocol required four Codex reviewers and **two consecutive
clean verdicts** from each on the same commit. Thomas wants PRs to go through
after a cross-validation by two engines, Codex and Claude, rather than by two
successive readings of the same engine. The two engines raise complementary
findings, and parallel readings shorten a pass and spread the usage across two
subscriptions.

## Decision

For any PR of the general protocol, a **pass** has eight verdicts on the same
commit, started in parallel: the four profiles of `.codex/agents/` on Codex,
then the same four profiles on Claude. The second independent reading required
by the 28 November decision is the one by the second engine; this decision
**replaces**, for the general protocol only, the rule "two consecutive clean
verdicts per reviewer on the same engine" of
[2026-11-28-review-corrections-and-cycles.md](2026-11-28-review-corrections-and-cycles.md).
The other rules of that decision (numbered cycles, ceiling of 20 iterations,
single and strengthened fix) remain in force.

- The eight verdicts are consolidated before any fix, then one single batch of
  fixes is made; a new commit starts a full pass again.
- To stay compatible with the proof checked by the bot, pass `k` records
  iteration `2k-1` for Codex and `2k` for Claude. The ceiling of 20 iterations
  therefore matches 10 passes.
- The engine is recorded in the `instance_id` (`codex/` or `claude/`) and in
  `report_text`, never in a field of its own: the bot refuses unknown fields.
- The Claude part requires an orchestrator able to start Claude sub-agents.
  Otherwise the status stays `pending`.
- The exception path of PR no. 2 stays governed by its own decision.

## Consequences

- `docs/pr-validation.md` and the `pr-validation` skill describe this
  protocol.
- The approval bot checks eight reports over two consecutive iterations, not
  the engine: the Claude requirement is held by the orchestrator and is not
  enforced mechanically. Enforcing it in `tool/approve_validated_pr.py` (deleted on 1 December 2026, see [the review before GitHub](2026-12-01-review-before-github.md)),
  with its tests, is a follow-up to decide separately.
- The Claude instances do not take the model given in the Codex profile; their
  read-only nature rests on the instructions.
- The light path of PR no. 9 is not merged and is not used.

## References

- [Pull request validation](../pr-validation.md), section "Codex and Claude
  review".
- [Validation skill](../../.agents/skills/pr-validation/SKILL.md).
- [Decision of 28 November](2026-11-28-review-corrections-and-cycles.md).
