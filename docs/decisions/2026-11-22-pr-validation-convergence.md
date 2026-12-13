---
status: accepted
date: 2026-11-22
owners:
  - Thomas
supersedes: []
---

# Decision — convergence of the PR reviewers

> **Partly superseded** on 1 December 2026 by the
> [review before GitHub](2026-12-01-review-before-github.md): the
> `PR / Independent agent reviews` status and the approval bot are removed;
> the protection of `main` requires no approval.

## Context

Deterministic validations are not enough to catch every regression in
behaviour, experience, security or alignment with the documentation.
Independent agent reviewers are therefore added to the PR flow. Their analysis
is however non-deterministic: a single clean verdict is not sufficient proof
of convergence.

## Decision

A PR is reviewed by four read-only profiles: product/contract/experience, code
quality/architecture/performance, correctness/tests, and security/delivery.
They all examine the same commit before any fix. All Bloquant (blocking) and
Important findings are addressed together before a new iteration.

Every finding must be typed `Bloquant`, `Important` or `Suggestion`. A verdict
is clean only if it contains no Bloquant and no Important.

Each profile may take part in twenty iterations at most. Convergence requires
two consecutive verdicts without any Bloquant or Important finding for each of
the four profiles, on the same final commit, by fresh agent instances. No fix
is created between those two clean iterations. Any new commit resets the
validation counters. At twenty iterations without convergence, the merge stays
blocked and a human decision is required.

## Consequences

- A review iteration cannot hide a late finding from another profile: the four
  verdicts are collected before any fix.
- A clean PR deliberately needs two independent reviews of the same code, to
  reduce the effect of the agents' non-deterministic nature.
- Suggestions do not block; CI checks and an admissible GitHub approval remain
  mandatory before merging. The 27 November clarification below replaces the
  requirement for an approver who must be human.
- The future orchestrator must keep the verdicts, the SHA examined and the
  counter of each profile.

## User clarification of 27 November 2026

After GitHub refused Copilot eligibility, the user chose a GitHub Actions bot
for the formal approval. This bot checks CI and a proof of the two clean passes
of the four profiles, on the current SHA; it does not perform an extra Copilot
review. The required `PR / Independent agent reviews` status embodies this
convergence. The bot posts an admissible `APPROVED` review but does not merge
and does not change the code.

## References

- [PR validation specification](../pr-validation.md)
- [Documentation and commits](../runbooks/documentation-and-commits.md)
