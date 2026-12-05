# Backend inventory and critical files

> **Inventory of 3 December 2026** (plan [front + back](../plans/2026-12-02-test-pyramid-front-back.md),
> lot P2). The app's V1 behaviours live in the [behaviour catalogue](behaviours.md);
> this page covers what the catalogue leaves out: the Supabase backend (layers
> B1 to B4 of [writing-tests.md §1.3](writing-tests.md#13-backend-pyramid-supabase))
> and the list of critical files, for the app and the backend. It is the
> reference for lots S1 and S2 and the only place that holds the detailed
> state of lists B2, B3 and B4.
>
> **Status:** ✅ verified · ⚠️ partly verified (what is missing is stated) ·
> ❌ not tested.

All backend tests run on every PR in the `PR / Provider boundaries` job. None
of the backend is used by V1; it serves V2 and V3.

## 1. Edge functions (list B2, target 7/7)

“Accepted” means a request with a valid credential passes authentication and
reaches the (fake) provider. “Refused” means a request without a valid
credential is refused (401/403), both when the token is missing and when Auth
rejects it; a test must prove each case at the function's own handler.

- The Supabase gateway also checks the JWT for every function except
  `seed-audio-publish` (deployed with `verify_jwt = false`). That deployment
  setting is checked on every PR by `tool/test_deploy_edge_functions.py`; the
  gateway's own behaviour is not tested.
- The provider gate (`provider_gate.ts`, used by the AI and speech functions)
  is covered in B1 (`provider_gate_test.ts`): missing token, token rejected
  by Auth, user without an id, quota error or spent, failed lease release.
- `audio-provision` authenticates on its own, without the provider gate: its
  refusals are proved at its handler like the others.
- `handler_refusals_test.ts` proves both refusals (no token, and a token
  rejected by Auth) at each handler, with no call past Auth;
  `entrypoints_test.ts` proves that each `index.ts` registers exactly one
  handler, which answers the method check (405, or 410 for the retired one).

| Function | Role | Tests | Accepted | Refused | Status |
|---|---|---|---|---|---|
| `audio-provision` | provision a seed audio clip once, then cache it | `_shared/audio_provision_test.ts`, `_shared/handler_refusals_test.ts` | ✅ | ✅ | ✅ |
| `elevenlabs-proxy` | retired endpoint, answers 410 | `_shared/handler_refusals_test.ts` (410 to every request) | — | ✅ 410 | ✅ |
| `elevenlabs-stt-proxy` | remote speech recognition | `_shared/speech_request_boundary_test.ts`, `_shared/speech_audio_test.ts`, `_shared/handler_refusals_test.ts` | ✅ | ✅ | ✅ |
| `generate-grammar-exercises` | AI grammar exercises | `_shared/grammar_exercises_provider_test.ts`, `_shared/anthropic_redirect_test.ts`, `_shared/ai_assistants_test.ts`, `_shared/handler_refusals_test.ts` | ✅ | ✅ | ✅ |
| `seed-audio-publish` | publish seed audio (service key only) | `_shared/seed_audio_publisher_test.ts`, `_shared/seed_audio_publisher_auth_test.ts`, `_shared/handler_refusals_test.ts` | ✅ | ✅ 403 | ✅ |
| `vocab-assistant` | AI vocabulary assistant | `_shared/anthropic_redirect_test.ts`, `_shared/ai_assistants_test.ts`, `_shared/handler_refusals_test.ts` | ✅ | ✅ | ✅ |
| `whisper-proxy` | remote Whisper recognition | `_shared/speech_request_boundary_test.ts`, `_shared/speech_audio_test.ts`, `_shared/handler_refusals_test.ts` | ✅ | ✅ | ✅ |

Shared logic (B1): `request_limits_test.ts`, `provider_gate_test.ts`,
`speech_audio_test.ts` and `anthropic_redirect_test.ts` cover the request
limits, the provider gate, audio helpers and the refusal of redirects. List
B2: **7/7** since lot S1. A test of `handler_refusals_test.ts` compares its
functions to `deployable-functions.json`, so CI fails if a deployable function
loses its refusal test (or the 410 test).

## 2. Database tables (list B3)

“Tests” counts the files of `supabase/tests/` that name the table, without the
migration copies of `supabase/tests/fixtures/` and without
`access_matrix.sql`, which names them all.

Since lot S2a, [`access_matrix.sql`](../../supabase/tests/access_matrix.sql)
holds the *allowed/refused* outcome of every (table, operation, profile) and
checks it on every PR: 27 targets (the tables below, the subscription fields
of `profiles` apart, two kinds of `storage.objects` rows, the private tables
and the `vocabulary_private.current_vocab_audio_objects` view) × select, insert,
update, delete × anonymous, other user, owner, service role. It fails when an
outcome changes, when a statement errors for another reason than a refusal
(SQLSTATE 42501 or no row reached), when a target has no fixture row (so a
refusal is never an empty table), and when a table or view outside the
system schemas and `auth` is missing from it. It runs on the database built
from `000` and on the three upgraded databases (from `012`, `015` and `017`);
a database that once received the archived `001` to `003` is not covered. A friend's access (lists shared
with friends, the challenged side of a challenge) stays with
`friendship_consent.sql` and `challenge_list_boundaries.sql`.
The file is the reference for each cell; `storage.buckets` belongs to Supabase
and is checked on the real stack (list B4, §5).

The bootstrap now grants every new `public` table to `anon` as Supabase does,
so anonymous access is decided by the migrations, as in production.

Allowed today and already tracked by the
[release triage](../audits/2026-11-28-release-triage.md) (the matrix records
the current outcome; the fix changes the cell):

- **M01**, closed by V2-04: a signed-in user can set `subscription_type` and
  `is_premium` on their own profile and write their own `subscriptions` row.
  The app already reads `subscription_type` to lift the free list and word
  limits (`isPremiumProvider`, `vocabulary_provider.dart`), so a free account
  can lift them through the API today;
- **M19**: a signed-in user can write their own `leaderboard_entries` score;
- public profile fields, an open decision of the triage before any social
  return: `profiles` and `leaderboard_entries` are readable without a session.

| Table | Used by | Test files | Status |
|---|---|---|---|
| `vocabulary_lists` | app sync | 21 | ✅ matrix |
| `word_variants` | app sync | 16 | ✅ matrix |
| `concepts` | app sync | 15 | ✅ matrix |
| `variant_progress` | app sync | 8 | ✅ matrix |
| `friendships` | social | 7 | ✅ matrix |
| `profiles` | accounts, streak | 7 | ✅ matrix |
| `challenges` | social (stub) | 5 | ✅ matrix |
| `review_events` | app sync | 5 | ✅ matrix |
| `vocabulary_private` (schema) | sync guards | 6 | ✅ matrix |
| `friend_requests` | social | 4 | ✅ matrix |
| `published_audio_assets` | seed audio | 5 | ✅ matrix |
| `audio_generation_leases` | seed audio | 2 | ✅ matrix |
| `leaderboard_entries` | social | 1 | ✅ matrix |
| `notifications` | social | 1 | ✅ matrix |
| `study_private` (schema) | study days | 2 | ✅ matrix |
| `subscriptions` | V3 | 1 | ✅ matrix |
| `provider_quota_buckets` | provider quotas | 1 | ✅ matrix |
| `provider_speech_leases` | remote speech | 1 | ✅ matrix |
| `e2e_private.accounts` (E2E accounts and isolation) | Patrol | 2 | ✅ matrix |
| `storage.objects`, audio bucket (policies of migrations 007, 012, 025, 027) | seed and private audio (dedicated suites: `audio_storage_*.sql`) | 9 | ✅ matrix |

## 3. SQL functions and migrations (list B3)

- **Migrations:** all 28 files of `supabase/migrations/` are replayed from
  scratch on every PR, starting from `000_complete_setup`, with upgrade
  scenarios from older states (fixtures `90a8298` and `017`).
  `tool/test_backend_lists.py` fails CI if a file there is not replayed, or
  replayed twice. ✅ The first drafts `001_initial_schema`,
  `002_social_tables` and `003_fix_schema` (`001` fails on an empty
  database) moved to
  [`supabase/archive/migrations/`](../../supabase/archive/migrations/README.md)
  in lot S2a: `000` replaces them for every new database and for CI. Whether
  an existing database received them is unknown; its README says what to
  check before reactivating one.
- **SQL functions:** 49 distinct functions (several are redefined by later
  migrations). Every function called by the app or an Edge function is called
  (`name(`, outside a comment) by at least one test file that CI runs
  (fixtures excluded); `tool/test_backend_lists.py` checks it on every PR, E2E
  tools included, and fails on an `.rpc(` call whose name it cannot read. ✅
- **Statement coverage (lot S2b):** the 27 PL/pgSQL functions of the project
  are measured by the `plpgsql_check` profiler, preloaded in the PostgreSQL of
  the `PR / Provider boundaries` job. `tool/check-sql-coverage.py` merges the
  statements run in the fresh, upgraded (012, 015, 017) and activation-bundle
  databases and fails below 90 % for all functions together or for any one of
  them. 98.0 % (292/298) on 4 December 2026, lowest function
  `e2e_private.reset_e2e_account()` at 90.9 %: its two uncovered statements
  are postcondition checks that no state reaches. The refusals and early
  returns that no other suite reached are proved by
  [`plpgsql_branches.sql`](../../supabase/tests/plpgsql_branches.sql). ✅
  The 30 SQL-language functions are outside the profiler. Those that no
  test calls by name are reached through another function: the builders
  `purged_child_tombstone` and `purged_list_tombstone` through
  `vocabulary_purge_ack`, `starter_list_identity` through the purge
  triggers, and the readiness checks and partial contracts
  (`e2e_isolation_ready`, `vocabulary_reference_guards_ready`,
  `e2e_private.audio_storage_reads_ready`, `audio_storage_writes_ready`,
  `content_read_policies_ready`, `guard_trigger_scope_ready`,
  `review_event_boundary_ready` and the five `e2e_patrol_*_contract`
  parts) through `e2e_patrol_contract` or the seed-audio publisher RPCs.


## 4. Critical files

Target and floor: [writing-tests.md §1.1](writing-tests.md#11-coverage-rules).

| File | Why |
|---|---|
| `lib/core/utils/fsrs_algorithm.dart` | review scheduling |
| `lib/core/utils/answer_validator.dart` | answer checking and scoring |
| `lib/presentation/providers/quiz/session_assembly.dart` | which cards a session shows |
| `supabase/functions/_shared/request_limits.ts` | server request limits |
| `supabase/functions/_shared/provider_gate.ts` | provider access and cost |
| `supabase/functions/seed-audio-publish/authorization.ts` | publisher authorization |
| `supabase/functions/_shared/fetch_without_redirects.ts` | no secret or personal data sent on a redirect |

The backend files are checked on every PR by `tool/check-deno-coverage.py`
(95 % floor per file; all four at 100 % on 3 December 2026). The app files have
no per-file floor: Thomas decided on 5 December that the app keeps one global
90 % floor ([behaviour plan](../plans/2026-12-02-tests-by-behaviour.md#décisions-de-thomas-du-5-décembre)).

## 5. Local Supabase (list B4)

Since lot S2c, [`local_stack.py`](../../supabase/tests/local_stack.py) runs on
the PRs that touch the backend, and every night, against the real stack (Auth, Storage, PostgREST, Edge runtime) that
`tool/local-supabase.py` starts with every migration and the frozen bundle of
each deployable function. Requests that pass authentication stop before any
provider (full quota, unknown variant, empty batch): no AI or audio service
is called.

| Target | Cases | Status |
|---|---|---|
| Account journeys | sign-up, sign-in (and a wrong password), refresh, expired token (refused by Auth and PostgREST, with a fresh-token control), sign-out (Auth and refresh refused after it), password reset (the email reaches Mailpit) | ✅ |
| Buckets (1/1, list read from `storage.buckets`) | `vocab-audio`: service role uploads; the owner reads their folder; another user and an anonymous client cannot read; a user can neither upload nor delete. `storage.buckets`: a user lists none and cannot create one; the bucket stays private | ✅ |
| Edge functions (7/7, list read from `deployable-functions.json`) | each one accepted with a user token (429 at full quota, 404 for an unknown variant, 410 for `elevenlabs-proxy`) and refused by the gateway without a token; with only the publishable key (which passes the gateway) or the legacy public key as token, refused by each function's own message (6/7: `elevenlabs-proxy` answers its 410 to every caller); `seed-audio-publish` accepted with the service-role JWT and the secret key, refused with a user token, either public key or nothing | ✅ |
| Sensitive B3 rules through the REST API | another user cannot read, update or delete a private list (no client may delete a list) nor read its progress; an anonymous client cannot read lists; a user can neither read quotas nor call `consume_provider_quota` | ✅ |

The local stack signs up without email confirmation, so sign-up returns a
session at once. The app also handles a pending confirmation (no session);
that path and the link of the reset email are not exercised here.

After sign-out, PostgREST still accepts the access token until it expires (one
hour): Supabase checks the session only in Auth. The test records Auth's
refusal and the revoked refresh token, not a PostgREST refusal.

