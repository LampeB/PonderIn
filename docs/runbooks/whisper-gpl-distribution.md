# Local Whisper distribution — licence boundary

Local Whisper on Android is integrated through `packages/ponderin_whisper`.
This package is a minimal bridge specific to PonderIn, which links the MIT
submodule `ggml-org/whisper.cpp`. The old `whisper_flutter_new` wrapper,
GPL-3.0, is forbidden in this repository and must never be reintroduced.

CI runs `tool/check-whisper-license.ps1` on every PR to check the engine
revision, its MIT text and the absence of the old wrapper. This check is a
technical guard, not legal advice.

## Before any external distribution

The [Validate release APK build](../../.github/workflows/build-apk.yml)
workflow stops after the Android build. For a private trial, build the APK on
your own computer with [the local command](../SETUP.md#getting-started).
Publishing a binary in the artifacts of this public repository or on a
browser-based test service, Appetize included, stays postponed until the
checks below.

1. Run the licence check, then generate and archive the inventory of
   dependencies and licences of the deliverable actually distributed (APK,
   AAB or IPA).
2. Keep the MIT notices of `whisper.cpp` and of the model, referenced in
   `packages/ponderin_whisper/THIRD_PARTY_NOTICES.md`, with the deliverable's
   legal information.
3. Check the licence again for any new native dependency or any model before
   integration; GPL/AGPL and any unknown licence are blocking without a
   written legal decision.
4. Choose the licence under which the app itself is distributed. The
   repository's own code is under [`LICENSE.md`](../../LICENSE.md) (source
   available, all rights reserved, since 13 December 2026), which covers
   reading the code, not distributing the app.
5. Validate the iOS integration separately before promising local Whisper on
   that platform; the current bridge is Android-only.

## Distribution ban

Do not distribute a binary if the licence check fails, if the MIT notices
cannot be provided, or if the inventory contains a GPL/AGPL or unknown licence
that has not been approved. Internal development builds do not replace this
step.
