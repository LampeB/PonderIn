---
status: accepted
date: 2026-11-28
owners:
  - Thomas
supersedes:
  - 2026-11-22-pr-validation-convergence.md
---

# Decision — open reviews, stronger fixes and a new cycle

> **Partly superseded** on 29 December 2026 by the
> [Claude only decision](2026-12-29-claude-only-reviews.md): the limit of ten
> passes is gone.

> **Partly superseded** on 9 December 2026 by the
> [two clean passes decision](2026-12-08-two-clean-passes.md): a PR has only
> one cycle (P1 to P10). No new cycle can be opened, even with a decision by
> Thomas; after 10 passes, the PR is closed.

> **Partly superseded** on 1 December 2026 by the
> [review before GitHub](2026-12-01-review-before-github.md): no approval is
> required any more to merge.

## Context

The twenty passes of the first cycle did not converge. Their retrospective
shows families of defects examined too locally and side effects of fixes
discovered in a later pass. An exhaustive grid imposed on the reviewers would
limit their exploration without proving coverage.

## User decision of 28 November 2026

Keep the four fresh reviewers and their broad missions. They may follow
unexpected leads and report defects outside the suggested points of
attention. A short account of the areas examined and the limits makes their
work readable, without an exhaustive list to tick to be clean.

Above all, strengthen the fixers and the orchestration: finding ids, search
for the cause and the invariant, neighbouring cases, shared consumers, side
effects and proofs suited to the real behaviour. This work stays within the
scope of the findings and of the accepted contracts.

Allow a new cycle of **twenty passes at most per profile**, called cycle 2.
Its passes 1–20 are the cumulative reviews 21–40; the first twenty are not
erased. Any further cycle requires a new explicit decision. The bot binds each
report to its cycle in the attested proof and refuses mixed cycles.

This decision replaces the scope of the ceiling and clarifies the handling of
fixes of the 22 November decision. The other guarantees still apply: four
verdicts on the same SHA before any fix, all Bloquant/Important findings
addressed together, two consecutive clean passes on the same commit within
one cycle, mandatory CI, admissible approval and the normal protections of
`main`. The integration branch stays unique.

## References

- [Validation specification](../pr-validation.md)
- [Initial decision](2026-11-22-pr-validation-convergence.md)
- [Register of the first cycle](../archive/reviews/2026-11-27-integration.md)
