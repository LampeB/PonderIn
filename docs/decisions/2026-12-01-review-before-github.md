---
status: accepted
date: 2026-12-01
owners:
  - Thomas
supersedes:
  - 2026-11-22-pr-validation-convergence.md # partly: convergence status and bot approval
  - 2026-11-29-light-review-path.md
  - 2026-11-28-review-corrections-and-cycles.md # partly: admissible approval
  - 2026-11-30-codex-and-claude-review.md # partly: pending status, mandatory Codex
  - 2026-11-28-main-integration-exception.md # partly: approval of later PRs
---

# Decision — agent review before GitHub, CI only on `main`

> **Partly superseded** on 8 December 2026 by the
> [two clean passes decision](2026-12-08-two-clean-passes.md): two clean
> passes in a row on the head, eight verdicts each, checked by the script.
> The PR now opens before pass 1, so the reviews come before the merge and no
> longer before GitHub, and the last consequence (auto-merge disabled before
> each push) is replaced: decision of 28 December 2026,
> [auto-merge enabled when the PR opens](2026-12-28-auto-merge-when-opening.md).

## Context

Since 30 November, `main` required, on top of the eight CI checks, the
`PR / Independent agent reviews` status. That status had to be posted by
Thomas with his own access, then a manual workflow (`approve-validated-pr`)
checked a JSON proof and posted an approval. Agent sessions cannot post this
status: every PR therefore waited for an action by Thomas. Since the
protection requires zero approvals, the bot's approval blocked nothing. The
light path of 29 November relied on that same bot and was to be removed
(Thomas's decision of 30 November). PRs #33 and #34, which hardened that bot,
are closed.

Codex and Claude cannot review a PR from GitHub without installing secrets
and paid workflows there.

## Decision

On 1 December 2026, Thomas decides:

- **The loop of the four reviewers happens before GitHub**, in the session
  that prepares the PR, according to [the specification](../pr-validation.md).
  Its result (profiles, reviewed commit, verdicts, findings) is written in the
  PR body, in plain text.
- **GitHub only checks CI**: the eight checks, an up-to-date branch, resolved
  conversations, signed commits, no force-push and no deletion of `main`. The
  `PR / Independent agent reviews` status is no longer required; it was
  removed from the `main` ruleset on 1 December.
- **The `approve-validated-pr` workflow, its script and its tests are
  deleted**, together with the light path and the `reviews-v2:`, `light-v1:`
  and `integration-v1:` attestations.
- A Claude-only session cannot start Codex: it writes so in the PR ("Codex non
  lancé", Codex not run) and the PR can merge on the four clean Claude
  verdicts, like PR #32. That pass gives up the second reading by another
  engine. Thomas runs the Codex part when he wants: if he announces it before
  the merge, auto-merge waits for his verdicts; Codex findings that arrive
  after the merge lead to a targeted fix PR.

## Consequences

- A PR merges as soon as CI is green, without any action by Thomas, through
  the auto-merge enabled by the session.
- Nothing checks mechanically that the review took place: the guarantee rests
  on the session that prepares the PR and on the report written in the PR.
- The required checks come from `pr-validation.yml` and from the `tool/`
  scripts as the PR changes them. Without a required approval, any account or
  token with write access can therefore merge a PR that weakens its own checks
  while keeping them green. Only LampeB has write access; before extending it,
  Thomas must restore a separation (required approval or CODEOWNERS on
  `.github/`, `tool/`, `.codex/` and `.agents/`, for example).
- The rules of the loop (four profiles, finding types, passes, ceiling per
  cycle) remain those of the specification. The `2k-1`/`2k` numbering is kept,
  empty Codex iteration included, to keep the ceiling of ten passes per cycle.
- Auto-merge is disabled before pushing any new commit, an update from `main`
  included, and enabled again only after convergence on the new head.

## References

- [Pull request validation](../pr-validation.md)
- [Codex and Claude review](2026-11-30-codex-and-claude-review.md)
- [Light path, superseded](2026-11-29-light-review-path.md)
