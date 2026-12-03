# Superseded migrations

`001_initial_schema.sql`, `002_social_tables.sql` and `003_fix_schema.sql` are
the first schema drafts. `supabase/migrations/000_complete_setup.sql` replaces
all three for every new database and for CI, which start from `000` and then
apply `004` onwards.

Whether an existing database once received them is not known: `003` renames
the columns that `001` creates, so a database with the `001` schema existed.
Such a database could keep objects that `000` and later migrations never
remove, for example the `friend_requests_own` and `friendships_own` policies
of `001` if `003` was not applied. The access matrix (`supabase/tests/access_matrix.sql`)
only proves the schema built from `000`: check the policies of an existing
project before reactivating it.

They are kept here for history only and must not be applied again: `001` fails on
an empty database (its friend-list policy references `friendships` before the
table exists), and on a database built from `000` it fails on the tables that
already exist. Moved out of `supabase/migrations/` by lot S2a of the
[test pyramid plan](../../../docs/plans/2026-12-02-test-pyramid-front-back.md),
so that every file left there is replayed by CI
(`tool/test_backend_lists.py`).
