# Superseded migrations

`001_initial_schema.sql`, `002_social_tables.sql` and `003_fix_schema.sql` are
the first schema drafts. `supabase/migrations/000_complete_setup.sql` replaces
all three: every database, CI and the hosted project alike, starts from `000`
and then applies `004` onwards.

They are kept here for history only and must never be applied: `001` fails on
an empty database (its friend-list policy references `friendships` before the
table exists), and on a database built from `000` it fails on the tables that
already exist. Moved out of `supabase/migrations/` by lot S2a of the
[test pyramid plan](../../../docs/plans/2026-12-02-test-pyramid-front-back.md),
so that every file left there is replayed by CI
(`tool/test_backend_lists.py`).
