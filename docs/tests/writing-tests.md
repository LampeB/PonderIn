# Writing tests in PonderIn

> **Audience:** a developer *or an LLM agent* that turns a feature spec (Notion
> ticket, design doc) + the codebase into runnable tests. This is the *how-to*.
> For the current inventory of what already exists, see [`docs/tests/README.md`](README.md).
>
> **Golden rule for the generating agent:** produce tests that read like the spec.
> Express behaviour in **given / when / then** steps and **stable widget keys** —
> never localized text, never raw coordinates. If a needed step or key doesn't
> exist yet, *add it to the shared library* (and the app) rather than inlining
> ad-hoc taps in a scenario. A scenario file should contain almost no Patrol API
> calls — only `Steps` calls.

---

## 1. The test pyramids

PonderIn has **two pyramids**: one for the Flutter app and one for the
backend (Supabase: migrations, row-level security, SQL functions, Edge
functions). Each pyramid goes from the cheapest layer at the bottom to the
heaviest at the top. Decide the **lowest layer that can prove the behaviour**:
most behaviour is provable well below a device or a running server. Each layer
has a short code, used in [test-scenarios.md](test-scenarios.md) and in the
first comment line of each test file (`// Layer U — …`).

Every layer has a **target** and a **CI floor**. Targets were set by Thomas on
2 December 2026; the [front + back test plan](../plans/2026-12-02-test-pyramid-front-back.md)
delivers the missing layers and measurements one PR at a time.

### 1.1 Coverage rules

- **No target below 90 %.** The global line-coverage floor of the app is
  **90 %** (layers U, W, D and F together, see *Coverage floor* below).
- **Bottom layers are measured in lines covered, per folder of code**, not per
  folder of tests: a Widget test also runs domain code. App: `lib/domain` +
  `lib/core` (U, 95 %), `lib/services` (U, 90 %: audio, speech, quiz
  orchestration, notifications, purchases), `lib/presentation` (W),
  `lib/data` (D). `lib/app.dart` and `lib/main.dart` (startup and routing,
  proven by Flow tests) have no folder target: they count in the global
  floor, and in the screens of feature 3 (startup) for the line coverage by
  feature. Backend:
  `supabase/functions/_shared/` (B1), all the files of each function's own
  folder for the functions listed in
  `supabase/functions/deployable-functions.json` (B2: `index.ts`, `handler.ts`
  and helpers such as `seed-audio-publish/authorization.ts`), the statements of
  SQL functions (B3).
- **Top layers are measured as lists, targeted at 100 %.** A journey, a
  screen, a table or an Edge function either has its test or it does not. The
  list lives in this documentation. While a list is incomplete, its CI floor is
  *no item leaves*: an item that has its test keeps it. Once the list is
  complete, the floor is **100 %**, because any lower floor would let one item
  drop out silently. Example: list B2 (see the
  [backend inventory](backend-inventory.md#1-edge-functions-list-b2-target-77))
  is complete since lot S1, so its floor is 7/7.
- **Critical files: target 100 %, CI floor 95 % per file.** A short list of
  files whose every line matters, checked file by file. The list lives in
  the [backend inventory](backend-inventory.md#4-critical-files) (app and backend files).
  This floor stays at 95 % even when a file reaches 100 %.
- **Line floors only go up.** For line targets only, except critical files
  (fixed 95 % floor), a layer below its target gets a floor of *measured − 0.5
  point*, raised by each lot until it reaches the target; a layer at or above
  its target gets a floor equal to the target. *To measure* means CI
  does not report that number yet. For the app, this rule applies per
  feature (next point); for the backend, per layer.
- **App targets are per feature** ([Thomas's decision of 6 December 2026](../decisions/2026-12-06-coverage-by-feature.md); it
  adds to the global 90 % line floor, which stays, and replaces his decision
  of 5 December to keep that global floor alone). Each
  feature of the [behaviour catalogue](behaviours.md) (a `## n.` section)
  has at least **90 % of its behaviours covered**; CI blocks a PR below that
  (`tool/check-behaviours.ps1`, see [The CI check](behaviours.md#the-ci-check)).
  The lines of each feature's code, listed in
  [`feature-code.toml`](feature-code.toml), are covered at **95 %** for its
  logic (`lib/domain`, `lib/core`) and **90 %** for its services
  (`lib/services`), screens (`lib/presentation`) and data (`lib/data`).
  `tool/feature_line_coverage.py` prints these numbers in the CI summary;
  they are displayed only, and become blocking once the gaps are closed
  (the step already fails on a missing report or on a map that names a file
  no longer in `lib/`).
- **Today CI enforces the global app floor** (90 %, below) and, since lot S1,
  the B1 and B2 line floors (90 %, each function included), the 95 % floor of
  the backend critical files and list B2 (7/7), with
  `tool/check-deno-coverage.py`. Since lot S2a it also enforces three B3
  lists: the access matrix (`supabase/tests/access_matrix.sql`), the replay
  of every migration and a test for every SQL function that the app, an Edge
  function or an E2E tool calls (`tool/test_backend_lists.py`). Since lot
  S2b it enforces the 90 % statement floor of the PL/pgSQL functions, all
  together and each one (`tool/check-sql-coverage.py`). The other
  floors on this page are targets; the rest of lot S2 adds the other backend
  lists of the [backend inventory](backend-inventory.md). For the app, CI
  also enforces 90 % of behaviours covered in every feature of its
  [catalogue](behaviours.md), the main measure of the app, and displays the
  line coverage of every feature (previous point).

### 1.2 App pyramid (Flutter)

| # | Layer (code) | Proves | Runs on | Folder | When CI runs it | Target | CI floor today |
|---|---|---|---|---|---|---|---|
| 1 | **Unit** (`U`) | one class or usecase in isolation: logic, FSRS, validation, serialization; also the seed content gates | host (Dart VM) | `test/unit/`, `test/seed/` | every PR | 95 % of `lib/domain` + `lib/core` lines; 90 % of `lib/services` lines | global floor; per feature displayed (`tool/feature_line_coverage.py`), blocking once the gaps are closed |
| 2 | **Widget** (`W`) | one screen or component on its own: what it shows, its states, its callbacks | host | `test/widget/` | every PR | 90 % of `lib/presentation` lines | global floor; per feature displayed (`tool/feature_line_coverage.py`), blocking once the gaps are closed |
| 3 | **Data** (`D`) | a repository or DAO against a real **in-memory SQLite**, with a fake remote | host | `test/integration/` | every PR | 90 % of `lib/data` lines (without generated code and Drift tables) | global floor; per feature displayed (`tool/feature_line_coverage.py`), blocking once the gaps are closed |
| 4 | **Flow** (`F`) | the whole app on the host, without device or network, across several screens | host | `test/flows/` | every PR | 100 % of the V1 journeys have a Flow test | no CI check; review rule: the journeys in [the tests README](README.md#flow-layer) keep their test |
| 5 | **Device E2E** (`E`) | a real journey on an emulator, offline for V1 | device/emulator | `patrol_test/` | Android nightly + on demand; iOS weekly (proposed, to discuss with lot E of the [behaviour plan](../plans/2026-12-02-tests-by-behaviour.md)) | 100 % of the 2–3 critical journeys, green three nights in a row | 8 suites with no account, and the offline suite (§2.10): [E2E suites of V1](../nightly-e2e.md) |
| 6 | **Golden** (`G`) | every screen of the V1 journeys matches a reference capture, at 3 screen sizes, light and dark | host (Linux only) | `test/golden/` | PRs that touch the app, its assets or the golden tests, nightly, and on demand (`golden.yml`) | 100 % of the V1 journey screens × 3 sizes × 2 themes (set on 2 December) | 45 screens, 270 captures, every feature of the catalogue; dialogs not captured yet (§5.1) |

Global line-coverage floor (U + W + D + F): **90 %**, enforced today by
`tool/check-coverage.ps1`.

The Golden layer is described in [§5.1](#51-golden-layer-testgolden).
*Planned* layers do not exist yet. Flow tests launch the whole app through
`test/helpers/flow_app.dart` (`launchFlowApp`, `tapFlow`, `pumpUntilFound`); see
[the tests README](README.md#flow-layer).
The Patrol suites at the root of `patrol_test/` and those of `offline/` need no
account; those of `accounts/` do, and stay outside V1.

### 1.3 Backend pyramid (Supabase)

| # | Layer (code) | Proves | Runs on | Folder | When CI runs it | Target | Today |
|---|---|---|---|---|---|---|---|
| B1 | **Server unit** (`SU`) | pure logic shared by the Edge functions: request limits, provider gate, audio helpers | Deno | `supabase/functions/_shared/*_test.ts` | every PR (`PR / Provider boundaries`) | 90 % of `_shared/` lines | 97.2 % (floor 90 % in CI) |
| B2 | **Edge function** (`SF`) | each function's own code with fake providers (AI, audio): its expected outcomes (accepted with the right credential and refused without it; 410 for a retired endpoint) | Deno | `supabase/functions/_shared/*_test.ts` (same folder as B1) | every PR | 100 % of the functions (7/7) have a test; 90 % of their own code | 7/7 (see the [backend inventory](backend-inventory.md#1-edge-functions-list-b2-target-77)); 94.7 %, each function at least 90.5 % (floor 90 % in CI) |
| B3 | **Database** (`SD`) | row-level security, privileges, quotas, SQL functions, migrations replayed and upgraded, concurrent access | disposable PostgreSQL 16 with the `plpgsql_check` profiler (Supabase `auth` and `storage` imitated by `security_bootstrap.sql`) | `supabase/tests/` | every PR | see the list below | 35 B3 files at the root of `supabase/tests/` (31 SQL including the bootstrap and setup scripts, 3 shell, 1 Python; `local_stack.py` beside them is B4) plus `fixtures/`; access matrix, migrations and called SQL functions at 100 % (lists checked in CI); PL/pgSQL statements 98.0 %, each function ≥ 90 % (floor 90 %) |
| B4 | **Local Supabase** (`SL`) | the same rules on the real stack: real auth, storage, REST API and Edge runtime (`supabase start`) | the Supabase CLI stack (Docker) started by `tool/local-supabase.py` | `supabase/tests/local_stack.py` | PRs that touch `supabase/`, `lib/data/` or the stack's tooling (step of `PR / Provider boundaries`), and nightly (`local-supabase-nightly.yml`) | see the list below | every account journey, 1/1 bucket and `storage.buckets`, 7/7 functions, sensitive REST rules (bucket and function lists checked at run time; case count in the job summary) |
| B5 | **Contract** (`SC`) — *planned* | the Dart remote datasources against the local Supabase: a renamed column or policy breaks CI | Docker in CI | to create | PRs that touch `supabase/` or `lib/data/`, and nightly | 100 % of the public methods of the Dart remote datasources | none (datasources are only tested against fakes) |
| B6 | **Backend E2E** (`SE`) | a full journey with real accounts on a device | device/emulator | `patrol_test/accounts/` | V2 | deferred to V2 | by hand, fails while V1 has no account |

**B3 targets** (every PR):

| Target | CI floor |
|---|---|
| Each (table, operation, profile) has a test of its expected outcome, allowed or refused. Operations: select, insert, update, delete. Profiles: anonymous, other user, owner, service role | 100 % (list) |
| Each SQL function called by the app or by an Edge function has at least one test | 100 % (list) |
| Statement coverage of the PL/pgSQL functions, measured with the `plpgsql_check` profiler, all together and each one | 90 % |
| Each migration is replayed from scratch, and the upgrade from the last production version is tested | 100 % (list) |

**B4 targets** (PRs that touch the backend, and nightly):

| Target | CI floor |
|---|---|
| Each account journey used by the app (sign-up, sign-in, expired token, sign-out) | 100 % (list) |
| Each storage bucket, with an allowed and a refused access | 100 % (list) |
| Each Edge function called through the real stack with its expected outcome: accepted with the right credential (user token, or service key for `seed-audio-publish`) and refused without it; 410 for `elevenlabs-proxy`, a retired endpoint | 100 % (7/7) |
| The most sensitive B3 rules (another user's data) replayed through the real API | 100 % (list) |

B4 and B5 are list targets only: the code they run is already counted in B3 and
in the app coverage.

B1 and B2 tests share `supabase/functions/_shared/`. Each Deno test file states
its layer on its first line (`// Layer SU — …` or `// Layer SF — …`), like the
app tests. This line only classifies tests (for the
[backend inventory](backend-inventory.md) and reviews); coverage stays
measured per folder of code. Test helpers in `_shared/` are named
`*_fixture.ts` (today `redirect_fixture.ts`) and are not counted in B1.

### 1.4 Rules

- **Lowest layer first.** Scoring/validation/FSRS/serialization → **U**.
  "Saving X then reading it back returns Y", streams, soft-delete, cascade →
  **D**. "This screen shows the right label/state/button" → **W**. "The learner
  picks a direction, studies, sees the result and the history" → **F**. "This
  user cannot read another user's list" → **B3**, then **B4** for the sensitive
  cases.
- **One V1 journey = one Flow test.** Only the most critical journeys also get a
  **Device E2E** test.
- **Golden stays at the top.** It checks how screens look and never replaces a
  Widget test. A new screen in a V1 journey gets its captures in the same PR
  (§5.1).
- **Behaviours first.** The main measure is the
  [V1 behaviour catalogue](behaviours.md): one action, one observable result,
  at least one test. A test that proves a behaviour is cited in the catalogue's
  Proof column (`dir/file#title fragment`, or `patrol_test/file#title fragment`
  for an emulator test); change the row's status in the
  same PR. What only a phone can prove is recorded in the
  [acceptance sheet](v1-acceptance.md) and cited from there. A proof above the behaviour's lowest pyramid level says what it adds
  right after its reference, "(part: …)" or "(revalidation: …)" (French "(partie : …)" and
  "(revalidation : …)" until 12 December 2026; see
  "Level" in the catalogue). `tool/check-behaviours.ps1` checks every citation in CI.
- **Coverage floor.** Layers U, W, D and F count toward one global line-coverage
  floor, measured without generated code (`*.g.dart`, `*.freezed.dart`) and
  Drift table classes (`lib/data/datasources/local/tables/`, read only by the
  generator and never run) by `tool/check-coverage.ps1`. Files that no test
  imports are absent from the report and do not count yet.
- **Every test can fail.** A test under `test/` or `patrol_test/` calls a
  check: `expect`, `expectLater`, `expectAsync…`, `verify…`, `fail`, a Patrol
  `waitUntilVisible` / `waitUntilExists`, or a helper or step whose body
  does. A matcher such as `throwsA` counts only inside `expect`, and a local
  function counts only if the test or helper calls it or passes it by name
  (`cases.forEach(checkCase)`, `run(onDone: checkCase)`). An empty test
  fails.
  No file of these folders holds a check that is always true, even in a
  helper or in code that never runs: no `expect(true, …)`,
  `expect(false, …)`, `expect(null, …)`, nor `expect(x, x)` when `x` calls
  nothing (`expect(f(), f())` compares two runs and is allowed).
  `tool/check_empty_tests.py` enforces it on every PR, with no allow list;
  its limits (helpers matched by name only, a test that only checks a fake
  object) are in the script's header
  ([decision of 9 December 2026](../decisions/2026-12-09-tests-qui-peuvent-echouer.md)).
- **A list item leaves only on purpose.** Removing a journey, screen, table,
  function or method from a list must be said in the PR.

A spec usually decomposes into **several** tests across layers. Prefer many
small U/W/D tests, one Flow test per journey, and few E2E tests.

---

## 2. E2E (Patrol) — the main event

### 2.1 Anatomy of a scenario

Every scenario at the root of `patrol_test/` (the offline suite is in §2.10) is one `isolatedPatrolTest(...)` with three readable phases. Example
([`patrol_test/quiz_test.dart`](../../patrol_test/quiz_test.dart)):

```dart
// One-line description of the behaviour being proven.
isolatedPatrolTest('Voice — all answers correct → 100%',
    timeout: const Timeout(Duration(minutes: 3)), ($) async {
  final app = Steps($);
  addTearDown(() => cleanupAfterTest($)); // always clean up seeded data

  await app.given.appOpen();
  await app.given.aListWithOneWord(name: _list, french: _fr, korean: _ko);
  await app.given.theLearnerWillAnswerCorrectly();

  await app.when.opensStartASession();
  await app.when.choosesLanguage('ko');
  await app.when.choosesList(_list);
  await app.when.choosesQuizType(Quiz.voice);
  await app.when.startsTheSession();
  await app.when.answersEachCardByVoice();

  await app.then.sessionScoreIs(percent: 100);
});
```

Rules:
- **`final app = Steps($);`** then read top-to-bottom: `given.*` (preconditions),
  `when.*` (actions), `then.*` (assertions). Don't interleave them.
- **Timeout: 3 minutes per scenario**, including baseline preparation and the
  test body. `isolatedPatrolTest` uses this default for new scenarios. Build and
  emulator startup are outside this timeout.
- **Always prepare a verified baseline** — use `isolatedPatrolTest`, which resets
  the app to its state just after installation before launching it. Then call
  `given.appOpen()` and the scenario's explicit `given.*`
  fixtures. Register `addTearDown(() => cleanupAfterTest($))` for best-effort
  cleanup; teardown is never the isolation guarantee (§2.9).
- One comment line above the `patrolTest` saying *what user behaviour* it proves.
- Keep the body to `Steps` calls. No `$(...).tap()` in a scenario file.
- **Never put `/` in a `patrolTest` name.** The Android Test Orchestrator names
  a per-test output file after the description, so a path separator crashes the
  whole run (`Total: 0`, `IllegalArgumentException` in `makeFilename`). Use `-`,
  `,`, or "and" instead (e.g. `email-password`, not `email/password`).

### 2.2 The step library — your vocabulary

All steps of V1 live in [`patrol_test/helpers/steps.dart`](../../patrol_test/helpers/steps.dart),
grouped `given` / `when` / `then`. Each does **one** thing and is named for it.

**given (preconditions)**
| Step | Effect |
|------|--------|
| `given.appOpen()` | Launch the app and wait for its home screen, on a new local profile. Once per scenario. |
| `given.aListWithOneWord({name, french, korean})` | Create a fresh list with exactly one FR/KO word (deletes any stale list of the same name first). Seeded via the provider layer (fast; skips the add-word dialog). |
| `given.theLearnerWillAnswerCorrectly()` | Script the STT simulator so every spoken answer matches the card. |
| `given.theLearnerWillAnswerIncorrectly()` | Script the STT simulator so every spoken answer is wrong. |
| `given.aCleanSlate()` | Delete **all** the lists via the data layer (fast; no UI). Call right after `appOpen()`. |
| `given.noListNamed(name)` | Delete only the lists named `name` (narrower than `aCleanSlate`). |

**when (actions)**
| Step | Effect |
|------|--------|
| `when.opensStartASession()` | Tap the raised centre **Study** nav button → Start-a-session screen. |
| `when.choosesLanguage(targetLanguage)` | Pick the target language (`'ko'` for a French → Korean list), which opens the list section. |
| `when.choosesList(name)` | Pick the list to study by name. |
| `when.choosesQuizType(Quiz mode)` | Pick `Quiz.voice` / `.flashcard` / `.typing` / `.handsFree`. |
| `when.startsTheSession()` | Tap **Commencer** (grants the mic on real-STT runs). |
| `when.answersEachCardByVoice()` | Tap the mic, then Continue on the verdict, for each card until the summary. |
| `when.answersEachCardAsKnown()` | Flashcards: flip + grade every card "Je savais". |
| `when.answersEachCardAsForgotten()` | Flashcards: flip + grade every card "À revoir". |
| `when.typesCorrectAnswerForEachCard(word)` | Typing: enter `word` + validate on every card. |
| `when.typesWrongAnswerForEachCard()` | Typing: enter a deliberately wrong answer on every card. |

**then (assertions)**
| Step | Effect |
|------|--------|
| `then.verdictIsCorrect()` | The verdict says *correct*: on a card, which fills the page in Hands-free. |
| `then.verdictIsWrong()` | The verdict says *wrong*, in the same places. |
| `then.sessionScoreIs(percent: n)` | The session ended and the summary shows `n %`. |

**Enums** (in `steps.dart`; names mirror the app enums so they map to keys):
- `Quiz { voice, flashcard, typing, handsFree }` ↔ `QuizMode` in `lib/presentation/providers/quiz/quiz_provider.dart`
- `Dir { frToKo, koToFr, both }` ↔ `QuizDirectionChoice` (no `choosesDirection` step yet — see §2.6)

### 2.3 Widget keys — your selectors

Defined once in [`lib/core/widget_keys.dart`](../../lib/core/widget_keys.dart) and
referenced by both the app and the steps. **Select by these, never by text**
(text is localized and changes). In the app a widget gets one via
`key: const ValueKey(WidgetKeys.xxx)`; in a step via
`find.byKey(const ValueKey(WidgetKeys.xxx))`.

| Key | Where |
|-----|-------|
| `navStudy` (`nav.study`) | raised centre Study nav button |
| `startSessionStart` (`ss.start`) | "Commencer" button |
| `startQuizType(modeName)` (`ss.quiz.<mode>`) | quiz-type tile |
| `startDirection(dirName)` (`ss.dir.<dir>`) | direction tile |
| `startCount(n)` (`ss.count.<n>`) | card-count chip |
| `micButton` (`mic_button`) | voice mic |
| `voiceReveal`, `voiceKeyboard` | voice study controls |
| `cartesCard` | flashcard (tap to flip) |
| `gradeAgain`, `gradeKnew` | flashcard grade buttons |
| `ecrireInput`, `ecrireValidate` | typing field + validate |
| `feedbackCorrect`, `feedbackWrong`, `feedbackContinue` | verdict: on a card, which fills the page in Hands-free |
| `hfRepeat`, `hfSkip`, `hfPause`, `hfResume`, `hfQuit` | hands-free controls, and those of its pause |
| `summary` | end-of-session summary scaffold |
| `summaryToStudy`, `summaryKnown`, `summaryDive` | its two lists of words, and the dive into the missed ones |
| `todayDive` | the dive into the words of the session that Today offers |
| `screenDive`, `diveSurface`, `diveNext` | Dive, its way back up and its main button |
| `diveListen`, `diveListenExample`, `diveInput`, `diveCheck`, `diveVerdict`, `diveRetry` | the voice, the written check and the new read of Dive |

### 2.4 STT simulation — deterministic voice

Real microphones don't exist in CI. [`SttSimulator`](../../lib/core/stt_simulator.dart)
makes voice/hands-free deterministic. Because Patrol runs the test and the app in
the **same isolate**, a step sets the outcome at runtime:
`given.theLearnerWillAnswerCorrectly()` sets `SttSimulator.mode = 'correct'`.

- Seeded from the `SIMULATE_SPEECH` build define; overridden per-scenario by the
  `given` step.
- `''` (production) = real on-device STT.
- **Real-STT** behaviour (timeout/retry/"pas entendu", not heard) is exercised **manually**
  on a device — don't write CI scenarios for it (leave the simulator off, i.e.
  call no `given.theLearnerWillAnswer…`).

### 2.5 Build defines (set by env files / CI)

| Define | Purpose |
|--------|---------|
| `SIMULATE_SPEECH` | seeds `SttSimulator` (`correct` in CI) |
| `TEST_LOCALE` | forces app locale (CI emulators default to **English**; set `fr` so French finders/text work) |
| `TEST_MODE` | disables animations & live connectivity for stable, fast tests |
| `TEST_CARD_LIMIT` | shrinks a session to N cards in CI (prod default 20) |

They all come from [`patrol_test/e2e.env.json`](../../patrol_test/e2e.env.json),
locally and in CI; it holds no secret.

### 2.6 Extending the library (do this, don't inline)

When a spec needs something the steps don't cover:

1. **New step** → add a single-purpose method to the right group in `steps.dart`.
   Name it as a sentence fragment (`when.opensTheListEditor()`), select by key,
   `await` any settle, keep it to **one** user-visible action or assertion.
2. **New selector** → add a constant to `WidgetKeys`, wire it in the widget
   (`key: const ValueKey(WidgetKeys.newThing)`), then use it from the step. Adding
   the key to both sides means a rename breaks the build, not a test at runtime.
3. **New precondition data** → prefer seeding through the **provider layer** (like
   `aListWithOneWord`) over driving dialogs; it's faster and less brittle. Always
   pair it with a `delete…`/teardown.
4. Missing axes today, add as needed the same way: `when.choosesDirection(Dir d)`
   (keys exist: `startDirection`) and `when.choosesCardCount(int n)` (keys:
   `startCount`). Direction defaults to both, or to the last one used
   (`when.choosesLanguagePair` picks source to target); for vocabulary, the
   count comes from `TEST_CARD_LIMIT`. The set-up of a lesson chooses nothing in
   advance: a lesson scenario must choose its mode and its count.

### 2.7 CI gotchas the generated tests must respect

- **Locale**: the emulator boots in English. Anything matching French text needs
  `TEST_LOCALE=fr`. Prefer keys to dodge this entirely.
- **Fresh process**: Android Test Orchestrator gives each scenario a new
  process, without wiping the app data; `isolatedPatrolTest` resets the
  database, preferences, app folders and notifications instead. `isolatedPatrolTest` rejects process reuse.
- **Padding**: a session started from Today, from Prepare a session or from the
  button of a list never repeats a card: a one-word list gives one card per direction, and N cards need
  N words. Only Hands-free, in the menu of a list, still repeats a short list
  up to 10 cards. Keep N small in CI (`TEST_CARD_LIMIT`).
- **Per-card cost**: each card is real wall-clock on the emulator (~seconds).
  Don't write 50-card CI sessions — a handful proves the lifecycle.
- **Timeouts**: the loop steps poll a bounded number of iterations and `then`
  waits with a ceiling. Don't add unbounded `while` loops.

### 2.8 Running E2E

```bash
# Local, on a connected device/emulator:
patrol test --target patrol_test/quiz_test.dart \
            --dart-define-from-file=patrol_test/e2e.env.json -d <device-id>

# Cloud (no device): GitHub Actions → "E2E (emulator)" workflow_dispatch.
```
A new `*_test.dart` file at the root of `patrol_test/` must be added to the target list in
[`tool/e2e/matrix.py`](../../tool/e2e/matrix.py) to run in CI; a test fails otherwise.

### 2.9 Test data isolation & cleanup

No scenario inherits the state of another. `isolatedPatrolTest` performs a
verified reset of SQLite (the local profile included), preferences, app folders
and scheduled notifications **before app startup**; a new kind of local storage
must be added to it ([`reset_app.dart`](../../patrol_test/helpers/reset_app.dart)).
Any preparation error fails the scenario. `given.*` then constructs and checks
the requested state. Teardown is best-effort and does not replace preparation.

A scenario with an account goes in `patrol_test/accounts/`, outside V1. It passes
`prepare: accountOf('<stable ID>')`, which also resets its own account on the
server, and is registered in [`scenarios.json`](../../tool/e2e/scenarios.json):
see the [account runbook](../runbooks/e2e-account.md).

### 2.10 Offline suite (`patrol_test/offline/`)

What only a real Android system can prove, with no account and no secret. It
runs on an Android 14 emulator in
[`e2e-offline.yml`](../../.github/workflows/e2e-offline.yml): every night, by
hand, and on the PRs that touch the app or its assets.
[`tool/e2e/run_offline.sh`](../../tool/e2e/run_offline.sh) builds and installs
the app, then starts each test by name in its own process. That lets it
restart the phone between two tests, which `patrol test` cannot do.

- Tests are plain `patrolTest`s, not `isolatedPatrolTest`s: the
  script clears the app data and grants the permissions before each scenario.
- A new test is added to `run_offline.sh`, which names each test it runs and
  stops if the folder holds more or fewer tests than it starts. No comma, quote
  or `/` in its title. A new `*_test.dart` file of the folder is built with the
  others.
- What a test cannot do from inside the phone (lock it, place a call), it asks
  of the script by printing `E2E_PHONE <order>`; the orders are in
  `obey_orders`. Check in the test that the order took effect.
- `works_offline` turns airplane mode on, and `fresh_app` turns it off again.
  `sends_nothing` counts what the app sends with the network on; it needs
  `adb root`, so it stays last. Both run on a second build of the app, without
  `TEST_MODE` ([offline proof](offline-proof.md)).
- The test after a restart never calls `app.main()`: the app arms its
  reminders when it starts, and would hide one lost by the restart.
- The test before it leaves the app, waits for it to stop, then comes back: the
  plugin saves a reminder on disk a moment after arming it, and the end of a
  test kills the app.
- Android saves a permission on disk some seconds after it is granted. A phone
  restarted too soon forgets it and blocks the reminder: the script waits, then
  checks the permission after the restart.
- An app build that fails, and a scenario that fails with no failed Dart test,
  are retried once and shown as retried in the job summary.
- Not covered: a phone whose maker stops background apps, and approximate
  alarms (the script allows exact ones); the microphone and the voice (the
  hands-free answers are simulated and nothing is read aloud).

---

## 3. Unit tests

Pattern (see [`test/unit/quiz/submit_answer_usecase_test.dart`](../../test/unit/quiz/submit_answer_usecase_test.dart)):

- **Hand-write a minimal fake** implementing the dependency interface; capture the
  value passed in (`captured`), stub the rest with `UnimplementedError()`. No mock
  framework.
- A small **`_make…()` builder** to construct entities at a known state with named
  defaults.
- `setUp()` builds the fake + subject. Group related cases with `group(...)`;
  loop over enum values to cover all variants.
- Results use the `Result<T>` sealed type (`Success`/`Failure`,
  `valueOrNull`, `fold`).

```dart
class _FakeRepo implements SomeRepository {
  Captured? captured;
  @override Future<Result<X>> save(X x) async { captured = x; return Success(x); }
  // ── unused stubs ──
  @override Future<Result<Y>> other() async => throw UnimplementedError();
}
```

- **Mock the plugin a test opens, and leave the mock in place.** A service that
  releases a plugin (recorder, player) when its container is disposed calls the
  platform after the last `tearDown`. Without a mock, `MissingPluginException`
  arrives once the test is over. CI then ends with "1 failed" and no test name,
  on some runs only. Set the mock in `setUpAll` and do not remove it: each test
  file runs on its own. Model: `test/unit/speech/whisper_speech_provider_test.dart`.
- **A red run without a test name** is an error that arrives after a test. To
  find the file, add a temporary `test/flutter_test_config.dart` whose
  `testExecutable` calls `tearDownAll(() => Future<void>.delayed(const
  Duration(milliseconds: 500)))` before `testMain`: the late error is then
  reported with its test. Do not commit it.

## 4. Data tests (`test/integration/`)

Pattern (see [`test/integration/vocabulary_repository_test.dart`](../../test/integration/vocabulary_repository_test.dart)):

- Real DB, **in-memory**: `AppDatabase(NativeDatabase.memory())` in `setUp`,
  `db.close()` in `tearDown`.
- A **`_FakeRemote`** implementing the remote datasource, every call returning
  `Success([])`/`Success(data)` — no network.
- Assert via the repository's **streams** (`watchMyLists`, `watchConcepts`) and
  read-backs; assert soft-delete by inspecting raw rows (`isDeleted == true`), and
  that deletes **don't cascade** where the app relies on that.
- Timestamp tests that depend on `updatedAt` changing use a **>1s wait** (the
  column is second-precision).
- A test whose fake server stops answering on purpose, to make a deadline
  strike, gives every deadline **ample room** (2 s in
  `vocabulary_network_deadline_test.dart`): the whole-restore budget, the
  per-page and per-write timeouts (a 500-row page must fit in one), and
  three times that for the test's own outer guard. The deadline must run
  out while the code waits on the silent reply, after every reply and
  SQLite write before it. The test also opens its SQLite database first
  (`_opened`), since the restore budget starts before the file is opened
  and migrated. Deadlines of a few hundred milliseconds ran out early on
  loaded CI runners and made the tests fail now and then.

> On Linux the host suite needs the sqlite native lib on the path:
> `LD_LIBRARY_PATH="$HOME/.local/lib:$LD_LIBRARY_PATH" flutter test`.

## 5. Widget tests

Pattern (see [`test/widget/widgets/mic_button_test.dart`](../../test/widget/widgets/mic_button_test.dart)):

- `tester.pumpWidget(MaterialApp(home: widget))`.
- Find by **type/icon/key/text**; read rendered properties via
  `tester.widget<Material>(...).color`, `tester.getSize(...)`, etc.
- Assert callbacks fire (`var tapped = false; … expect(tapped, isTrue)`).
- For animated widgets, drive them with `isAnimating: false` to test rest states
  deterministically.

Run host tests:
```bash
LD_LIBRARY_PATH="$HOME/.local/lib:$LD_LIBRARY_PATH" flutter test
```

### 5.1 Golden layer (`test/golden/`)

Each file drives V1 journeys with the flow app (`launchFlowApp`, the same
steps as `test/flows/`) and compares the whole screen at each step with a
reference PNG: `test/golden/goldens/<screen>/<size>_<theme>.png`. The screen
name starts with the number of its feature in the
[behaviour catalogue](behaviours.md) (`04-home`); a journey covers several
features, as an E2E does. Helpers: `test/helpers/golden.dart`.

- **Not captured yet: dialogs.** The captures show the full screens and
  two menus or sheets (`07-list-menu`, `04-what-to-study`).
  The form of a new list is captured (`05-new-list`). The other dialogs and
  confirmations (rename or delete a list, edit or delete a word, the sign-out confirmation) have no
  capture: a visual regression there is not caught. The journeys that open
  them are the place to add them.

- **Sizes and themes.** `goldenJourney` declares six tests per journey: small
  phone 320 × 568, phone 393 × 852, tablet 800 × 1280 (logical pixels, device
  pixel ratio 2), each in the light and the dark theme. Call it in a `group`
  that names the journey: the catalogue cites `golden/<file>#<group title>`.
- **Linux is the only reference.** A capture differs slightly from one system
  to another. The captures are written on Linux with the pinned Flutter
  version, by the "Golden captures" workflow started by hand with *update*
  (artifact `golden-captures`, to review and commit), or on a Linux machine
  with `flutter test --tags golden --run-skipped --update-goldens test/golden`.
  Never on Windows or macOS.
- **When they run.** A plain `flutter test` skips them (`dart_test.yaml`, tag
  `golden`), so `test.yml`, `PR / Flutter quality` and the nightly dashboard
  count them as skipped. `golden.yml` runs them: on a PR that touches `lib/`,
  `assets/`, the golden tests, their helpers or the dependencies, every night
  on main, and by hand. Each comparison writes its own test report (artifact
  `test-report-golden`, level `golden`); the nightly dashboard does not read
  it yet, so there a behaviour proved only by a golden test (UI-12) shows as
  not run. On a difference, the artifact `golden-differences` holds the
  reference, the new image and their difference.
- **Revalidations.** The catalogue cites a golden test as the proof of a
  behaviour whose lowest level is the capture itself (UI-12). Elsewhere a
  golden test redoes, on screen, a check made lower down: it is cited with
  `(revalidation: …)` and stays out of the metrics (SETG-01, HOME-11,
  QUIZ-10, HAN-01).
- **Fonts.** The app ships its fonts in `assets/google_fonts/` (V1-07, see
  [bundled fonts](../design/bundled-fonts.md)); the captures use these files
  and fail if a font is still requested from the network. The Material and
  Cupertino icon fonts are loaded too. A character a Latin font lacks falls
  back on the bundled Noto Sans KR, as in the app (`configureBundledFonts`):
  Hangul shows in every style. Emoji (flags of the language picker) have no font in
  the tests and show as boxes; any other box is a defect.
- **Stable captures.** "Reduce motion" is on (the pond's endless ripples
  stop), the text field loses its focus (no blinking cursor). Each `shot`
  names what its screen shows once loaded (`ready`: a list name, a count);
  the capture waits for it and for every loading text and spinner of the app
  to go, then for three identical images in a row. Under a sheet, Prepare
  a session shows its loading text on purpose (it stops counting its cards
  while covered): that capture says `loadingBehind`. What depends on the day
  or on real time is fixed in the data before the capture: the starter lists
  get one shared change time (their order otherwise depends on the second the
  seeding crossed), and a finished session a fixed length and a fixed local
  date (the same day in any time zone). Random
  screens (Hangul drills, grammar drills) are not captured.
- **Tolerance.** A capture passes when at most 0.1 % of its pixels differ
  (`test/golden/flutter_test_config.dart`): from about 730 pixels on the
  small phone to 4,100 on the tablet. That absorbs anti-aliasing noise; a
  change smaller than that (one short word, one glyph) can pass, so a
  capture complements the Widget tests of the screen and never replaces
  them. The verdict screens of the Write mode fill the screen with one
  colour in both themes: their light and dark captures are the same.
- **Fewer colours.** Each red, green and blue level of a capture, saved or
  compared, is rounded to the nearest multiple of 8 (`test/helpers/golden.dart`).
  The pond's water is a gradient, which a PNG compresses badly: with all its
  shades the captures weighed 125 MB, with these 36 MB. The water shows faint
  bands in the captures, never in the app. A colour that changes by less than
  8 levels out of 255 can pass: check an exact colour in a Unit or Widget test.
- **Updating.** An intended visual change: run the workflow with *update* on
  the PR's branch, download the captures, check the differences in the PR
  (GitHub shows them side by side) and commit them with the change.

---

## 6. From spec → tests (worked translation)

Spec: *"A learner can take a typing quiz; typing the right answer scores 100%."*

1. **Layer?** Cross-screen journey → **E2E**. (Also: the *matching* rule itself is
   already unit-tested in `answer_validator_test.dart` — don't re-prove it in E2E.)
2. **Vocabulary check:** `appOpen`, `aListWithOneWord`, `choosesQuizType(Quiz.typing)`,
   `typesCorrectAnswerForEachCard`, `sessionScoreIs` all exist. Nothing to add.
3. **Write it:**

```dart
// Typing the correct Korean word on every card → 100%.
isolatedPatrolTest('Écrire — correct typed answer → 100%',
    timeout: const Timeout(Duration(minutes: 3)), ($) async {
  final app = Steps($);
  addTearDown(() => cleanupAfterTest($));

  await app.given.appOpen();
  await app.given.aListWithOneWord(name: _list, french: _fr, korean: _ko);

  await app.when.opensStartASession();
  await app.when.choosesLanguage('ko');
  await app.when.choosesList(_list);
  await app.when.choosesQuizType(Quiz.typing);
  await app.when.startsTheSession();
  await app.when.typesCorrectAnswerForEachCard(_ko); // FR→KR default → Korean

  await app.then.sessionScoreIs(percent: 100);
});
```

If step 2 had found a gap (say the spec wanted KO→FR), you'd first add
`when.choosesDirection(Dir.koToFr)` to `steps.dart` (keyed via
`WidgetKeys.startDirection`), *then* write the scenario.

---

## 7. Checklist for a generated test

- [ ] Lowest sufficient layer chosen; logic not re-proved in a slow E2E.
- [ ] E2E body is **only** `given/when/then` `Steps` calls; selectors are keys.
- [ ] Any new step is single-purpose, sentence-named, and in `steps.dart`.
- [ ] Any new selector is a `WidgetKeys` constant wired into the widget.
- [ ] Seeded data is torn down (`addTearDown`).
- [ ] One-line comment states the behaviour proven.
- [ ] New E2E file is added to the CI target list in `tool/e2e/matrix.py` (an umbrella
      target is optional and should not be the CI gate).
- [ ] `flutter analyze` clean; host tests pass with `LD_LIBRARY_PATH`.
