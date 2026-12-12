---
tags:
  - knowledge-base
  - architecture
---

# Architecture and operations

## Technical landmarks

- [Repository tour and local setup](../SETUP.md)
- [Project status](../../PROJECT_STATUS.md)
- [STT/audio plan](../stt-improvement-plan.md)
- [Synchronization](../synchronization.md)
- [Local Whisper decision](../decisions/2026-11-26-whisper-bridge.md)
- [Runbooks](../runbooks/README.md)

## Principles to keep

- Flutter/Dart, Riverpod, Drift/SQLite and Supabase are the foundations of
  the application.
- Voice changes go through `VoiceTurnMachine`, `AudioDirector` and
  `SttRace`, never through ad hoc audio calls in a screen.
- Secrets stay out of Git (`.env.json`, Supabase and CI secrets).
- A resource or a behaviour observed in the code can correct an outdated doc:
  then document the finding and the decision to correct it.
