# Ponderin

Language-learning app (Flutter), being rebuilt as an offline-first V1 (see
[Status](#status)): vocabulary and grammar, with
free word lists for any pair among **fr · en · it · de · es · ko** and a
guided curriculum for the six V1 directions among fr, en and ko (content
still in progress), FSRS spaced repetition, hands-free voice quizzes (speech
recognition and text-to-speech) and a grammar engine per language.

> **En bref (FR) :** application Flutter d'apprentissage des langues, en
> cours de refonte vers une V1 hors ligne, construite avec des agents IA sous des garde-fous qualité
> stricts. La démarche de test est résumée dans [`TESTS.md`](TESTS.md) et le
> tableau de bord des tests est prévu chaque nuit (première publication le
> 5 décembre 2026).

## Quality and tests

Ponderin is a side project built with AI agents (Claude Code, Codex). The
human role is to own the plan, the decisions and the quality bar:

- **two test pyramids**, app and backend: ~1,900 Flutter and Deno tests per
  run (5 December 2026), plus the SQL and local Supabase layers;
- a **90 % coverage floor** enforced in CI, and a **catalogue of V1
  behaviours** checked on every PR, where no high-risk behaviour is currently
  marked untested (CI ceiling at 0);
- a **merge rule of four independent AI reviewer profiles** (product, code
  quality, correctness, security) on Claude and Codex, two clean passes in a
  row on the same commit, recorded
  in a review table that a CI check reads since 5 December (its status and
  how consistently the rule was applied are in [`TESTS.md`](TESTS.md#4-ai-review-loop-four-independent-agents));
- a **test dashboard** scheduled every night (first publication on
  5 December 2026).

| | |
|---|---|
| Test strategy | [`TESTS.md`](TESTS.md) |
| Live test dashboard | <https://lampeb.github.io/PonderIn/tests/> |
| PR review process | [`docs/pr-validation.md`](docs/pr-validation.md) · example: [PR #81](https://github.com/LampeB/PonderIn/pull/81) |
| Decision log | [`docs/decisions/`](docs/decisions/README.md) |

## Status

V1 targets a fully offline app, without AI, remote speech, accounts, social
features or subscriptions; FSRS and the hands-free quiz stay. This separation
is not implemented yet; V1 lots are being delivered one by one. The code on
`main` still holds the broader implementation (Supabase auth and sync, Edge
functions, remote speech, purchases). See
[`PROJECT_STATUS.md`](PROJECT_STATUS.md), the
[release roadmap](docs/release-roadmap.md) and the
[V1 plan](docs/plans/2026-11-29-offline-v1.md).

**Stack:** Flutter/Dart · Riverpod · go_router · Drift (SQLite) ·
Supabase (auth, sync, Edge functions) · easy_localization (7 UI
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

Create **`.env.json`** at the repo root (gitignored; take the values from the
Supabase and RevenueCat dashboards):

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
# host suite: unit, widget, data and flow layers
LD_LIBRARY_PATH="$HOME/.local/lib:$LD_LIBRARY_PATH" flutter test
```

The strategy, layers and CI gates are in [`TESTS.md`](TESTS.md); commands
for every layer (Deno, local Supabase, Patrol E2E; the SQL suite runs in CI) are in
[`docs/tests/README.md`](docs/tests/README.md).

CI runs the host tests on every push and pull request; `build-apk.yml`
(manual dispatch) validates an Android release build with `.env.json` from repository secrets.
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
- Task tracking lives in a private Notion board
  ([VocabApp — Tasks](https://app.notion.com/p/f2af1e16ae5e41468d600fd8a98fa0b9), owner only).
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
- **Documentation is a contract:** read [`PROJECT_STATUS.md`](PROJECT_STATUS.md)
  and the matching active spec through [`docs/README.md`](docs/README.md)
  before making a material product or technical decision. If the decision is
  absent or ambiguous, ask the product owner, then document the answer.
- **Install the documentation guard after cloning:**
  `powershell -ExecutionPolicy Bypass -File tool/install-git-hooks.ps1`.
  It rejects code/configuration commits that omit a documentation update and
  checks local Markdown links.
