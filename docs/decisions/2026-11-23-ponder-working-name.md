---
status: superseded
date: 2026-11-23
owners:
  - Thomas
supersedes: []
---

# Decision — Ponderin is the working name

> Superseded on 13 December 2026 by
> [PonderIn everywhere, technical identifiers included](2026-12-13-ponderin-name-and-ids.md).

## Context

`VocabKR` no longer describes the multi-language scope nor the calm world of
the app: water, pond and ripples. Development remains entirely internal; no
external release is under way. The name `Ponderin` is a lead distinct from
Ponder; no availability search has been done for the trademark, the domain or
the stores.

## Decision

**Ponderin** becomes the visible working name of the application during
development. It is not yet a validated brand or release name.

The current technical ids (`vocab_kr`, `com.vocabkr.vocab_kr`, `vocabkr://`)
stay stable until a final name and a controlled namespace (in particular a
domain) are chosen.

## Consequences

- A dedicated PR can replace the visible texts, assets and documents with
  Ponderin without migrating the local database, the links, Supabase or the
  publishing ids.
- Before any external beta, the availability of the trademark, the stores and
  the domain must be checked; the final name may therefore still differ from
  Ponderin.
- The future change of ids will be a documented migration, so as not to break
  installations, authentication callbacks or share links.

## References

- [Map of product decisions](../design/map/app-map.md)
- [Project status](../../PROJECT_STATUS.md)
- [STT/audio architecture](../stt-improvement-plan.md)
