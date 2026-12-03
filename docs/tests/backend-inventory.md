# Backend inventory and critical files

> **Inventory of 3 December 2026** (plan [front + back](../plans/2026-12-02-test-pyramid-front-back.md),
> lot P2). The app's V1 behaviours live in the [behaviour catalogue](behaviours.md);
> this page covers what the catalogue leaves out: the Supabase backend (layers
> B1 to B3 of [writing-tests.md §1.3](writing-tests.md#13-backend-pyramid-supabase))
> and the list of critical files. It is the reference for lots S1 and S2.
>
> **Status:** ✅ verified · ⚠️ partly verified (what is missing is stated) ·
> ❌ not tested.

All backend tests run on every PR in the `PR / Provider boundaries` job. None
of the backend is used by V1; it serves V2 and V3.

## 1. Edge functions (list B2, target 7/7)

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

## 2. Database tables (list B3)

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

## 3. SQL functions and migrations (list B3)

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


## Critical files (target 100 %, CI floor 95 % per file)

| File | Why |
|---|---|
| `lib/core/utils/fsrs_algorithm.dart` | review scheduling |
| `lib/core/utils/answer_validator.dart` | answer checking and scoring |
| `lib/presentation/providers/quiz/session_assembly.dart` | which cards a session shows |
| `supabase/functions/_shared/request_limits.ts` | server request limits |
| `supabase/functions/_shared/provider_gate.ts` | provider access and cost |
| `supabase/functions/seed-audio-publish/authorization.ts` | publisher authorization |

No CI check yet. Lot S1 adds it for the backend files with the Deno coverage;
for the app files it waits for Thomas's decision on line floors in the
[behaviour plan](../plans/2026-12-02-tests-by-behaviour.md#décisions-attendues-de-thomas).
