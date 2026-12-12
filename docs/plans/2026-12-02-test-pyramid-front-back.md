# Plan — front + back test pyramids, targets per level

*Translated from French on 9 December 2026; the original is in the git
history of this file.*

**Approved by Thomas on 2 December 2026.** Follows the
[plan of tests at 90 %](2026-11-30-test-pyramid.md), whose lots 0 to 3 are
delivered. One PR per lot, in order; each lot starts only after the
previous one is merged. Thomas's project rule: once this plan is approved, the
lots follow one another without a new agreement for each lot; the session stops and
warns him if a lot fails or goes outside the plan. Each lot that changes a target, a
floor or a status figure updates, in the same PR, `writing-tests.md`
§1, `docs/tests/README.md`, `PROJECT_STATUS.md` and, for the backend,
[`backend-inventory.md`](../tests/backend-inventory.md), the only place that
details the state of lists B2 and B3. The levels, targets and floors are authoritative in
[writing-tests.md §1](../tests/writing-tests.md#1-the-test-pyramids).

## Thomas's decisions (2 December)

- Two pyramids: the Flutter app and the Supabase backend.
- No target below 90 %; global CI floor of the app at 90 %.
- Upper levels measured as lists (journeys, screens, tables, functions,
  contract methods): target and CI floor at 100 %.
- Critical files: target 100 %, CI floor 95 % per file.
- The backend tests (lots S1 and S2) are brought forward **before V2**, in the
  order below: Thomas approved this order, local Supabase included, rather than
  waiting for accounts to come back. This replaces, for these tests only, the
  "Out of plan" and recommendation A of the plan of 30 November. Staying in V2:
  the Patrol suites with accounts (level B6) and the new app-side tests of
  sync, purchases, social and STT.
- Lot 5 of the plan of 30 November (5 screenshots) is replaced by lots 5a
  and 5b (taken over by lot F of the "tests by behaviour" plan, see the
  refocus of 3 December).

## Starting point (`main` at `12953cb`)

- App: U, W, D and F run on every PR, 90.2 % excluding generated code in CI.
  No measure per folder. E2E stopped, no golden.
- Backend: `supabase/tests/` (29 SQL files, including seeding and
  setup, 3 shell scripts, 1 Python script and `fixtures/`) runs on a
  throwaway PostgreSQL, and 9 Deno test files run on every PR
  (`PR / Provider boundaries`). 6 Edge functions out of 7 are touched by a
  test, but only `seed-audio-publish` also checks the refusal without
  credentials, at the level of its authorisation decision and not up to the handler
  (list B2 at 0/7, see the [backend inventory](../tests/backend-inventory.md)): `vocab-assistant` only on the redirect refusal,
  `elevenlabs-proxy` (entry point removed, 410 response) not at all. No
  Deno or SQL coverage; no test on a real Supabase stack and no contract
  test with the app.

## Refocus of 3 December

The ["tests by behaviour" plan](2026-12-02-tests-by-behaviour.md), approved
the same day, delivered at lot A (PR no. 39) the
[V1 behaviour catalogue](../tests/behaviours.md) with its CI check.
It is authoritative for the app. On 3 December Thomas chose to narrow this plan to the
backend:

- the app inventory planned at lot P2 is dropped (PR no. 40 closed); P2
  only delivers the [backend inventory](../tests/backend-inventory.md) and the
  list of critical files;
- the per-folder measure of the app (former P3) is dropped: Thomas keeps
  the global line threshold on 5 December ("tests by behaviour" plan); Deno
  coverage moves to lot S1;
- the app lots (4 Android E2E, 5a and 5b golden, iOS, 6 docs) are taken over by
  lots E, F and G of the "tests by behaviour" plan. Thomas had approved
  here the goldens of every screen of the V1 journeys (3 sizes, light and
  dark) and the weekly iOS E2E: these extensions are to be discussed again with
  those lots.

## The lots

| Lot | Content | Done when |
|---|---|---|
| **P1 — Pyramids in the docs** | `writing-tests.md` §1, `docs/tests/README.md`, this plan | Delivered (PR no. 38) |
| **P2 — Backend inventory** | [`backend-inventory.md`](../tests/backend-inventory.md): Edge functions (list B2), tables and `storage.objects` (list B3), SQL functions and migrations, critical files | Delivered (PR no. 42) |
| **S1 — Missing server tests** | Extract a testable `handler.ts` from `vocab-assistant` and test it (accepted and refused cases); test of the 410 of `elevenlabs-proxy`; refusal tests without credentials (and with a token refused by Auth) for `audio-provision`, `whisper-proxy`, `elevenlabs-stt-proxy`, `generate-grammar-exercises` and the handler of `seed-audio-publish`; `// Layer SU\|SF` line at the top of the Deno tests; Deno coverage shown in CI and B1 and B2 floors set ("measure − 0.5"); 95 % floor for the critical server files; list B2 from 0/7 to 7/7 | Delivered (PR no. 43) |
| **S2 — Local Supabase and contract** | `supabase start` in CI, B4 targets, B5 contract tests of the Dart datasources, B3 matrix per table and `storage.objects`, migrations 001 to 003 replayed or declared replaced, SQL functions without a test, SQL coverage (`plpgsql_check`) | CI green |
| S2a | B3 access matrix (`access_matrix.sql`), migrations 001 to 003 archived as replaced by 000, lists of migrations and called SQL functions checked in CI (`tool/test_backend_lists.py`) | Delivered (PR no. 45) |
| S2b | SQL statement coverage (`plpgsql_check`), 90 % floor | Delivered |
| S2c | `supabase start` in CI, B4 targets (accounts, buckets, Edge functions through the real stack), `storage.buckets` | Delivered |
| S2d | B5 contract tests of the Dart datasources against local Supabase | — |
