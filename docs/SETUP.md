# PonderIn — setup and house rules

How to build, run and test PonderIn, where things are in the repository and
the rules every change follows. The product overview is in the
[README](../README.md).

## Current state of the code

V1 targets a fully offline app, without AI, remote speech, accounts, social
features or subscriptions; FSRS and the hands-free quiz stay. The phone's own
online speech service is only a fallback, with the learner's consent
([decision](decisions/2026-12-24-online-speech-fallback.md)); told to stay
offline for a language installed in it, it needs none
([decision](decisions/2026-12-27-google-offline-engine.md)). V1 lots are
being delivered one by one. The code on `main` still holds the V2 account
implementation (Supabase auth and sync, Edge functions, remote speech), off
in V1 (`AppConfig.accountsEnabled`): a V1 build needs no key. The store SDK (RevenueCat) left the code with V1-05:
see the [decision](decisions/2026-12-19-v1-native-boundary.md). See
[`PROJECT_STATUS.md`](../PROJECT_STATUS.md), the
[release roadmap](release-roadmap.md) and the
[V1 plan](plans/2026-11-29-offline-v1.md).

## Prerequisites

- **Flutter** 3.44.0 or later, with Dart 3.12.0 or later. CI uses Flutter **3.44.9**
  (Dart **3.12.2**). Check both versions with `flutter --version`.
- **Java 17** (the version of CI) and the **Android SDK** + `adb` for device
  runs. Android is the V1 delivery target. iOS delivery remains deferred: no
  Mac has validated its build, signing or a device yet, and `Podfile.lock` is
  not versioned until a Mac generates it.
- **libsqlite3** — the test suite runs Drift against the native
  library:
  - Debian/Ubuntu/Mint: `sudo apt install libsqlite3-dev` (CI does this)
  - If your distro's lib isn't found, put `libsqlite3.so` somewhere and
    prefix test runs with `LD_LIBRARY_PATH="$HOME/.local/lib:$LD_LIBRARY_PATH"`
- **Python 3** (`py -3`, `python3` or `python`) for the one-shot generators in
  `tool/seed/` and for `tool/build_release.ps1`, which checks the release
  manifest (no custom link, no store billing: V1-05) and the APK (permissions,
  native SDKs: V1-19) after the build

## Getting started

```bash
git clone --recurse-submodules https://github.com/LampeB/PonderIn.git
cd PonderIn
flutter pub get
```

In an existing clone, run `git submodule update --init --recursive` from the
repository root to install the pinned Whisper engine before building.

V1 needs no key and no configuration file:

```bash
# run on a device/emulator
flutter run

# release APK
flutter build apk --release

# what the APK holds: permissions, native SDKs and libraries, the reminder icon,
# SHA-256
python3 tool/inspect_apk.py build/app/outputs/flutter-apk/app-release.apk --mapping build/app/outputs/mapping/release/mapping.txt
```

On Windows, `tool/build_release.ps1` builds the release APK and runs both
checks; `-Install` then installs it on the connected phone. The first Android
build downloads Gradle, whose SHA-256 is pinned in
`android/gradle/wrapper/gradle-wrapper.properties`: a different file stops the
build. An update of Gradle changes the version and the checksum together, from
the [official list](https://gradle.org/release-checksums/).

Only work on the V2 account code (`AppConfig.accountsEnabled` on), the
account-based Patrol suites and the [staging build](runbooks/recette-staging.md)
need **`.env.json`** at the repo root (gitignored; values from the Supabase
dashboard), passed with `--dart-define-from-file=.env.json`:

```json
{
  "SUPABASE_URL": "https://<project>.supabase.co",
  "SUPABASE_ANON_KEY": "<anon key>"
}
```

Debug builds use the application id `com.lampeb.ponderin.debug`
(suffix), so a debug and a release install can coexist on one phone.

## Tests

```bash
# host suite: unit, widget, data and flow layers
LD_LIBRARY_PATH="$HOME/.local/lib:$LD_LIBRARY_PATH" flutter test
```

The strategy, layers and CI gates are in [`TESTS.md`](../TESTS.md); commands
for every layer (Deno, local Supabase, Patrol E2E; the SQL suite runs in CI) are in
[`tests/README.md`](tests/README.md).

CI runs the host tests on every push and pull request; `build-apk.yml`
(manual dispatch) validates an Android release build without any key and
inspects its APK, which it does not publish.
iOS delivery is deferred.

Discipline: run the suite and read its verdict **before** building or
committing; never chain test, build and commit blindly.

## Repo tour

| Path | What |
|---|---|
| `lib/core/` | languages registry, validators, grammar engine (`grammar/`, `grammar/latin/`) |
| `lib/domain/` · `lib/data/` | entities · Drift DB, DAOs, repositories, sync, `data/seed/` (StarterSeeder) |
| `lib/presentation/` | Riverpod providers + screens |
| `lib/services/` | quiz orchestration (VoiceTurnMachine, AudioDirector) + speech (SttRace engines) |
| `assets/seed/` | starter curriculum: `vocab/registry.json` + `vocab/lang/<code>.json` layers, `grammar/<lang>/rules.json` |
| `assets/translations/` | 7 UI locales (flat dotted keys) |
| `supabase/` | SQL migrations and Edge functions; hosted activation is a separate operation |
| `docs/` | all plans & design docs (see below) |
| `tool/seed/` | one-shot content generators · `test/` mirrors lib layout |

## Where to read next

- **[`PROJECT_STATUS.md`](../PROJECT_STATUS.md)** — current delivery status,
  known gaps and next steps. Read this first.
- **[`design/v3-card-trail.md`](design/v3-card-trail.md)**
  — the active V3 slice: what the app shows today. The visual target is the
  [pond charter](design/charte-etang.md).
- **[`README.md`](README.md)** — documentation portal and status of
  active versus historical plans.
- `docs/design/map/app-map.md` — decisions per area, with decided/proposed/open
  status. Keep it updated with every decision.
- `docs/content-roadmap.md` + `docs/seed-content-authoring.md` — the
  content pipeline (orderable units U1-U9, format contracts). Content
  is generated via the `seed-content` skill / `seed-content-author`
  agent (`.agents/skills/seed-content`), one unit per run, gate green.
- Task tracking lives in a private board outside the repository (owner
  only).
  Documentation stays in the repository-root Obsidian vault (Markdown + Git);
  GitHub hosts code, pull requests and CI. Do not duplicate this backlog as
  GitHub issues.

## House rules

- **Never rename a `seed_id`** (list or concept) — seeded rows and
  grammar prerequisites reconcile by these ids.
- **Voice changes go through the seams**: `VoiceTurnMachine`,
  `AudioDirector`, `SttRace` — never ad-hoc audio/STT calls in screens.
- New curriculum content must pass the validity gate and follow the
  style rule: every example sentence must be usable in real travel /
  conversation.
- Multi-language by design: nothing ships Korean-only by accident;
  every feature states its story for all studyable pairs.
- **Documentation is a contract:** read [`PROJECT_STATUS.md`](../PROJECT_STATUS.md)
  and the matching active spec through [`README.md`](README.md)
  before making a material product or technical decision. If the decision is
  absent or ambiguous, ask the product owner, then document the answer.
- **Install the documentation guard after cloning:**
  `powershell -ExecutionPolicy Bypass -File tool/install-git-hooks.ps1`.
  It rejects code/configuration commits that omit a documentation update and
  checks local Markdown links.
- **Every pull request** follows the [validation process](pr-validation.md):
  CI green and independent agent reviews before merging.
