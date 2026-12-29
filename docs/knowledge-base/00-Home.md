---
tags:
  - knowledge-base
  - entrypoint
---

# PonderIn — knowledge base

This page is the project's Obsidian entry point. The vault is the root of the
Git repository, so the Markdown files stay reviewed, versioned and usable
without Obsidian.

## Read by need

| Need | Start with |
| --- | --- |
| Draw the line between V1 offline, V2 accounts/AI and V3 subscriptions | [Release roadmap](../release-roadmap.md) |
| Carry out the V1 batches and know their dependencies | [V1 delivery plan](../plans/2026-11-29-offline-v1.md) |
| Prepare the return of accounts and AI | [V2 delivery plan](../plans/2026-11-29-accounts-ai-v2.md) |
| Prepare subscriptions and their validations | [V3 delivery plan](../plans/2026-11-29-subscriptions-v3.md) |
| Follow the tickets and their progress | [Notion — VocabApp — Tasks](https://app.notion.com/p/f2af1e16ae5e41468d600fd8a98fa0b9) |
| Know what is actually delivered | [Project status](../../PROJECT_STATUS.md) |
| Understand the design to implement | [Pond charter](../design/charte-etang.md) (target) · [V3 — Card trail](../design/v3-card-trail.md) (today) |
| Check a product decision | [Decision map](../design/map/app-map.md) |
| Know the expected V0 loop | [Daily loop plan](../v0-daily-loop-plan.md) |
| Work on audio or speech recognition | [STT/audio architecture](../stt-improvement-plan.md) |
| Add teaching content | [Content roadmap](../content-roadmap.md) |
| Write or run tests | [Test inventory](../tests/README.md) |
| Install and use the project | [Runbooks](../runbooks/README.md) |

## Navigation by area

- [Product and decisions](01-product-and-decisions.md)
- [Architecture and operations](02-architecture-and-operations.md)
- [Pedagogy and content](03-pedagogy-and-content.md)
- [Quality and delivery](04-quality-and-delivery.md)
- [Main catch-up exception and separate audits](../decisions/2026-11-28-main-integration-exception.md)
- [Agent review before GitHub, CI alone on main](../decisions/2026-12-01-review-before-github.md)
- [Review table checked by CI on every PR](../decisions/2026-12-05-review-table-gate.md)
- [Review table check on `pull_request`](../decisions/2026-12-05-review-table-pull-request.md)
- [Two clean passes in a row, checked by the script](../decisions/2026-12-08-two-clean-passes.md)
- [Auto-merge enabled when the PR opens, signed commits checked first](../decisions/2026-12-28-auto-merge-when-opening.md)
- [Claude alone is required for the reviews, Codex becomes an option](../decisions/2026-12-29-claude-only-reviews.md)
- [Pond charter in 13 PRs](../decisions/2026-12-29-pond-charter.md)
- [V1 content scope: six directions, fixed exercises, Level 0](../decisions/2026-11-29-v1-content-scope.md)
- [Hands-free quiz mode back in V1](../decisions/2026-11-30-v1-hands-free-quiz.md)
- [V1 native boundary: no store SDK, no custom link, no cloud voice](../decisions/2026-12-19-v1-native-boundary.md)

## Rule of truth

A historical note can explain *why* a choice existed, but only an active, dated
specification can say *what to do now*. When something is missing or
contradictory, stop interpreting and ask the product owner for the decision;
then record the answer.
