# PonderIn — current status

**Updated: 1 January 2027**

App labels are given by their English value (the keys are in
`assets/translations/en.json`). Words such as `part:`, `revalidation:`,
`added:`, `downgraded:` and `reclassified:` are notes read by
`tool/check-behaviours.ps1` in the behaviour catalogue (in French until
12 December 2026: `partie :`, `ajouté :`, `rétrogradé :`, `reclassé :`).

## Chosen delivery direction

The [product roadmap](docs/release-roadmap.md) becomes the scope reference:
**V1 100 % offline**, with no AI, remote TTS/STT, adaptive exercises, social,
subscription or account/sign-in; **FSRS kept**. The **hands-free quiz mode**
stays in V1 with the phone's voice and recognition and on-device Whisper; the phone's online
speech service is only a fallback, with consent, except when it is told to stay offline for a
language installed in it ([decision of 27 December](docs/decisions/2026-12-27-google-offline-engine.md))
([decision of 30 November](docs/decisions/2026-11-30-v1-hands-free-quiz.md), batch V1-23). V2 brings back accounts
and AI; V3 adds subscription tiers. The return of social is not decided.

**The decoupling has started (V1-03 and V1-04, 18 December).** The app opens
with no account: it no longer initialises Supabase nor configures RevenueCat
(`AppConfig.accountsEnabled` is off), and every list and progress row belongs
to a local profile created on the device (table `local_profile`, added in schema 17),
which takes over the data of an install that had an account
([local identity](docs/plans/2026-12-18-local-identity.md)). Since V1-06
(19 December) no screen, route or menu offers account, subscription, AI,
social or share link, the commercial caps and the offline banner are gone,
and an unknown address shows a translated page
([V1 routes and settings](docs/design/map/navigation.md#v1-routes-tabs-and-settings-v1-06-19-december-2026)).
V1-05 (19 December) removed the store SDK (RevenueCat), the `ponderin://`
link declarations and the cloud recognizer from the V1 path; Supabase stays a
Dart dependency never started in V1
([native boundary](docs/decisions/2026-12-19-v1-native-boundary.md), accepted on
19 December). V1-23 (19 December) asks the consent before the Whisper model
download; V1-10 (19 December) translates the refusals of a list import; V1-08
(19 December) makes an edited word start again from zero. Since 21 December, a
grade, a word or an import that the phone cannot save (storage full) is told to
the learner, and nothing already saved is lost (LIFE-16). A change of time zone
is tested too: no card is lost and no review date moves (SRS-11). Since
23 December (V1-19), the release APK builds without any key, with a Gradle
pinned by its checksum, and `tool/inspect_apk.py` refuses an unexpected
permission or a remote service SDK in it. Since the same day (V1-17), an
Android emulator proves that a fresh install works in airplane mode and that a
whole journey without voice answers sends nothing, native code included
([offline proof](docs/tests/offline-proof.md)). Since 24 December (V1-18), the
other emulator suites need no account and no secret either
([E2E suites of V1](docs/nightly-e2e.md)). The [decision](docs/decisions/2026-11-28-offline-v1-and-release-phases.md) and the
[triage of the 22 audit findings](docs/audits/2026-11-28-release-triage.md) tell
apart the V1 work from the work to do before reintroducing the postponed
capabilities.

The [V1 delivery plan](docs/plans/2026-11-29-offline-v1.md) details the order of
the batches, their dependencies, the open decisions and the acceptance
criteria. **26 tickets are created in Notion**: steering, 22 V1 batches and
three follow-up cards. The delivered fixes are noted below. The PLAN-V1
steering card (private) links all the cards; V1-01 and V1-02 frame the
decisions and the migration, V1-09 (false positives of typed answers) was
delivered on 4 December: strict typing and declared variants. On 7 December,
Thomas tightened typing (only the dictionary form: apostrophes, hyphens and spaces required, no added article or "to") and simplified voice: a single similarity score, with no meaning rule (V1, see `docs/seed-content-authoring.md`). On 25 December he added one exception: another Korean word the app knows is refused (VOICE-21).
V1-12 (the Progress screen comes back) was delivered on 6 December; V1-13 (progress aggregates) is partly delivered: old summaries keep their count (Thomas's decision); number and percentage formats follow the interface language since 21 December (STAT-08); "Mastered" is counted live since 22 December, in My sessions (STAT-03); Me counts the words known since 31 December (STAT-12); the longest streak counts the study days kept on the device since 22 December, so a break no longer erases it (STRK-07); still to do: the measurement on a large volume.
Ticket tracking stays in a private Notion board, the documentation in the
repository's Obsidian vault and the code/PRs/CI in GitHub.

The detailed [V2 accounts/AI](docs/plans/2026-11-29-accounts-ai-v2.md)
and [V3 subscriptions](docs/plans/2026-11-29-subscriptions-v3.md) plans also
prepare the next phases: **31 more sub-batches are created in Notion**,
attached to the two existing steering cards: 18 for V2, 13 for V3. The links
are in the plans and their steering cards; all are OnHold at creation.
The choices of offer, sync, return of voice and exercises stay open; no code
or service is reactivated.
M01 is to be fixed in V2-04 before entitlements are used, without waiting for
V3.

## The product in one sentence

PonderIn is a Flutter app for learning vocabulary and grammar, offline first,
with FSRS spaced repetition, free lists, an optional guided path and review by
voice or flashcards.

The pair picker offers the **six V1 directions**: FR→KO, EN→KO, KO→FR,
KO→EN, FR→EN and EN→FR (since 29 November, `guidedLearningPairs`). Their
content is still incomplete: fixed exercises and written lessons for every
rule are not all delivered yet (Level 0 hangul without audio is delivered:
lots 10a and 10b, PR 67); see the
[V1 content decision](docs/decisions/2026-11-29-v1-content-scope.md). The test
`test/seed/v1_content_matrix_test.dart` measures the gap per direction (381
gaps on 29 November, 42 after opening the six directions and adding the 56
missing examples, 26 since the Korean texts of the English rules were added on
4 December, 20 since the three pilot lessons with fixed quick-checks, 12 since
the lessons of the four other Korean rules, 6 since those of the three other
French rules, 0 since those of the three other English rules (4 December);
ratchet list `test/seed/v1_known_gaps.json`) and serves as the V1 exit check
with `V1_RELEASE_GATE=true`. The data model and the free lists stay generic
for other languages.

## What is actually delivered

### Learning core

- Personal/imported lists can be studied right away, with no curriculum.
- **Today** starts the due cards in one tap, with the last mode used; without
  due cards, the list studied last. **Prepare a session** holds the four choices
  (what, mode, number of cards, direction) on one screen, filled with the last
  ones (pond charter PR 4, 30 December); the contract is in
  [Prepare a session](docs/design/map/free-practice.md). Lessons keep their own
  set-up.
- Flashcard, typing, voice and hands-free quizzes; FSRS and local history.
- Vocabulary flashcards record good/again in FSRS, following the decision of
  8 August; grammar cards stay free practice.
- Lesson prerequisites kept apart from free practice: 80 % weighted of graded
  words, with at least 70 % in each required list.
- Grammar rules, lesson viewer and drills come from the seeded data.
- Local Drift/SQLite, Supabase sync and offline operations.
- The integration fixes route all pushes through the durable queue, protect
  local edits, propagate deletions and keep the pairs during exports/imports.
  Their contract is in [the sync specification](docs/synchronization.md).

### Voice and audio

- `VoiceTurnMachine` drives the hands-free turns; `AudioDirector` sequences
  prompts, answers and cues. A hands-free session pauses in the background and,
  on Android, while the phone rings or is in a call.
- Device speech synthesis on Android/iOS uses app bridges that wait for the
  identified native stop before allowing another playback or the microphone.
  The protocol and the validation limits are in
  [the voice contract](docs/stt-improvement-plan.md). Since 25 December the
  chosen speed is a multiple of the natural speed (0.6, 0.85 or 1.1), and
  Korean is read slower.
- Since 1 January, the Aloud mode shows that it hears the learner (waves on the
  water and a microphone that swells with the voice), then that it analyses the
  answer, until the verdict (VOICE-26 to VOICE-29).
- Since 1 January, a locked lesson of the Path shows its button greyed, and the
  vocabulary to learn first with the number of words it takes (GRAM-30, GRAM-31).
- Since 1 January, the Pond lays its word leaves under the name of their list and
  says what a leaf is (STAT-20, STAT-21).
- `SttRace` validates a hypothesis against the expected answer and coordinates
  the system, Whisper and ElevenLabs engines depending on their availability;
  since 2026-10-02 the PCM decoders (Whisper, the phone through the bridge and
  ElevenLabs) transcribe the same shared capture. The exclusive system
  recognizer has its own microphone in System mode or as a Race fallback
  without a compatible local decoder. A language the phone does not have
  passes at once to the next ready engine, then to a message and the keyboard
  (VOICE-20). Since 27 December, on Android 13 and later, the phone's own
  engine is the one that has the language: Google voice typing's, told to stay
  offline, when only that one has it (VOICE-22, to be confirmed on a phone,
  [decision](docs/decisions/2026-12-27-google-offline-engine.md)). The phone's speech service, which may work online, is used only
  after the engine that listens on the phone, or when the phone has none, and
  with the learner's consent (VOICE-19,
  [decision of 24 December](docs/decisions/2026-12-24-online-speech-fallback.md)). Each engine's state is shown live.
- Corpus recordings and the STT lab allow comparing the engines on a device.
- Quiz audio is provisioned at creation/publication, then downloaded into the
  local cache; a quiz does not generate ElevenLabs TTS for every card.

### Test tools

- Hidden admin screen of debug and acceptance-testing builds (batches 1 to 3,
  complete): two-finger long press on Me, once the local
  profile is ready. It shows the environment (server, commit, local profile),
  the "Grammaire : tout
  débloquer" (grammar: unlock everything) switch (moved from Settings, also
  active in acceptance-testing builds), "Marquer connue" (mark as known) for
  each list, which prepares a profile for grammar exercises (same service as
  Patrol), and "Remettre à zéro" (reset), which after confirmation deletes the
  local profile's word progress, on the phone only since V1-04 (no account; on
  the phone and on the server when accounts come back in V2). These test-tool
  labels are hard-coded in French for now. The gate stays closed in production
  builds, which CI checks. See [test tools](docs/test-tools.md).

### Delivered V3 slice

The following visible flow is implemented and connected:

```text
opening + first launch (the two languages) + seed → Today → (list/prerequisites, Prepare a session)
→ one of the four modes → summary
```

The scope, components and gaps of this slice are documented in
[docs/design/v3-card-trail.md](docs/design/v3-card-trail.md).

## What is not finished

The strictly offline V1 target is still to build. The following V0/V3 gaps
describe the wider historical scope; not all of them are exit conditions of
the new V1.

### Learning V0

The **complete exit definition** of `docs/v0-daily-loop-plan.md` is not met
yet. Missing in particular: truly sequenced discovery, an ungraded echo, a
frozen/persistent daily plan, completion, and physical validation on the
three pairs.

The lesson pages and examples for KO→FR are delivered and cross-reviewed by
Claude and Codex (23 December): no longer a content blocker.

### Pond charter

Decided on 29 December ([decision](docs/decisions/2026-12-29-pond-charter.md)):
the [pond charter](docs/design/charte-etang.md) replaces the V3 look screen by
screen, in 13 PRs, one at a time. Done: PR 1, the written charter and the logo;
PR 2 (30 December), the app icon and the reminder icon, plus the shared palette
and type scale; PR 3 (30 December), the pond background with its rings under the
cards; PR 4 (30 December), Today and Prepare a session, the first two screens
in this look; PR 5 (30 December), the Path, which replaces the Lessons tab, and
the hangul exercise; PR 6 (31 December), the lesson, its summary and the set-up
of its exercises; PR 7 (31 December), the stack of cards, the written quiz and
the quiz summary; PR 8 (31 December), the voice and hands-free modes; PR 9 (31 December), the lists and the list detail, with a word order the learner chooses (schema 18); PR 10 (31 December), the Pond, one leaf per word and per grammar rule, in the place of the Progress tab;
PR 11 (31 December), Me, My sessions and the reminders, with the order and the
names of the five tabs; the profile, the settings page and the statistics are
gone, and the words of each session are kept on the device (schema 19); PR 12 (1 January), Dive, one word at a time and in detail, opened from Today and from the quiz summary. PR 13 (1 January), the last one: the first launch (the two languages and Start), the opening and the page not found, and the old style is gone from the code. The series is
done; the screens kept for V2 have its colours, without a redesign.

### V3 finish

- The V3 entry points, Today, Prepare a session and the exit commands use
  FR/EN/KO. The audit of the other review flows is still to complete.
- The scrolling of Today and Prepare a session is signalled; generalising the dive-ins is still to finish.
- Two lists changed in the same second have no fixed order between them.
- Migrate the screens not included:
  social and payment.

### V1 acceptance testing on a phone (5 December 2026)

Acceptance testing done by Claude on a Galaxy S22 Ultra with the
acceptance-testing build, which goes through the `ponderin-staging` relay (see
`docs/runbooks/recette-staging.md`). Sign-up, Level 0 (5 groups), the six
directions in typing, offline, three interface languages, two themes and font
scale 1.3 pass. Nine display issues found; A1 to A8 fixed (bottom bar, button
contrast in dark mode, scroll badge, streak plural, list names in the
interface language, theme button labels, status bar in light mode, "Upgrade"
translated). Still open:

- A9 (minor): the language picker now has a "Close" button that follows the
  new language; the label of the barrier (tapping outside) stays fixed at
  opening, a Flutter limit that is accepted.
- Bottom bar: when a label does not fit on one line (small screen, large
  font), all tabs switch to icons only, with the name kept in a tooltip and
  for screen readers (Thomas's decision).
- A correct answer typed in hangul was tested by hand after adding the Korean
  keyboard: FR→KO 7/10 with 3 deliberate mistakes, EN→KO 5/5.
- Grammar multiple-choice questions tested on a phone (5 lessons, debug build
  with the dev unlock): verdicts, explanations, FR→KO and EN→KO, light and
  dark correct. A10: the wrong verdict doubled the final full stop of an
  answer already punctuated ("가요.."); fixed. A11: in light mode, the right
  answer was only marked by a pale tint; a ✓/✗ icon is added.
  The grammar exercises (cards, writing) are still to test on an account that
  already knows words.

### Validation before beta

- Visual check of V3 on small screens, large fonts, two themes and three
  locales.
- Real tests of microphone, network latency, audio cache, background resume
  and sync on two devices.
- Audit of the Supabase/Edge Functions configuration, secrets, JWT, limits and
  cost; the beta limits are decided but their operational setup in the
  provider dashboards is still to check.

## Tests and CI

Last full local validation on 28 November: **1,569 host tests passed**, twelve
positive diagnostics excluded without opt-in, coverage **78.7 %**
(16,756 / 21,292 lines). The global Flutter analysis is clean. The 25 targeted
diagnostics pass with opt-in; the probe compiled in product mode refuses them,
even with the option given.

The app's test pyramid is formalised in six levels (Unit, Widget, Data, Flow,
Device E2E, Golden) in the [writing guide](docs/tests/writing-tests.md#1-the-test-pyramids).
The Flow level is delivered (`test/flows/`, the whole app on the host, with no account and a local profile since V1-04), and the Golden level since 13 December (`test/golden/`, 49 screens of the V1 journeys at three sizes, light and dark, run by `golden.yml`); E2E runs every night on an emulator with no account: a whole journey with no network, the reminders, and a hands-free session through a locked screen and a call (`patrol_test/offline/`, `e2e-offline.yml`), then lists, sessions, lessons and navigation (`e2e.yml`, V1-18):
the [test plan](docs/plans/2026-11-30-test-pyramid.md) aimed at 90 % coverage
excluding generated code; the target was reached in batch 3. Measurement of
2 December in CI: **90.2 %** excluding generated code and Drift table classes
(79.2 % in CI counting everything), with a CI floor of **90 %** on that
figure.

Test dashboard ([plan of 4 December](docs/plans/2026-12-04-test-dashboard.md)):
batch 1 delivered, each test job for the app, the Edge functions and Android
E2E writes a JSON report per level (`test-report-*` artifacts, see
[Test report](docs/tests/README.md#test-report)). The Android Patrol suites
count as the app's E2E (Thomas's decision of 5 December). Since V1-18 they
run on the local profile; the few that need an account are set apart in
`patrol_test/accounts/`, outside V1. B3 and B4 are not
measured yet (separate thread); iOS E2E has no run in CI. Batch 2 delivered:
`tool/test_dashboard.py` writes the page (pyramid, coverage by behaviour,
failures, flaky tests, archive). Batch 3 delivered: every night on `main`,
`test-dashboard-nightly.yml` reruns the tests of the app and the Edge
functions, picks up the nightly E2E and publishes the page in `tests/` of
`gh-pages` with its history; E2E failure messages are never published there.
First publication done on 5 December
(https://lampeb.github.io/PonderIn/tests/). Follow-up ([plan of 5 December](docs/plans/2026-12-05-dashboard-widgets.md)):
batch A delivered, the overview is a board of blocks to customise (add,
remove, position, width, title) with a choice of colour themes, kept in the
browser. Batch B delivered: the "Coverage by feature and level" block (one
column per pyramid level, "by behaviour"). Batch C delivered: per-block
settings (thresholds, period, rows by feature or by risk, number shown) and
the "Most frequent errors" block. Generic widgets
([plan](docs/plans/2026-12-05-dashboard-generic-widgets.md)): batch 1
delivered, "Number" and "Chart" widgets that can be added several times, each
with its settings (indicator, thresholds, period, filter by level or
platform); the tiles and the two curves are presets of them. Batch 2 (Table)
delivered: a "Table" widget (rows, columns and measure to choose), of which the
Pyramid and the coverage by feature and level are presets. Batch 3 (List)
delivered: a "List" widget (source, number and threshold to choose), of which
"Since the night before", the most frequent errors and the flaky tests are
presets. The page takes the look of Thomas's example
([plan](docs/plans/2026-12-05-dashboard-example-look.md)): batch 1 delivered,
its style sheets and themes, its header with the "Display" menu, the KPI tiles
above the tabs and its tabs. The page is in English ("English" batch), for
international job applications. The "Coverage by feature and level" table
shows a stacked bar per feature ("Stacked bar" batch): each behaviour counts
once, at the lowest level that tests it; a higher test that repeats the same
check is a revalidation, outside the measures (Thomas's rule). Since batch R1
of the [revalidations plan](docs/plans/2026-12-07-revalidations.md), the
catalogue says so: each proof above the lowest level carries
"(part: <reason>)" if it proves another part of the "then" (it counts; the
dashboard will count it in batch R2), or "(revalidation: <reason>)" if it
repeats the same check, and `tool/check-behaviours.ps1` refuses a higher proof
without a note (101 parts, 0 revalidations; 11 proofs removed: 2 duplicates,
5 off topic and 4 lower tests that passed under a 🐞 row).

Since 2 December, the docs have **two pyramids**: the app (six levels) and the
Supabase backend (six levels, from B1 "server logic" to B6 "E2E with
accounts"), with a target per level (none below 90 %, lists aimed at
100 %). CI applies the app's global 90 % floor (and, since 13 December, 90 % of
behaviours covered in each feature, see below) and, since batch S1
(3 December), the Deno floors: B1 at 97.2 % and B2 at 94.7 % (90 % floor,
each function included), the 4 critical server files at 100 % (95 % floor) and
the B2 list at 7/7: six Edge functions tested with accepted and refused access
down to their handler, and the removed `elevenlabs-proxy` endpoint through its
410. Since batch S2a, CI also checks the B3 access matrix (each table ×
operation × profile, result allowed or refused), the replay of each migration
(001 to 003 archived, 000 replaces them for any new database) and a test for
each SQL function called. Since batch S2b, it also measures the coverage of
PL/pgSQL statements (`plpgsql_check`): 98.0 % on 4 December, each function
above the 90 % floor. Since batch S2c, on the PRs that touch the backend and
every night, it starts the real Supabase stack locally and checks there the
account journeys, the audio bucket, the 7 Edge functions and the sensitive
rules through the REST API. Contract tests are **planned, not delivered**
(batch S2d; no floor per app folder, Thomas kept the global threshold on
5 December, [plan "tests by behaviour"](docs/plans/2026-12-02-tests-by-behaviour.md), replaced on
6 December by [targets per feature](docs/decisions/2026-12-06-coverage-by-feature.md)): see the
[front + back plan](docs/plans/2026-12-02-test-pyramid-front-back.md), narrowed
to the backend on 3 December, and the [backend inventory](docs/tests/backend-inventory.md),
which details the state of the B2 and B3 lists.

Since 2 December, the main measure is the
[V1 behaviour catalogue](docs/tests/behaviours.md) (329 behaviours,
[plan](docs/plans/2026-12-02-tests-by-behaviour.md)): 154 high-risk, of which
152 verified, none partial, no recorded known defect (27 December, counted by
`tool/check-behaviours.ps1`; V1-07 moved OFF-05, OFF-06 and OFF-07 to
verified on 18 December, V1-06 moves OFF-12 and SETG-11, V1-23 moves VOICE-13 and VOICE-14, V1-10 moves IO-08, IO-09 and IO-10, V1-08 moves WORD-08, V1-09 moves WORD-04, the emulator moves HF-23 and HF-24, the hard-coded texts ticket moves UI-02), **none without a test** and 2
device only. **Coverage by behaviour**
(✅ or 🐞, excluding ⏳): 362 / 366 = 98.9 % on 1 January (the wait for the speech model: VOICE-30 added as verified), 361 / 365 = 98.9 % earlier that day (the Pond by list: STAT-20 and STAT-21 added as verified), 359 / 363 = 98.9 % earlier that day (the locked lesson: GRAM-30 and GRAM-31 added as verified), 357 / 361 = 98.9 % earlier that day (voice that reacts: VOICE-26 to VOICE-29 added as verified), 353 / 357 = 98.9 % on 1 January (Dive: DIVE-01 to DIVE-09 added as verified), 344 / 348 = 98.9 % on 31 December (Me and My sessions: STAT-18, STAT-19, REM-21, SETG-12, SETG-13 and UI-16 added as verified), 338 / 342 = 98.8 % earlier that day (the Pond: STAT-13 to STAT-17 added as verified), 333 / 337 = 98.8 % earlier that day (the lists: LIST-17 to LIST-19, WORD-17 and WORD-18 added as verified), 328 / 332 = 98.8 % earlier that day (aloud and hands-free: QUIZ-21, VOICE-23 to VOICE-25 and HF-26 added as verified), 323 / 327 = 98.8 % earlier that day (the quiz: CARD-11 to CARD-14, QUIZ-19 and QUIZ-20 added as verified), 317 / 321 = 98.8 % earlier that day (the lesson: GRAM-24 to GRAM-29 added as verified), 311 / 315 = 98.7 % on 30 December (the Path: GRAM-19 to GRAM-23, HAN-06 and UI-15 added as verified), 304 / 308 = 98.7 % earlier that day (Today and Prepare a session: HOME-19 to HOME-21, SET-12, SET-13 and UI-14 added as verified), 298 / 302 = 98.7 % earlier that day (UI-13, the app icon, and REM-20, the reminder icon, added as verified), 296 / 300 = 98.7 % on 27 December (VOICE-22, the offline engine of Google voice typing, added as device only), 296 / 299 = 99.0 % on 25 December (VOICE-21, another known Korean word refused by voice, added as verified), 295 / 298 = 99.0 % on 24 December (VOICE-19, the consent to the online speech service, and VOICE-20, a language the phone does not have, added as verified), 293 / 296 = 99.0 % earlier that day (VOICE-17 and VOICE-18, the speech model download shown and never repeated in a loop, added as verified), 291 / 294 = 99.0 % on 23 December (CONT-04, the cross-review of the content texts, moves from partial to verified), 290 / 294 = 98.6 % earlier that day (HF-23, a call during a hands-free session, and HF-24, the locked screen, verified on the emulator), 288 / 294 = 98.0 % before that (REM-14 to REM-16, the daily reminder on a real Android system, move from device only to verified on the emulator), 285 / 294 = 96.9 % on 22 December (STAT-12, the same "Mastered" count on the profile, added as verified), 284 / 293 = 96.9 % earlier that day (STAT-03, the live "Mastered" count, and SETG-07, the voice pitch, move from partial to verified), 282 / 293 = 96.2 % on 21 December (279 / 290 before V1-14 added REM-17 to REM-19, the approximate reminder, as verified), 277 / 290 = 95.5 % on 20 December (276 / 290 just before V1-11, as counted by `tool/check-behaviours.ps1`, the PRs since 13 December having moved the count without updating this line; V1-11 moved UI-08 from partial to verified, which adds one; UI-05 to UI-07, from known defect to verified, were already counted), 274 / 289 = 94.8 % on 13 December (260 / 284 on 8 December). Since 13 December
([decision of 6 December](docs/decisions/2026-12-06-coverage-by-feature.md), PR 1 of its plan) the 90 % target
applies to **each feature**: CI fails when a feature falls below it (no
exception left since 23 December, when CONT-04 took feature 22, bundled
content, to 100 %); the line coverage of each feature's code is shown in the CI
summary (`tool/feature_line_coverage.py`, not blocking yet). Three rows
became recorded known defects: SRS-10 under the new ticket V1-26 (review
intervals across a clock change), UI-09 under the new ticket V1-27 (verified since V1-06 for the screens
walked: the list page fits with the shipped fonts since V1-07, the profile
since V1-06 removed its name and subscription card) and STAT-08 under V1-13
(number and percentage formats, verified since 21 December). The global 90 % target was reached in six PRs
by feature ([plan of 6 December](docs/plans/2026-12-06-behaviour-coverage-90.md),
PR 1: voice and hands-free; PR 2: write and cards; PR 3: preparing a session, session, spaced review and streak; PR 4: lists, words, import and export; PR 5: home, progress and settings; PR 6: grammar, reminders, data, startup, interface; then tickets V1-24 and V1-25); the script shows it, refuses that a covered row stops being covered without a new "downgraded:" reason, and that an uncovered row leaves the count without a new "reclassified:" reason. A
behaviour is proven at the lowest level; a higher test that repeats the same
check is a "revalidation" that does not count, and a higher test that proves
another part (the screen when the rule is proven lower down) counts (Thomas's
rules of 6 and 8 December, "Level" in `docs/tests/behaviours.md`). Since 22 December a proof may also be an
emulator test (`patrol_test/`) or a complete `OK` row of the [phone acceptance sheet](docs/tests/v1-acceptance.md);
HF-23, HF-24 and REM-14 to REM-16 are proved on the emulator (`patrol_test/offline/`), no row uses the sheet yet. `tool/check-behaviours.ps1` checks
each proof in CI and refuses any rise above 0 high-risk behaviours without a
test (ceiling 0 since 5 December, end of batch B), except for a row justified
by "added:" or "downgraded:". Since 9 December,
`tool/check_empty_tests.py` refuses in CI a Dart test with no check or with a
check that is always true
([decision](docs/decisions/2026-12-09-tests-qui-peuvent-echouer.md)). An
edited word starts again from zero like a new word, as Thomas's rule asks
(WORD-08, V1-08, 19 December). The first launch
asks for the two languages and no account (OFF-01 to OFF-03, 1 January). Since
V1-06 no other screen outside V1 (account, subscription, AI, share link,
social) is offered, and the 4th list is created like the others (OFF-12,
SETG-11). On Android, the
Race voice setting, the default one, asks the consent before the 142 MB Whisper
download, size shown, before the session starts; a refusal downloads nothing
and the phone's recognizer listens alone (VOICE-13 and VOICE-14, V1-23,
19 December). Since 24 December the pinned SHA-256 of the model is the real one (a
wrong one made the app refuse every download and start it again; the
installation on a phone remains to be seen in V1-20); its
progress, its end or its failure is shown, a failure is never retried in a loop
(VOICE-17, VOICE-18). Since 1 January a missing model is asked for even after an
earlier yes, and the session waits for the accepted download (VOICE-13,
VOICE-30). `speech-model.yml` checks the real file every night. A hands-free session goes all the way to the summary without touching
the screen, proven with real listening and the System engine (HF-01,
6 December), and each mode chosen from
Today starts the review in that mode. A real app restart (same
database file, same preferences) keeps lists, words, sessions, review dates,
edited or deleted starter lists, language and the streak (LIFE-05, V1-03 and
V1-04: the streak counts the study days kept on the device). An edited word shows its new form in the next
session and its old form is refused; a deleted word leaves the reviews and the
home count. A word pasted in decomposed form is saved composed (NFC, V1-09,
20 December) and the same word typed normally is accepted in the quiz. A learned card comes
back on home and in the review on the planned day, not before; after 30 days
away all cards are due, and a phone clock set back schedules no card in the
past. An exported list goes to the share sheet and is imported again with the
same pair and the same words; a damaged or empty file, or one from another
app, is refused without creating anything, with its own translated message
(V1-10, 19 December). Each database version present in `main` (1, 2, 10 to 18) is tested on
upgrade with the learner's data, and a version 19 file opened by an older
build keeps every row; an upgrade stopped halfway now leaves the old
database intact (transaction, 3 December). The app killed during an import or
a list deletion leaves the list whole or absent, never half done, and cards
graded before a hard stop or a "Quit" stay graded. A starter word rewritten or
deleted by the learner stays so when the starter content is applied again,
and since 21 December (V1-15, LIFE-14) a new version of the vocabulary starter
content reaches an installation already served: each pair records the content version it was
seeded with, and a higher registry `version` tops it up once more; CI refuses
a content change without the version going up. In English as in
Korean, the main screens and a card session show no French interface text
(text shown, tooltips, screen reader) and nothing overflows; the dialogs and
the other review modes are not walked through. The streak shown is computed on the
device from the local study days only since V1-04 (decision 3 of the
[local identity](docs/plans/2026-12-18-local-identity.md), which replaces in V1
the server chain of the [ADR of 4 December](docs/decisions/2026-12-04-offline-streak.md)):
a session counts right away (first streak, next day, two sessions on the same
day, missed day). A V1 journey without a voice or hands-free quiz sends no network request: no account server
since V1-04, and since V1-07 (18 December) every interface font, Hangul
included, ships in `assets/google_fonts/` and is never downloaded
(OFF-05, OFF-06, OFF-07; [bundled fonts](docs/design/bundled-fonts.md)).

The required CI includes the tests on push, Flutter quality, provider
boundaries, secrets, dependencies, workflow security and the Android/iOS
builds. The eight checks of the reviewed parent `36e3931` are green with
verified workflow/event/PR/head/base provenance. The checks of each new head
are followed in the PR; an earlier result never satisfies the gate of the new
commit. No APK/IPA is published by these checks.

Local server validation passes **20 PostgreSQL suites** (at batch S2b) after
real migrations, the historical 012/015/017 upgrades, the generated activation
and four two-connection races (reset, purge, studied day, seed lease). The
current Patrol contract is **`study-catalog-v5`**, after **029**: real consent
and exact content policies, Storage guards, full scope of the triggers and
effective isolation of private events. Edge transports refuse redirects with
keys or private bodies.
The **Edge tests (108 at batch S1) and seven frozen bundles**, 46 Python tests
of the repository, ten E2E Python tests and the Node test of redirect refusal
pass locally. The workflows and the path/documentation policies are checked.
The hosted test project has been activated since 5 December 2026: migrations
up to 029, contract `study-catalog-v5`, 40 scenario accounts and
`PATROL_E2E_ACTIVATION` set. The first full suite on `main`
([run 47540331468](https://github.com/LampeB/PonderIn/actions/runs/47540331468))
has its 10 groups green, after rerunning two jobs that failed for
infrastructure reasons (Maven 429, emulator crash at startup). The throwaway
cluster is stopped.

The behaviours currently delivered and their proofs are grouped by contract,
rather than by old validation pass:

- [Sync](docs/synchronization.md): durable queue, owner-qualified identity,
  tombstones and purges, replayable checkpoint. SQLite 16 replaces the full
  snapshots of the pull with targeted revisions, keeping edits/ACKs and
  changed descendants. One-row catch-up is exercised on 34,000 concepts and
  68,000 variants. Study histories and counters are released outside their
  active surfaces.
- [Voice/audio](docs/stt-improvement-plan.md): shared or exclusive system
  capture, stop confirmed per session before a new playback/microphone/grade,
  recoverable refusals and errors. The iOS bridge keeps 1110/no_match. Host
  traces and native builds are not physical trials.
- [Providers](docs/runbooks/provider-budget.md): limits, leases, session
  identity and bounded requests. The seed proof is about the current Storage
  object, including under the server role. Old unproven objects are kept but
  unreadable; device fallback and private cache usable.
- [Prepare a session](docs/design/map/free-practice.md): one screen, announced
  cards without filler repetition, unknowns distinct from zeros, reachable from
  any list with its pair; an unknown history keeps every list selectable.
- [Lessons and drills](docs/design/map/grammar-drills.md): access to the
  viewer after mastery, prerequisites read again at launch, strict grading
  after NFC, consistent visible/spoken instructions. The 272 vectors of the
  six catalogues keep their results with NFD input. The English a/an rule
  keeps Food + Greetings and the threshold of five eligible nouns.
- [Functional coverage, archived](docs/archive/tests/feature-coverage.md):
  mobile Auth links handled only once, sign-up confirmation without a false
  bootstrap, RevenueCat entitlements attached to the account and recoverable
  after an outage. The streak reminder only protects a civil chain that is
  still active, with durable local days acknowledged or pending.

The first cycle of twenty passes stopped without convergence. The user
allowed **cycle 2, twenty new passes at most**, on 28 November.
Reviewers stay free to explore; fixers look for the cause, neighbouring cases,
consumers and effects. The first ten passes are gathered in groups of four
verdicts before fixing. Pass 10 raises thirteen distinct Important findings,
fixed together with their neighbouring cases. Its Suggestion on the metadata
log is kept as a non-blocking optimisation.

Collective convergence **0/2** after **10/20** (30 in total).
Cycle 2 is closed: the user accepts an
[exception for this integration only](docs/decisions/2026-11-28-main-integration-exception.md).
It was merged with the known Blocker/Important findings handled, the eight CI
checks green on the final head, the conversations resolved and the approval of
the bot of the time. Its separate attestation does not claim convergence. The
following general audits have their work list and targeted fix PRs.
For the following PRs, convergence follows
[`docs/pr-validation.md`](docs/pr-validation.md): the reviewers required by the
PR's files, size and sensitive zones (since
[9](docs/decisions/2026-12-09-review-by-changed-files.md) and
[12 December](docs/decisions/2026-12-12-review-matrix-levels.md)) clean on the
same SHA, two passes in a row since
[8 December](docs/decisions/2026-12-08-two-clean-passes.md); any commit resets
the count. Passes are numbered without restarting and, since 29 December,
without a maximum. Reports,
duplicates, commands and old results are kept in the registers of the
[first cycle](docs/archive/reviews/2026-11-27-integration.md) and of
[cycle 2](docs/archive/reviews/2026-11-28-integration-cycle2.md), following
[the PR protocol](docs/pr-validation.md).

## Documentation and governance

- **PonderIn** is the app's internal working name, written with a capital I
  since 13 December 2026 (Thomas), like the repository. Since the same day it
  is also the name of every technical identifier: Dart package `ponderin`,
  Android and iOS id `com.lampeb.ponderin`, link scheme `ponderin://`,
  platform channels `ponderin/…`. Kept on purpose: the local database name
  `vocab_kr_db`, the E2E account marker `vocabkr`, the RevenueCat product ids,
  applied migrations, and dated decision records, which keep the spelling of
  their date (full list in the decision). After this change, Supabase must list
  `ponderin://auth/callback` among its redirect URLs. Availability of the
  brand, domain and stores is still to check before any external release. See
  the [decision](docs/decisions/2026-12-13-ponderin-name-and-ids.md).
- **License** (13 December 2026): [`LICENSE.md`](LICENSE.md), source
  available, all rights reserved. Anyone may read the code; copying, reuse and
  republication need Thomas's written permission.
- The name chosen for the GitHub repository is **PonderIn** (user decision of
  26 November). The remote operation follows the merge of the integration into
  `main` and does not change the Flutter technical identifiers.

- The root of the repository is a versioned Obsidian vault. Its entry point is
  [`docs/knowledge-base/00-Home.md`](docs/knowledge-base/00-Home.md);
  Git and Markdown, not a separate Obsidian database, stay the source of
  truth.
- [`AGENTS.md`](AGENTS.md) requires every agent to read the portal and the
  active specification before a material decision, to ask for a missing or
  ambiguous decision, then to document the answer.
- The versioned hook `.githooks/pre-commit`, installed by
  `tool/install-git-hooks.ps1`, checks the Markdown links and refuses a
  code/configuration commit without a documentation update. Its use and the
  rare exemption are documented in
  [`docs/runbooks/documentation-and-commits.md`](docs/runbooks/documentation-and-commits.md).
- The PR validation protocol is decided: the independent agent reviewers the
  PR requires must converge before the merge, without replacing CI.
  The skill, the reviewer profiles, the hook and CI are in place; the Dependency
  Graph and Dependabot alerts were turned on on 26 November (the dependency
  comparison now answers). GitHub's protection of `main` requires eight CI
  checks, an up-to-date branch, signed commits and resolved conversations,
  including for the admin, with no approval. PR no. 2 was merged with the
  exception attestation of 28 November and the approval bot of the time,
  removed since; see [`docs/pr-validation.md`](docs/pr-validation.md).
- Since 1 December, agent review happens before the merge and GitHub only checks
  CI: the `PR / Independent agent reviews` status is no longer required on
  `main`, and the approval bot, its workflow and the light path are removed.
  The reviewers' report is written in the PR, then auto-merge merges as soon as
  the required checks are green. See the
  [decision](docs/decisions/2026-12-01-review-before-github.md). Since
  28 December, the session enables auto-merge when it opens the PR, after
  checking that its commits are signed (`tool/check_signed_commits.py`, also
  the `PR / Signed commits` job), or later on the PRs whose required checks are
  not enough; see the
  [decision](docs/decisions/2026-12-28-auto-merge-when-opening.md).
- Since 5 December, each PR carries a review table (one row per reviewer, one
  column per pass, `X,Y,Z` cells of Blocker, Important and comments) checked
  by the `PR / Review report` check, required on `main`; see the
  [decision](docs/decisions/2026-12-05-review-table-gate.md). Since
  8 December, this check requires two clean passes in a row on the head, each
  with the verdicts of every required reviewer; see the
  [decision](docs/decisions/2026-12-08-two-clean-passes.md). Since
  9 December, the required profiles follow the PR's files (Product/contract
  alone for docs), each on Claude and Codex, the
  Claude reviewers run on Sonnet and the reports are short; see the
  [decision](docs/decisions/2026-12-09-review-by-changed-files.md). Since
  12 December, they also follow the size of the PR (small up to 300 changed
  lines) and the sensitive zones it touches (levels N1 to N4, in
  `tool/review-matrix.toml`); see the
  [decision](docs/decisions/2026-12-12-review-matrix-levels.md). Since
  13 December, a very small PR (50 changed lines or fewer) outside the zones
  needs a single engine per kind of file (level N0: Claude for docs, Codex for
  the rest), and each pass with a Blocker raises the PR to the next level that
  adds a reviewer, up to the four profiles on both engines (N5); see the
  [decision](docs/decisions/2026-12-13-review-escalation-single-engine.md).
  Since 13 December too, a PR that changes AI instructions or configuration
  (`.codex/`, `.claude/`, `.agents/`, `AGENTS.md`, the review rules) also needs
  a fifth profile, AI instructions/configuration, on both engines; see the
  [decision](docs/decisions/2026-12-13-ai-instructions-reviewer.md). Each
  reviewer profile also holds notes for one engine, `claude_notes` and
  `codex_notes`, each given as instructions to its engine only (a PR that
  changes `.codex/` may still show both in its diff); see the
  [decision](docs/decisions/2026-12-13-notes-for-one-engine.md).
  Since 29 December, only the Claude reviewers are required, the very small
  size (N0) and the limit of ten passes are gone, and Codex is an option Thomas
  asks for; see the
  [decision](docs/decisions/2026-12-29-claude-only-reviews.md).
  Since GitHub blocks `pull_request_target` on public repositories, the check
  runs on `pull_request` with the script from `main`
  ([decision](docs/decisions/2026-12-05-review-table-pull-request.md)).
  Since 12 December (translation batch 6b), the review table, the finding
  types and the Codex verdict line are in English (`Reviewer`,
  `Product/contract`..., `Blocker`, `Final verdict: CLEAN`); the scripts no
  longer read the French words.
- The working voice corpus stays local and is forbidden by the PR guard.
  The two affected histories were purged with a backup; the user explicitly
  accepted the remainder of the old GitHub objects for this integration. No
  deletion of those caches is claimed.
- The old mockups, audits and V1/V2 plans were removed from the vault to
  avoid competing sources; their history can still be recovered in Git.
- Cleanup before V1 (T1): the 60 files of the mockups' `canvas` folder
  (≈770 KB, cited by no document) are deleted; the mockups README already
  announced that a single prototype was kept.
- Cleanup before V1 (T3a): the `MasteryBar` and `StreakCounter` widgets,
  present since the initial commit and without any reference in the code,
  tests, CI or docs, are deleted. The rest of the unimported code is sorted
  separately: the capabilities postponed to V2/V3 (accounts, STT) are not
  deleted by the cleanup.
- Cleanup before V1 (T3b): the old `HomeScreen`, replaced by `V3HomeScreen` in
  the router, is deleted with its test and its line in `theme_sweep_test`.
  The streak reminder stays covered on the real `/home` route by
  `authenticated_reminders_test`; the streak value shown is checked on home
  (`streak_flow_test`), and on Me (STRK-06 in
  the [behaviour catalogue](docs/tests/behaviours.md)).
- PR validation: since 29 December, each PR is reviewed by Claude alone. A
  pass = the reviewers required by the PR's files, size, sensitive zones and
  earlier Blockers, in parallel on the same SHA (five verdicts at most,
  consolidated before any fix). A PR merges only after two clean passes in a
  row on its head; if the fifth pass, or any later one, is not clean, the
  session stops and Thomas decides. Codex, required from 30 November to 29 December, is an option
  he asks for on a sensitive PR; for a PR that changes `.codex/`, it reads a
  copy that holds the `.codex/` of `main`. See
  [the decision of 29 December](docs/decisions/2026-12-29-claude-only-reviews.md)
  and [`docs/pr-validation.md`](docs/pr-validation.md).
- Cleanup before V1 (T2): the test documentation has a single entry point,
  [`docs/tests/README.md`](docs/tests/README.md), which brings together
  `TESTS.md`, `writing-tests.md`, `feature-coverage.md` (archived on
  2 December, replaced by `behaviours.md`) and `test-scenarios.md` and
  describes how to check a change the way CI does. Since 5 December,
  `TESTS.md` at the root is a summary page for visitors (strategy, CI gates,
  agent review, reporting), requested by Thomas; it sets no rule: if they
  differ, `docs/tests/` is authoritative.
- Cleanup before V1 (T5): the two raw review logs of PR no. 2 (≈3,000 lines)
  move from `docs/reviews/` to
  [`docs/archive/reviews/`](docs/archive/reviews/2026-11-27-integration.md),
  a history folder that is never normative. Only the paths change; no accepted
  decision is rewritten.
- Cleanup before V1 (T6): the working name Ponderin replaces "VocabKR" in the
  texts (`.codex` agent profiles, the PR validation skill, the header comment
  of migration 000, the User-Agent of the E2E script, the description in
  `pubspec.yaml`). The technical identifiers (`vocab_kr`,
  `com.vocabkr.vocab_kr`, `vocabkr://`) did not change then, following the
  [decision of 23 November](docs/decisions/2026-11-23-ponder-working-name.md);
  that decision was superseded on 13 December 2026, when they became PonderIn
  ([decision](docs/decisions/2026-12-13-ponderin-name-and-ids.md)).
- Cleanup before V1 (T7): the `seed-content` skill has a single editable
  source, `.agents/skills/seed-content/SKILL.md`. The copy in `.claude/skills`
  stays a real file (Git symbolic links are not followed on a Windows
  workstation by default) and a PR validation test fails if it diverges. See
  [`docs/seed-content-authoring.md`](docs/seed-content-authoring.md).
- Cleanup before V1 (T8): `build_release.ps1` and `run_tests.ps1` leave the
  root for `tool/` and anchor on the repository root whatever the calling
  folder (`run_tests.ps1` pointed to an old hard-coded repository). Since
  V1-18 its defaults are three V1 suites and their committed settings.
- Cleanup before V1 (T9): eight dependencies without any import are removed
  from `pubspec.yaml` (`image_picker`, `cached_network_image`, `qr_flutter`,
  `mobile_scanner`, `lottie`, `riverpod_annotation`, `json_annotation`,
  `riverpod_generator`), with the empty assets folder `assets/animations/`.
  No camera or photo permission was declared. The capabilities postponed to
  V2/V3 (Supabase, AI, TTS/STT) keep their dependencies; the purchase SDK
  (`purchases_flutter`) left with V1-05 and comes back with V3.

## Recommended priorities

1. ~~Specify the local identity and decouple startup, seeding and progress
   from accounts~~ (V1-02, V1-03, V1-04 delivered on 18 December,
   [local identity](docs/plans/2026-12-18-local-identity.md)).
2. Isolate the postponed journeys and dependencies; bundle the resources and
   check a first opening that is really without network.
3. Fix the V1 findings on FSRS saving, grading, local import, navigation,
   accessibility, statistics and kept reminders.
4. Validate persistence across restarts and the local journeys on a device;
   scope a progress backup before presenting it as complete.
5. Prepare a gradual reintroduction of accounts/AI in V2, then of
   subscriptions in V3, without losing local data.

## References

- [Documentation portal](docs/README.md)
- [Knowledge base](docs/knowledge-base/00-Home.md)
- [Product decisions](docs/design/map/app-map.md)
- [Test coverage and strategy](docs/tests/README.md)
- [Content roadmap](docs/content-roadmap.md)
