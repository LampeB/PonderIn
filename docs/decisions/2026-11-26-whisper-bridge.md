---
status: accepted
date: 2026-11-26
owners:
  - Thomas
---

# Decision — local Whisper without the GPL wrapper

## Context

The local engine remains a wanted capability. The `whisper_flutter_new`
wrapper was under the GPL and accounted for most of the lines added by the
integration branch. Development is still private and local; external release
is being prepared for later.

## Decision

Remove that wrapper and write a minimal Flutter/C bridge of the project's own
to `ggml-org/whisper.cpp`, under MIT. Keep the third-party engine as a Git
submodule pinned to a commit and check the model by size and SHA-256 hash.
The choice was accepted by the user in the integration conversation.

The bridge does not reuse the code of the GPL wrapper. Its delivered scope is
Android, and the performance and accuracy assumptions still have to be
measured on a device. The iOS integration remains to be done separately.

## Consequences

- Preserve the notices of the dependencies and watch for licence changes.
- Build the native code in CI and initialise the submodules when cloning.
- Keep the historical Git archives; removing the code from the distributed
  version does not delete its history.
- The licence of the application's own code remains a separate decision.

See [the audio architecture](../stt-improvement-plan.md) and
[the distribution runbook](../runbooks/whisper-gpl-distribution.md).
