---
status: accepted
date: 2026-11-28
owners:
  - Thomas
supersedes: []
---

# Staged delivery: offline V1, accounts/AI V2, subscriptions V3

## User decision

The first version targets a **100% offline** application, without AI, TTS,
STT, adaptive exercises, social features, subscription, account or sign-in.
Thomas specifies that **FSRS is kept for spaced repetition**: its local
adaptation of review dates is not the adaptive exercise excluded from this
version.

V2 brings back accounts and AI. V3 adds subscription tiers. The return of
social features is not decided. The details of the return of TTS/STT and of
adaptive exercises must be framed batch by batch, without automatically
reactivating the whole former scope.

The [delivery roadmap](../release-roadmap.md) carries the new scope contract.
It replaces the former V0 loop as the list of exit conditions of the first
version. The existing pedagogical and technical specifications remain the
references for the behaviour kept or for the current code. The names
V1/V2/V3 here mean product deliveries, independently of the art direction
also called V3.

## Consequences

V1 must work from its first launch without network and without a remote
identity. Local data, seeding and progress must be decoupled from the Auth
providers, not merely hidden behind commands. The required resources must be
available locally, and excluded features must not start an SDK, a download or
a microphone request.

Existing lists and progress must be preserved during this decoupling. Linking
to a V2 account later requires an explicit migration, without automatically
merging data that belongs to different accounts. The shape of the local
identity and this migration remain to be specified before they are
implemented.

Audit findings are neither erased nor declared fixed: the problems of the
postponed features are attached to their reintroduction. The fixes of the
local core remain to be done for V1. No application code is changed by this
decision.

## References

- [Delivery roadmap](../release-roadmap.md)
- [Triage of audit findings](../audits/2026-11-28-release-triage.md)
- [Current status](../../PROJECT_STATUS.md)
- [Former V0 loop target](../v0-daily-loop-plan.md)
