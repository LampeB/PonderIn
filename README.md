<p align="center">
  <img src="docs/media/ponderin-banner.jpg" alt="Ponderin" width="100%">
</p>

> Offline-first language-learning app built with Flutter. **Side project in active development**, built solo with AI agents under strict quality gates.

[![Tests (unit + widget + integration)](https://github.com/LampeB/PonderIn/actions/workflows/test.yml/badge.svg?branch=main)](https://github.com/LampeB/PonderIn/actions/workflows/test.yml)

<!-- TODO: add 2-3 screenshots or a short GIF here, e.g. docs/media/home.png -->

## At a glance

Ponderin is a personal project by [Thomas Cathala](https://www.linkedin.com/in/thomascathala), Senior Quality Engineer. Beyond the product itself, it is a playground for **quality engineering on an AI-built codebase**.

- **Product:** FSRS spaced repetition; flashcard, typed, voice and hands-free quizzes; an on-device speech-recognition race (system recognizer, Whisper, ElevenLabs) with TTS; a seeded curriculum and a per-language grammar engine; offline-first Drift/SQLite storage with Supabase sync. Current focus pairs: FR→KO, EN→KO and KO→FR.
- **Test pyramid:** 1,569 host tests at the last full run (unit, widget, in-memory SQLite integration) with 78.7% line coverage, a seed-content validity gate, Android E2E suites with Patrol, and deterministic speech simulation so voice flows stay testable in CI.
- **Quality gates:** host tests on every push and pull request; a pull-request validation gate (policy checks, static analysis, tests) plus four independent read-only AI reviewers (product & contract, code quality & architecture, correctness & tests, security & delivery) before anything reaches `main`; release-build validation and an E2E workflow on an Android emulator.
- **AI-assisted, human-owned decisions:** Claude Code and Codex agents work under [`AGENTS.md`](AGENTS.md). Documentation is the contract, material decisions are asked rather than invented and recorded in [`docs/decisions/`](docs/decisions/), and a pre-commit guard rejects code changes that come without matching documentation.

**Status:** the V3 slice is delivered (auth → daily path → lesson → flashcards or hands-free → summary); the V0 daily-loop exit criteria are still open. See [`PROJECT_STATUS.md`](PROJECT_STATUS.md) (in French) for details.

---

## Developer guide

Package name: `vocab_kr`.

Multi-language vocabulary & grammar learning app (Flutter). Originally
French↔Korean, now generalized: any ordered pair among **fr · en · it ·
de · es · ko**, with FSRS spaced repetition, voice quizzes (on-device
STT race + TTS), a seeded starter curriculum and a per-language grammar
engine.

**Stack:** Flutter/Dart · Riverpod · go_router · Drift (SQLite) ·
Supabase (auth, sync, edge functions) · easy_localization (7 UI
locales) · fl_chart · Patrol (E2E).

## Prerequisites

- **Flutter** ≥ 3.44.0 with Dart ≥ 3.12.0. CI uses Flutter **3.44.9**
  (Dart **3.12.2**). Check both versions with `flutter --version`.
- **Android SDK** + `adb` for device runs. iOS delivery remains deferred.
- **libsqlite3** — the test suite runs Drift against the native
  library:
  - Debian/Ubuntu/Mint: `sudo apt install libsqlite3-dev` (CI does this)
  - If your distro's lib isn't found, put `libsqlite3.so` somewhere and
    prefix test runs with `LD_LIBRARY_PATH="$HOME/.local/lib:$LD_LIBRARY_PATH"`
- `python3` only if you touch the one-shot generators in `tool/seed/`

## Getting started

```bash
git clone --recurse-submodules https://github.com/LampeB/PonderIn.git
cd PonderIn
flutter pub get
```

In an existing clone, run `git submodule update --init --recursive` from the
repository root to install the pinned Whisper engine before building.

Create **`.env.json`** at the repo root (gitignored — ask a teammate or
take the values from the Supabase/RevenueCat dashboards):

```json
{
  "SUPABASE_URL": "https://<project>.supabase.co",
  "SUPABASE_ANON_KEY": "<anon key>",
  "REVENUECAT_API_KEY": "<key>"
}
```

⚠️ Every run/build needs `--dart-define-from-file=.env.json`. Without
it the app compiles with a placeholder Supabase URL and login fails
with a network error (errno 7).

```bash
# run on a device/emulator
flutter run --dart-define-from-file=.env.json

# release APK
flutter build apk --release --dart-define-from-file=.env.json
```

Debug builds use the application id `com.vocabkr.vocab_kr.debug`
(suffix), so a debug and a release install can coexist on one phone.

## Tests

```bash
# host suite (unit + widget + integration; latest results in PROJECT_STATUS.md)
LD_LIBRARY_PATH="$HOME/.local/lib:$LD_LIBRARY_PATH" flutter test
```

- The **seed validity gate** (`test/seed/seed_catalog_validity_test.dart`)
  enforces the content contracts; grammar rules carry `test_vectors`
  executed against their language module.
- **E2E** (Patrol on an Android emulator) is available through the manual
  `workflow_dispatch` workflow in `.github/workflows/e2e.yml`; config in
  `patrol.toml`.
- CI runs the host tests on pushes and pull requests. `e2e.yml` accepts manual
  dispatch after Supabase activation. `build-apk.yml` validates an Android
  release build with `.env.json` from repository secrets. Use the local command
  above for a private APK. iOS delivery is deferred until the Xcode archive,
  signing and device testing have been validated.

Discipline: run the suite and read its verdict **before** building or
committing — never chain test+build+commit blindly.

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

- **[`PROJECT_STATUS.md`](PROJECT_STATUS.md)** — current delivery status,
  known gaps and next steps. Read this first.
- **[`docs/design/v3-sentier-de-cartes.md`](docs/design/v3-sentier-de-cartes.md)**
  — the active V3 slice: source of truth for its visual language and scope.
- **[`docs/README.md`](docs/README.md)** — documentation portal and status of
  active versus historical plans.
- `docs/design/map/app-map.md` — decisions per area, with decided/proposed/open
  status. Keep it updated with every decision.
- `docs/content-roadmap.md` + `docs/seed-content-authoring.md` — the
  content pipeline (orderable units U1-U9, format contracts). Content
  is generated via the `seed-content` skill / `seed-content-author`
  agent (`.agents/skills/seed-content`), one unit per run, gate green.
- Task tracking lives on the Notion board **“VocabApp — Tasks”**.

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
- **Documentation is a contract:** read [`PROJECT_STATUS.md`](PROJECT_STATUS.md)
  and the matching active spec through [`docs/README.md`](docs/README.md)
  before making a material product or technical decision. If the decision is
  absent or ambiguous, ask the product owner, then document the answer.
- **Install the documentation guard after cloning:**
  `powershell -ExecutionPolicy Bypass -File tool/install-git-hooks.ps1`.
  It rejects code/configuration commits that omit a documentation update and
  checks local Markdown links.
