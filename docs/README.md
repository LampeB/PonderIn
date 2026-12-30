# PonderIn documentation

This folder is the project's active knowledge base. Every note must state an
applicable decision, a checkable rule or a procedure that can be carried out;
Git keeps the history of withdrawn versions.

## Start here

1. [Current project status](../PROJECT_STATUS.md) — delivered scope, known
   gaps and next steps, updated after every significant batch.
2. [V3 — Card trail](design/v3-card-trail.md) — implementation
   reference for the V3 slice and its current limits; the
   [pond charter](design/charte-etang.md) is the visual target.
3. [Decision map](design/map/app-map.md) — the product decisions that are
   approved, proposed or still open.
4. [Tests](tests/README.md) and [writing guide](tests/writing-tests.md) — inventory,
   commands and test rules. [`TESTS.md`](../TESTS.md) at the root is the
   summary for visitors; these pages win if they differ.
5. [Setup and repository rules](SETUP.md) — prerequisites, commands,
   repository tour and working rules; the root [README](../README.md)
   presents the product.

## Obsidian knowledge base

The repository is also a versioned Obsidian vault: open its root in Obsidian,
then start with [the knowledge base](knowledge-base/00-Home.md).
It organises the existing sources without creating a competing copy of the
documentation. Lasting decisions are recorded in
[`decisions/`](decisions/README.md); workstation and delivery procedures
in [`runbooks/`](runbooks/README.md).

Tickets and their progress stay in the
[Notion — VocabApp — Tasks](https://app.notion.com/p/f2af1e16ae5e41468d600fd8a98fa0b9) board.
Obsidian/Git hold the specifications; GitHub holds the code, the PRs and CI.
The [V1](plans/2026-11-29-offline-v1.md),
[V2](plans/2026-11-29-accounts-ai-v2.md) and
[V3](plans/2026-11-29-subscriptions-v3.md) plans connect these sources
and describe the batches to carry out and the decisions still open.

## Active specifications

| Topic | Document |
| --- | --- |
| Scope of the V1 offline, V2 accounts/AI and V3 subscriptions releases | [release-roadmap.md](release-roadmap.md) |
| V1 batches, dependencies, open decisions and acceptance criteria | [V1 delivery plan](plans/2026-11-29-offline-v1.md) · [local identity and data takeover (V1-02)](plans/2026-12-18-local-identity.md) |
| Return of accounts and AI, sync/voice options and cost | [V2 delivery plan](plans/2026-11-29-accounts-ai-v2.md) |
| Offers, entitlements, purchases, quotas and sandbox acceptance testing | [V3 delivery plan](plans/2026-11-29-subscriptions-v3.md) |
| Tests measured by behaviour, CI check and upcoming batches | [Tests by behaviour plan](plans/2026-12-02-tests-by-behaviour.md) · [90 % of behaviours covered](plans/2026-12-06-behaviour-coverage-90.md) · [revalidations](plans/2026-12-07-revalidations.md) · [pyramid, batches 0 to 3](plans/2026-11-30-test-pyramid.md) |
| Front + back pyramids, targets and floors per level | [Front + back plan](plans/2026-12-02-test-pyramid-front-back.md) |
| Test dashboard: JSON report per level, page, nightly publication, widgets and themes | [Dashboard plan](plans/2026-12-04-test-dashboard.md) · [widgets](plans/2026-12-05-dashboard-widgets.md) · [generic widgets](plans/2026-12-05-dashboard-generic-widgets.md) · [like the example](plans/2026-12-05-dashboard-example-look.md) |
| Audit findings sorted by release | [audit and triage](audits/2026-11-28-release-triage.md) |
| Complete V0 loop and exit criteria | [v0-daily-loop-plan.md](v0-daily-loop-plan.md) |
| Visual target, delivered in 13 PRs from 29 December 2026 | [Pond charter](design/charte-etang.md) |
| Interaction: dive-in, flashcards, popups, scrolling | [interaction-language.md](design/map/interaction-language.md) |
| Lesson prerequisites | [Lessons flow](design/map/grammar-flow.md) · [vocabulary flow](design/map/vocab-flow.md) |
| Content and generation | [content-roadmap.md](content-roadmap.md) · [seed-content-authoring.md](seed-content-authoring.md) |
| Voice/audio architecture | [stt-improvement-plan.md](stt-improvement-plan.md) |
| Persistence and synchronization | [synchronization.md](synchronization.md) |
| V1 behaviours and their tests | [behaviours.md](tests/behaviours.md) · [test-scenarios.md](tests/test-scenarios.md) · [offline proof](tests/offline-proof.md) |
| Pull request validation | [pr-validation.md](pr-validation.md) · [AI review, measured](ai-review-measured.md) (evidence, sets no rule) |
| Hidden admin screen of test builds (debug, acceptance testing) | [test-tools.md](test-tools.md) |

## Maintenance rule

A change that modifies a product rule, a route of the V3 slice, a design
source of truth, a voice/audio architecture or CI must update the relevant
canonical document, and `PROJECT_STATUS.md` when it changes what is actually
delivered or the priorities, in the same commit.

The versioned hook described in [Documentation and commits](runbooks/documentation-and-commits.md)
automatically checks that an application/configuration change comes with a
documentation update and that the staged Markdown links are valid.
