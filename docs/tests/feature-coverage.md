# Behaviour inventory — what the tests verify

> **Inventory of 3 December 2026** (plan lot P2, `main` at `b1c12d3`). It
> replaces the 2026-07-03 table. Each user-facing behaviour of the app and
> each backend capability is listed with its delivery scope, the lowest layer
> that can prove it ([writing-tests.md §1](writing-tests.md#1-the-test-pyramids))
> and the tests that cover it. Line coverage says how much code ran; this
> document says which **behaviours** are protected against regressions.
>
> **Scope:** **V1** offline release ([plan V1](../plans/2026-11-29-offline-v1.md)),
> **V2** accounts, sync and AI ([plan V2](../plans/2026-11-29-accounts-ai-v2.md)),
> **V3** subscriptions ([plan V3](../plans/2026-11-29-subscriptions-v3.md)),
> **Dev** developer diagnostics, **later** after V3 (no plan yet).
>
> **Status:** ✅ verified at the stated layer · ⚠️ partly verified (what is
> missing is stated) · ❌ gap (testable, not tested) · 📵 device-only by nature
> (verified by hand at release) · 🚧 not built yet (test it with the feature).
> An open V1 defect that changes a behaviour makes its row ⚠️, even when the
> current behaviour is tested: the test must change with the fix. So does a
> V1 implementation ticket that replaces the behaviour. One exception: every
> Flow test restores a signed-in session until V1-03/V1-04 (moved to the app
> without account by V1-18); this is counted once, on the first-launch rows.
> Other widget or unit tests that rely on a restored session follow the rule.
>
> **Layers:** U unit · W widget · D data · F flow · E device E2E · G golden ·
> SU/SF/SD/SL/SC backend (see §1.3 of the guide). The Patrol suites (E) are
> paused, so an E reference below is source only, not a running check.

## Summary

| Measure | Value |
|---|---|
| V1 behaviours testable in CI (📵 and 🚧 excluded) | **50** |
| ✅ verified | **31 (62 %)** |
| ⚠️ partly verified, or an open V1 defect | **17** |
| ❌ gap | **2** |
| V1 device-only (📵), checked at release | 3, plus the device part of 3 ✅ rows |
| V1 not built yet (🚧) | 7 |

This document is the only place that holds these figures; other documents
link here. The share of V1 behaviours verified is shown by CI from lot P3
without blocking. The ⚠️ and ❌ rows are the work list; most map to a V1 ticket that
changes the behaviour first.

## App (Flutter)

### 1. First launch and content (V1)

| Behaviour | Scope | Lowest layer | Tests | Status |
|---|---|---|---|---|
| First launch without network seeds the French → Korean starter lists | V1 | F | `flows/first_launch_flow_test` | ⚠️ the test restores a signed-in session because the app still routes on an account (V1-03/V1-04); the no-network device check is V1-17 |
| Each of the six V1 directions can be chosen, seeds its lists and runs a first session | V1 | F | `flows/first_launch_flow_test`, `integration/seed_starter_lists_test` | ✅ |
| Bundled catalogue is valid and covers the six directions | V1 | U | `seed/seed_catalog_validity_test`, `seed/v1_content_matrix_test`, `seed/korean_subject_particle_lesson_test` | ⚠️ 42 known gaps (lesson pages in the six directions, ko→en grammar texts) tolerated by `test/seed/v1_known_gaps.json`, to fill first (V1-15) |
| Fonts and required resources bundled, nothing fetched from the network at first display | V1 | U + W | — | 🚧 fonts come from `google_fonts` at run time (V1-07) · 📵 check without network |
| Local identity and a migration that keeps lists, FSRS progress, history and study days; reset limited to its scope | V1 | D | — | 🚧 V1-03 |
| Hangul Level 0, without audio | V1 | U + F | — | 🚧 content not delivered yet (V1-15) |

### 2. Lists and words

| Behaviour | Scope | Lowest layer | Tests | Status |
|---|---|---|---|---|
| Create a list | V1 | D + W | `integration/vocabulary_list_test`, `widget/screens/lists_screen_test`, `flows/own_list_flow_test` | ✅ |
| Rename a list | V1 | D + W | `integration/vocabulary_list_test`, `widget/screens/lists_screen_test` | ✅ |
| Delete a list (soft delete, no cascade) | V1 | D + W | `integration/vocabulary_list_test`, `widget/screens/lists_screen_test` | ✅ |
| Add, edit and delete a word | V1 | D + W | `integration/concept_variant_test`, `widget/screens/list_detail_screen_test`, `flows/own_list_flow_test` | ✅ |
| Word-count bookkeeping | V1 | D | `integration/concept_variant_test` | ✅ |
| Library by keyboard (Tab then Enter opens a list) and readable “New list” button | V1 | W | `widget/screens/lists_screen_test` | ⚠️ defects to fix first: V1-11 (M09, M16) |
| Adopt a starter list before editing it | V1 | W | `widget/screens/list_detail_starter_adoption_test`, `unit/list_creation_seeding_test` | ✅ |
| Smart lists (due now, in progress) across lists | V1 | D + W | `integration/smart_lists_test`, `widget/screens/lists_screen_test` | ✅ |
| Free quota: 3 lists and 50 words per list lead to the paywall | V3 | D + W | `integration/paywall_gate_test`, `widget/screens/list_detail_screen_test` | ✅ (V1 removes these caps: V1-06) |

### 3. Study

| Behaviour | Scope | Lowest layer | Tests | Status |
|---|---|---|---|---|
| Session setup and free practice (what, direction, mode) | V1 | W | `widget/screens/start_session_screen_test`, `widget/screens/free_practice_sheet_test`, `widget/screens/localized_free_practice_test` | ✅ |
| Plateau → daily path → due review → quiz | V1 | W | `widget/screens/v3_home_screen_test`, `widget/screens/daily_path_screen_test`, `widget/screens/parcours_screen_test`, `widget/screens/quiz_screen_test` | ✅ |
| Session assembly (both directions, cap, padding, drop rule) | V1 | U + D | `unit/quiz/session_assembly_test`, `integration/quiz_load_cards_test`, `integration/quiz_elision_playability_test` | ✅ |
| Flashcards: flip, self-grade, FSRS good/again saved once | V1 | W | `widget/screens/quiz_screen_test`, `flows/first_launch_flow_test` | ⚠️ a failed FSRS write is shown as saved (V1-08) |
| Typing: verdicts, KO→FR, controls reachable with keyboard and large text | V1 | U + W | `unit/core/answer_validator_test`, `unit/answer_validator_test`, `widget/screens/quiz_screen_test`, `flows/own_list_flow_test` | ⚠️ answers that change meaning are accepted (V1-09) |
| Answer validation (accents, typos, Korean particles, multi-word) | V1 | U | `unit/core/answer_validator_test`, `unit/answer_validator_test` | ⚠️ false positives to fix first (V1-09) |
| FSRS scheduling (states, intervals, lapses) | V1 | U | `unit/fsrs_algorithm_test`, `unit/quiz/fsrs_algorithm_test`, `unit/quiz/submit_answer_usecase_test` | ⚠️ durable grading after a failure (V1-08) |
| Hands-free quiz: turn machine, cues, auto-advance, retries | V1 | U + W | `unit/quiz_orchestration/voice_turn_machine_test`, `unit/quiz_orchestration/audio_director_test`, `unit/quiz/hf_cue_test`, `unit/quiz/audio_policy_test`, `widget/screens/quiz_screen_test` | ⚠️ no Flow test of a whole hands-free session; device E2E paused |
| Phone and on-device Whisper recognition, race between engines | V1 | U | `unit/speech/*` (stt_race, phone/system/whisper engines, whisper pipeline, shared PCM capture) | ✅ logic · 📵 real microphone |
| Whisper model downloaded only with the learner's consent, size shown | V1 | W | `unit/speech/verified_model_store_test` checks the download, not the consent | 🚧 not built: today race mode downloads the model (about 142 MB) without asking, `quiz_screen.dart` `ensureModel()` (V1-23) |
| Hands-free works with the phone engine alone, without the Whisper model or network | V1 | W | `unit/speech/stt_race_test` covers the race logic | ⚠️ no test runs the mode without the model and without network (V1-23) |
| Microphone refused, recognition or voice unavailable: clear message and fallback to typing | V1 | W | `widget/screens/quiz_screen_test` (failure message, safe retry after a refused permission) | 🚧 the fallback to typing is not built (V1-23) |
| Speech language codes for the six directions, FR↔EN included | V1 | U | `unit/core/languages_test`, `unit/speech/phone_stt_engine_test` | ✅ mapping · 📵 installed voices and language packs |
| Phone text-to-speech (rate, pitch, playback) | V1 | U | `unit/audio/flutter_tts_service_test`, `unit/audio/audio_player_service_test`, `unit/audio/sound_effects_service_test` | ✅ logic · 📵 audio output |
| Session summary with score | V1 | W | `widget/screens/quiz_screen_test`, `flows/quiz_history_flow_test` | ✅ |
| Session recorded in the history | V1 | D + F | `integration/quiz_session_history_test`, `integration/quiz_session_dao_test`, `flows/quiz_history_flow_test` | ✅ |
| In-app review prompt (5th session) | V1 | — | — | 📵 native plugin |

### 4. Grammar lessons

| Behaviour | Scope | Lowest layer | Tests | Status |
|---|---|---|---|---|
| A lesson stays locked until its vocabulary is known | V1 | W + F | `widget/screens/home_lesson_availability_test`, `widget/screens/grammar_reader_eligibility_test`, `flows/grammar_lesson_flow_test` | ✅ |
| Lesson reading and typed drill count toward rule mastery | V1 | D + F | `integration/grammar_session_test`, `widget/screens/grammar_lesson_screen_test`, `flows/grammar_lesson_flow_test` | ✅ |
| Drill generation for Korean and Latin-script languages | V1 | U | `unit/grammar/grammar_drill_generator_test`, `unit/grammar/korean_grammar_test`, `unit/grammar/latin_grammar_test`, `unit/grammar/grammar_provider_test` | ✅ |

### 5. Progress and statistics

| Behaviour | Scope | Lowest layer | Tests | Status |
|---|---|---|---|---|
| Streak day rules (same day, +1, reset) | V1 | U | `unit/social/streak_test`, `integration/reminder_civil_day_test` | ✅ |
| Streak shown on the plateau and the profile | V1 | W | none asserts the displayed value | ❌ |
| Mastery rule (review state and ≥ 21 days) | V1 | U | `unit/quiz/fsrs_algorithm_test`, `unit/data/variant_progress_dto_test`, `integration/list_stats_test` | ✅ |
| History list and mastered-over-time chart | V1 | W + D | `widget/screens/profile_stats_screen_test`, `integration/quiz_session_history_test` | ⚠️ mastered count doubled across directions, totals capped at 100 sessions (V1-13: M14, M15) |
| Per-list stats (total, mastered, due) and progress reset | V1 | D | `integration/list_stats_test` | ✅ |
| Progress screen back navigation and localized aggregates | V1 | W | `widget/screens/profile_stats_screen_test` | ⚠️ defects to fix first: V1-12 and V1-13 |

### 6. Reminders

| Behaviour | Scope | Lowest layer | Tests | Status |
|---|---|---|---|---|
| Daily reminder and streak warning scheduling rules | V1 | U | `unit/notifications/notification_schedule_test`, `unit/notifications/authenticated_reminders_policy_test` | ✅ |
| Settings screen: toggles, time, cancel and reschedule | V1 | W + F | `widget/screens/notification_settings_screen_test`, `flows/reminder_flow_test` | ✅ |
| Reminders restored at startup from saved preferences | V1 | W | `widget/screens/authenticated_reminders_test` | ⚠️ tested on a signed-in account; V1-04 moves reminders to the local model |
| “Test notification” button | V1 | W | `widget/screens/notification_settings_screen_test` | ⚠️ records defect M11 (V1-14) |
| Android 13 permission and exact-alarm refusal | V1 | W | `widget/screens/notification_settings_screen_test` | ⚠️ records defect M12 (V1-14) |
| Actual notification delivery | V1 | — | — | 📵 native plugin |

Une annulation invalide une programmation de même identifiant encore en
attente du fuseau. Les commandes envoyées au système sont ordonnées par
identifiant, y compris lorsqu'une annulation globale doit attendre une
programmation déjà transmise.
Le parcours authentifié charge les préférences avant de programmer les
rappels. Le rappel de série est annulé pour une série vide, expirée ou une
journée déjà étudiée. Il ne protège qu'une chaîne qui finit la veille civile.
La déconnexion annule aussi le rappel de série, y compris pendant la lecture
du fuseau ou le chargement du texte. Le bilan de quiz marque la journée
étudiée localement et annule le rappel avant d'attendre le profil distant.
Au redémarrage, les dates civiles durables de SQLite, acquittées ou en attente,
confirment la journée étudiée et peuvent prolonger un profil encore ancien.
La dernière plage contiguë ajuste le nombre annoncé ; un jour manquant rompt
la chaîne. Les seuls timestamps des anciennes séances ne prouvent aucune date.
Les plages locale et distante se réunissent par leurs deux bornes lorsqu'elles
se recouvrent ou se touchent, même si elles finissent le même jour. Un jour
localement étudié annule explicitement l'identifiant natif commun aux comptes :
la bascule directe de compte et la reprise d'une annulation refusée sont
couvertes, sans dépendre de l'annulation précédente du quiz.
Les deux rappels utilisent les textes FR, EN ou KO de la langue d'interface,
avec reprogrammation au changement de langue.

### 7. Import and export

| Behaviour | Scope | Lowest layer | Tests | Status |
|---|---|---|---|---|
| JSON export and import round trip | V1 | D + F | `integration/share_import_test`, `flows/import_list_flow_test` | ✅ |
| A damaged file is refused and adds nothing | V1 | D + F | `integration/share_import_test`, `flows/import_list_flow_test` | ⚠️ malformed tags are accepted and leave an unreadable list (M04), and the message is raw English (V1-10) |
| File picker errors (cancel, no_activity, already_active) are handled | V1 | W | — | ❌ the picker call is outside the error handling (M17, V1-10) |
| Share sheet and file picker themselves | V1 | — | — | 📵 plugins |
| Import through a share link (`vocabkr://import`) | V2 | W | `widget/screens/import_from_link_screen_test`, `unit/incoming_link_dispatcher_test` | ✅ (OS intent routing 📵) |

### 8. Settings

| Behaviour | Scope | Lowest layer | Tests | Status |
|---|---|---|---|---|
| Theme: switch, persist, restore | V1 | U + F | `unit/settings/settings_provider_test`, `widget/screens/settings_screen_test`, `flows/settings_flow_test` | ✅ |
| App language changes the whole app | V1 | F | `flows/settings_flow_test` | ✅ |
| Default language pair | V1 | U | `unit/providers/default_pair_provider_test` | ✅ |
| Sampled screens mount in both themes | V1 | W | `widget/theme_sweep_test` | ✅ (appearance itself: Golden, lots 5a/5b) |

### 9. Navigation and shell

| Behaviour | Scope | Lowest layer | Tests | Status |
|---|---|---|---|---|
| Five tabs, keyboard and selection, contrast at 320 px and double text | V1 | W | `widget/screens/app_shell_test`, `widget/navigation/dive_in_page_test` | ✅ |
| Routing: signed-out learner kept on Welcome | V2 | F | `flows/navigation_flow_test` | ✅ (today's gate, outside the V1 count: V1-03/V1-04 replace it with a local identity) |
| Unknown address shows a page | V1 | F | `flows/navigation_flow_test` | ⚠️ raw English text (V1-06) |
| Offline banner | V1 | W | `widget/screens/app_shell_test` | ✅ |
| V1 path without account, sign-in, paywall, social, AI or link sharing; commercial caps removed | V1 | F | — | 🚧 V1-05 and V1-06 |
| STT engine setting and STT lab kept to diagnostics, outside the V1 path | V1 | W | — | 🚧 V1-23 |
| Splash screen | V1 | W | `widget/screens/splash_screen_test` | ⚠️ waits for Auth and may redirect to Welcome; V1-04 decouples start-up from Auth |

### 10. Accounts and sync (V2)

| Behaviour | Scope | Lowest layer | Tests | Status |
|---|---|---|---|---|
| Sign in, sign up, sign out, password reset, session restore | V2 | U + W | `unit/auth/*`, `widget/screens/auth_screen_test`, `widget/screens/settings_screen_test` | ✅ (email delivery 📵) |
| Local writes survive a dead backend | V2 | D | `integration/offline_resilience_test`, `integration/vocabulary_network_deadline_test` | ✅ |
| Pull sync (idempotent, no clobber, tombstones) | V2 | D | `integration/sync_from_remote_test` | ⚠️ ancestor tombstones on pull (audit 30 Nov) |
| Push sync on reconnect, per-table retry | V2 | D + U | `integration/push_sync_test`, `unit/sync/push_on_reconnect_test` | ✅ |
| Identity migration and owner namespace | V2 | D | `integration/sync_identity_migration_test`, `integration/vocabulary_owner_namespace_test` | ✅ |
| Study days and review events synced | V2 | D | `integration/study_day_sync_test`, `integration/review_event_dao_test` | ✅ |
| Remote datasources against the real backend | V2 | SC | — (fakes only) | ❌ lot S2 |

### 11. AI and remote voice (V2)

| Behaviour | Scope | Lowest layer | Tests | Status |
|---|---|---|---|---|
| Vocabulary assistant context and requests | V2 | D | `integration/vocab_assistant_context_test` | ✅ |
| ElevenLabs voice and speech recognition clients | V2 | U | `unit/audio/elevenlabs_service_test`, `unit/speech/elevenlabs_speech_service_test`, `unit/speech/elevenlabs_stt_engine_test` | ✅ |

### 12. Social (V2 and later)

| Behaviour | Scope | Lowest layer | Tests | Status |
|---|---|---|---|---|
| Friends list, requests, search, remove | V2 | W | `widget/screens/social_screen_test` | ✅ |
| Leaderboard ranking and mapping | V2 | U + W | `unit/social/social_mappers_test`, `widget/screens/social_screen_test` | ✅ |
| Social remote datasource | V2 | U | `unit/social/social_remote_datasource_test` | ⚠️ about 7 % of lines (audit 30 Nov) |
| Challenges | later | — | — | 🚧 stub |

### 13. Subscriptions (V3)

| Behaviour | Scope | Lowest layer | Tests | Status |
|---|---|---|---|---|
| Tier parsing and access rule | V3 | U | `unit/domain/subscription_type_test`, `unit/paywall/subscription_type_test` | ✅ |
| Premium from RevenueCat or the backend, bound to the session | V3 | U | `unit/paywall/is_premium_provider_test` | ✅ |
| Paywall screen (offers, loading, error) | V3 | W | `widget/screens/paywall_screen_test` | ✅ |
| Purchase and restore | V3 | — | — | 📵 store sandbox |

Pendant une relecture RevenueCat, les signaux distincts reçus jusqu'à la
vérification finale de l'identité déclenchent une nouvelle lecture coalescée.
Les échos identiques au résultat confirmé sont absorbés. Le vrai canal SDK
contrôlé couvre octroi et retrait pendant cette vérification, sans prétendre
valider le Store sandbox.

### 14. Developer diagnostics (Dev)

| Behaviour | Scope | Lowest layer | Tests | Status |
|---|---|---|---|---|
| STT lab, near-miss sessions and corpus recorder, refused in release | Dev | U + W | `unit/speech/stt_corpus_recorder_test`, `widget/screens/near_miss_session_screen_test`, `widget/screens/stt_diagnostics_navigation_test`, `test/helpers/check_release_stt_diagnostics.dart` | ✅ (run with `STT_DIAGNOSTICS=true`) |

## Backend (Supabase)

All backend tests run on every PR in the `PR / Provider boundaries` job. None
of the backend is used by V1; it serves V2 and V3.

### 15. Edge functions (list B2, target 7/7)

“Accepted” means a request with a valid credential passes authentication and
reaches the (fake) provider. “Refused” means a request without a valid
credential is refused (401/403). The Supabase gateway also checks the JWT for
every function except `seed-audio-publish` (deployed with `verify_jwt = false`);
that gateway check is not tested here. The provider gate's refusal without a
token is covered once, in B1 (`provider_gate_test.ts`), not function by
function.

| Function | Role | Tests | Accepted | Refused | Status |
|---|---|---|---|---|---|
| `audio-provision` | provision a seed audio clip once, then cache it | `_shared/audio_provision_test.ts` | ✅ | ❌ | ⚠️ |
| `elevenlabs-proxy` | retired endpoint, answers 410 | — | — | — | ❌ |
| `elevenlabs-stt-proxy` | remote speech recognition | `_shared/speech_request_boundary_test.ts`, `_shared/speech_audio_test.ts` | ✅ | ❌ | ⚠️ |
| `generate-grammar-exercises` | AI grammar exercises | `_shared/grammar_exercises_provider_test.ts`, `_shared/anthropic_redirect_test.ts` | ✅ | ❌ | ⚠️ |
| `seed-audio-publish` | publish seed audio (service key only) | `_shared/seed_audio_publisher_test.ts`, `_shared/seed_audio_publisher_auth_test.ts` | ✅ | ✅ (authorization decision; the handler's refusal path is not exercised) | ✅ |
| `vocab-assistant` | AI vocabulary assistant | `_shared/anthropic_redirect_test.ts` (redirect refusal and inherited-language 400) | ✅ | ❌ | ⚠️ |
| `whisper-proxy` | remote Whisper recognition | `_shared/speech_request_boundary_test.ts` | ✅ | ❌ | ⚠️ |

Shared logic (B1): `request_limits_test.ts`, `provider_gate_test.ts`,
`speech_audio_test.ts` and `anthropic_redirect_test.ts` cover the request
limits, the provider gate, audio helpers and the refusal of redirects. List
B2 today: **1/7** meet both criteria; lot S1 brings it to 7/7.

### 16. Database tables (list B3)

“Tests” counts the files of `supabase/tests/` that name the table, without the
migration copies of `supabase/tests/fixtures/`. The
*allowed/refused* matrix per operation and profile is not checked yet: lot S2
builds it from this list.

| Table | Used by | Test files | Status |
|---|---|---|---|
| `vocabulary_lists` | app sync | 21 | ⚠️ matrix to check |
| `word_variants` | app sync | 16 | ⚠️ matrix to check |
| `concepts` | app sync | 15 | ⚠️ matrix to check |
| `variant_progress` | app sync | 8 | ⚠️ matrix to check |
| `friendships` | social | 7 | ⚠️ matrix to check |
| `profiles` | accounts, streak | 7 | ⚠️ matrix to check |
| `challenges` | social (stub) | 5 | ⚠️ matrix to check |
| `review_events` | app sync | 5 | ⚠️ matrix to check |
| `vocabulary_private` (schema) | sync guards | 6 | ⚠️ matrix to check |
| `friend_requests` | social | 4 | ⚠️ matrix to check |
| `published_audio_assets` | seed audio | 5 | ⚠️ matrix to check |
| `audio_generation_leases` | seed audio | 2 | ⚠️ matrix to check |
| `leaderboard_entries` | social | 1 | ⚠️ matrix to check |
| `notifications` | social | 1 | ⚠️ matrix to check |
| `study_private` (schema) | study days | 2 | ⚠️ matrix to check |
| `subscriptions` | V3 | 1 | ⚠️ matrix to check |
| `provider_quota_buckets` | provider quotas | 1 | ⚠️ matrix to check |
| `provider_speech_leases` | remote speech | 1 | ⚠️ matrix to check |
| `e2e_private.accounts` (E2E accounts and isolation) | Patrol | 2 | ⚠️ matrix to check |
| `storage.objects`, audio bucket (policies of migrations 007, 012, 025, 027) | seed and private audio (dedicated suites: `audio_storage_*.sql`) | 9 | ⚠️ matrix to check |

### 17. SQL functions and migrations (list B3)

- **Migrations:** 28 of the 31 files of `supabase/migrations/` are replayed
  from scratch on every PR, starting from `000_complete_setup`, with upgrade
  scenarios from older states (fixtures `90a8298` and `017`).
  `001_initial_schema`, `002_social_tables` and `003_fix_schema` are never
  replayed. ⚠️ — lot S2 replays them or records why they are superseded.
- **SQL functions:** 49 distinct functions (several are redefined by later
  migrations). Every function called by the app or an Edge function is named
  by at least one test file (fixtures excluded). Functions not named by any
  test, 16:
  - triggers and guards: `handle_new_user` (sign-up), `bind_vocabulary_owner`
    (binds a row to its owner), `guard_vocabulary_child_tombstone`,
    `keep_vocabulary_tombstone`, `vocabulary_reference_guards_ready`;
  - in `vocabulary_private`: `keep_vocabulary_write_order`,
    `purged_child_tombstone`, `purged_list_tombstone`,
    `record_vocabulary_pull_change`, `starter_list_identity`;
  - readiness checks: `e2e_private.audio_storage_reads_ready` and
    `audio_storage_writes_ready` gate the seed-audio publisher RPCs
    (`prepare_seed_audio_upload`, `publish_seed_audio_asset`) and
    `e2e_isolation_ready`; `content_read_policies_ready`,
    `guard_trigger_scope_ready` and `review_event_boundary_ready` are reached
    through `e2e_patrol_contract`; `e2e_isolation_ready` itself.
  ⚠️ — lot S2 checks each one and measures statement coverage.

## Lists held at 100 %

These lists are the CI floors of the top layers (guide §1.1). A list item
leaves only on purpose, said in the PR.

### V1 journeys (Flow, target 100 %)

| Journey | Flow test | Status |
|---|---|---|
| First launch, then each of the six directions and a first session | `first_launch_flow_test` | ⚠️ restored signed-in session (V1-03/V1-04) |
| Quiz session with mistakes → score → history | `quiz_history_flow_test` | ✅ |
| Locked grammar lesson → vocabulary → lesson and drill | `grammar_lesson_flow_test` | ✅ |
| Daily reminder moved, turned off, allowed | `reminder_flow_test` | ✅ |
| New list, two typed words, studied at once | `own_list_flow_test` | ✅ |
| List file exported then imported; damaged file refused | `import_list_flow_test` | ⚠️ asserts the raw English message; malformed tags accepted (M04, V1-10) |
| Theme and app language | `settings_flow_test` | ✅ |
| Unknown address shows a page (the signed-out case is V2) | `navigation_flow_test` | ⚠️ raw English text (V1-06) |
| Hands-free quiz session from start to summary | — | ❌ |

5 of 9 are ✅: the hands-free journey has no test, first launch still starts
signed in, and the import and unknown-address journeys assert texts that V1-10
and V1-06 change. A journey is ⚠️ only when its Flow test asserts a behaviour
an open V1 ticket changes; the quiz history, reminder and own-list flows do
not assert the mastered count (V1-13), the Android 13 refusal (V1-14) or a
false positive (V1-09).

### Critical journeys (Device E2E, 2–3, lot 4)

Proposed for lot 4: first launch offline → first session; a typing session
→ history; a hands-free session (the only one that needs a real device for
voice). Lot 4 confirms the list.

### V1 journey screens (Golden, lots 5a and 5b)

Plateau (`v3_home_screen`), daily path, lists, list detail, session setup and
free practice, quiz (flashcards, typing, hands-free), session summary, grammar
list, grammar lesson, progress and history, profile, settings, reminder
settings. Each at 3 sizes, light and dark. Lot 5a starts with the 5 captures
of the former lot 5.

### Critical files (target 100 %, CI floor 95 % per file)

| File | Why |
|---|---|
| `lib/core/utils/fsrs_algorithm.dart` | review scheduling |
| `lib/core/utils/answer_validator.dart` | answer checking and scoring |
| `lib/presentation/providers/quiz/session_assembly.dart` | which cards a session shows |
| `supabase/functions/_shared/request_limits.ts` | server request limits |
| `supabase/functions/_shared/provider_gate.ts` | provider access and cost |
| `supabase/functions/seed-audio-publish/authorization.ts` | publisher authorization |

Lot P3 puts the 95 % per-file floor in CI.
