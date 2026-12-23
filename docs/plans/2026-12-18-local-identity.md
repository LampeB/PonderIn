# Local identity and takeover of existing data (V1-02)

**Status:** accepted; Thomas chose the three options recommended in
[Decisions of Thomas](#decisions-of-thomas) on 18 December 2026. Every
install, Thomas's device included, is taken over by the fixed rule of
decision 2, with no confirmation step (Thomas, 18 December).
**Ticket:** V1-02 of the [offline V1 plan](2026-11-29-offline-v1.md).
**Unblocks:** V1-03 (identity and migration), then V1-04 (startup without Auth).
**Code read:** `main` at `0a7c20e`. No application code is changed by this page.
**Implemented:** V1-03 and V1-04, 18 December 2026; see
[Implementation](#implementation-v1-03-and-v1-04).

## Why

V1 opens with no account and no network
([decision of 28 November](../decisions/2026-11-28-offline-v1-and-release-phases.md)).
Today every owner of local data is the Supabase user id. Without a session
there is no owner, so the app shows the sign-in screen (OFF-02), and parts of
the progress come from the server (LIFE-05). This page fixes who owns local
data in V1, what a reset clears, and which existing data a current install
keeps.

**Who is affected.** No one outside the project has used the app, and V1 has
never shipped (Thomas, 18 December 2026). The only existing data are
Thomas's own installs and test accounts. The takeover below keeps them, as
the [release roadmap](../release-roadmap.md) asks, and the risks it names
(lost streak, wrong set chosen) concern only those installs.

## Inventory of the Auth dependencies

| Area | Today | Tie to Auth |
| --- | --- | --- |
| Startup | `lib/main.dart` calls `Supabase.initialize` and `PurchaseService.configure` (RevenueCat) before `runApp`. | Blocking SDK start. |
| Router | `lib/app.dart` redirects on `Supabase.instance.client.auth.currentUser`. | No session means the sign-in screen. |
| Current owner | `currentUserProvider` (`auth_provider.dart`) reads `authStateProvider`; about 20 files read it. | Every owner below comes from it. |
| SQLite owners | One database for the device (`driftDatabase(name: storageName)`, schema 16). `vocabulary_lists.owner_id`; `user_id` in `variant_progress`, `review_events`, `quiz_sessions`, `grammar_progress` (row id `<userId>\|<ruleId>`), `quiz_study_days`. Concepts and variants belong to their list. | Owner value is the Supabase user id. |
| Owner-keyed metadata | `shared_import_bootstrap` holds, under ids that embed the owner, the starter aliases (`starter-alias:<kind>:<ownerId>:<id>`, `vocabulary_list_dao.dart`), the wire-id mappings (`vocabulary-wire-ids:<owner>`, `data/sync/vocabulary_sync_ids.dart`), the restore checkpoint (`vocabulary-pull:<owner>`, `vocabulary_repository_impl.dart`), the writer id and sequence (`vocabulary-write-order:<owner>`, `data/sync/vocabulary_write_order.dart`); it also holds the snapshots of shared imports waiting for their first upload, under the raw id of their list or content row (`rememberSharedImport`), so their owner is the owner of that row; `pull_last_mutation` keeps the pull state per `owner_id` (`pull_mutations.dart`); the drift update key `outbound:<userId>` (`app_database.dart`). | Owner value is the Supabase user id. |
| Owner filters | Several DAO reads take a nullable owner where null means every owner (for example `VocabularyListDao.watchById`, `getUnsyncedLists`, `getPendingListIds`, and the same pattern in `ConceptDao`). | Isolation between owners is not guaranteed by every query. |
| Sign-out | Rows of the account stay in the database; nothing is wiped. | A device can hold rows of several owners. |
| Seeding | `seedStarterListsProvider` waits for a user id and for the pull sync; flag `seeded_starter_v3_<userId>_<pair>` in SharedPreferences. | No user, no starter lists. |
| Progress and streak | Local study days in `quiz_study_days`; the streak shown also reads `currentStreak` and `lastStudyDate` from the server profile, which is not stored on the device. | Server part lost offline (LIFE-05). |
| Reminders | `authenticatedRemindersProvider` restores reminders only with a profile; reminder settings are device-wide SharedPreferences keys. | Reminders need a profile. |
| Sync queue | The `is_synced` flags are the outbound queue (`data/sync/push_sync.dart`); pull runs on sign-in. | Push and pull need a session. |
| Settings | Language pair, audio, script, STT mode, notification times: device-wide SharedPreferences keys. | None. |
| Reset | Only the test-tools "reset progress" (`resetProgressProvider`, `ProgressDao.deleteAllProgress`) deletes the word progress (`variant_progress`) of one user id, on the server then on the device ([test tools](../test-tools.md), batch 3). | Uses the user id. |
| Native SDKs | Supabase, RevenueCat; postponed features are isolated by V1-05. | Out of this page. |

## The V1 local identity

1. **One local profile per install.** A new table `local_profile` holds one
   row: `id` (text, the owner value), `created_at`, `source`
   (`new` or `taken_over`), and `linked_account_id` (nullable, always null in
   V1). It lives in the same SQLite file as the data, so the profile and the
   data are written in one transaction.
2. **The owner value does not change shape.** `owner_id` and every `user_id`
   column keep their names and hold the local profile `id`. No column is
   renamed, so V1-03 needs no rewrite of the data tables.
3. **New install:** the profile `id` is a new random UUID v4, created on
   first launch with no network, no SDK and no remote account.
4. **Install with existing data:** the profile `id` takes the value of the
   chosen owner (see below). This is the *adoption* model: the chosen rows
   are already owned by that value, so taking them over writes one row and
   moves no data. Seed IDs, FSRS state, history, study days, the grammar row
   ids, the `shared_import_bootstrap` ids and the starter flag key all stay
   valid as they are.
5. **Every consumer reads the profile.** Data providers, seeding, reminders and
   the streak read the local profile id, never `currentUserProvider`. No
   anonymous Supabase account and no remote session stand in for it (V1-04).

## Scope of data and resets

- **V1 data** is every row whose owner is the local profile id, plus the
  device-wide settings. Rows of any other owner are **dormant**: kept in the
  file, never read, shown, counted, synced or deleted by V1. V1-03 makes every
  V1 query pass the profile id (no "null means every owner" read on a V1
  path), and its tests put rows of a second owner in the database to prove it.
- **The streak** is computed from the local study days only. The part that only
  the server knew is not taken over: it cannot be fetched offline. For V1 this
  replaces the server chain of the
  [offline streak decision](../decisions/2026-12-04-offline-streak.md), which
  comes back with V2 accounts (decision 3 below). A taken-over user whose streak was only
  confirmed by the server can see it shrink once, at the first V1 launch (only
  Thomas's own installs can be in that case); after that it stays the same across relaunches (LIFE-05).
- **"Reset progress"** (test tools) keeps its current scope, confirmed by
  Thomas on 6 December: the word progress (`variant_progress`) of the local
  profile only. Lists, review history, study days, grammar progress and
  settings stay. In V1 it is local only (no server pass). Dormant rows are
  never touched. Deletions do not sync, so a later V2 pull would bring the
  server copy back: V2 handles that server copy when it links the profile. A wider reset would be a new product decision.
- V1 has no "delete account" and no sign-out. A full local wipe is the system
  "clear data" of the app; no V1 screen offers it.
- **Owner-keyed metadata** follows its owner like the data rows. Entries keyed
  by owner (starter aliases, wire-id mappings, `vocabulary-pull` restore
  checkpoints, `vocabulary-write-order` writer state, `pull_last_mutation`)
  belong to the owner in their key; shared-import snapshots belong to the
  owner of the list or content row whose id they carry. The adopted owner's
  entries stay in place and keep working, since the owner value does not
  change; other owners' entries are dormant like their rows. None is deleted,
  rewritten or treated as ownerless by the migration, so a rollback finds
  them unchanged, and V2 can use the wire-id mappings, checkpoints, writer
  state and pull state to link the adopted profile to its account.
- Pending sync flags (`is_synced = 0`) are kept as they are. V1 never pushes or
  pulls; V2 decides what to do with them.

## Existing data: inventory and choice

On first launch of a V1 build, when `local_profile` is empty, the migration:

1. **Counts, without showing content.** For each distinct owner value in the
   tables above: number of lists (by origin), words, progress rows, review
   events and the most recent activity date. No list names, words or e-mail
   addresses are read or logged. Owner ids appear only shortened (first 8
   characters) in logs and in the test-tools screen.
2. **Chooses one owner** with the rule decided below (decision 2).
3. **Writes the profile** with that owner as `id` and `source = taken_over`, in
   one transaction. With no owner at all, it creates a new profile instead.
4. **Never merges.** Rows of the other owners are not re-owned, copied or
   combined with the chosen set. A later merge needs a new explicit decision.

## Interruption, replay and rollback

- **Atomic:** inventory reads and the profile insert run in one SQLite
  transaction. An interruption before the commit leaves no profile; the next
  launch starts again from step 1.
- **Replayable:** once the profile exists, the migration does nothing. Two runs
  give the same result.
- **Rollback:** since no data row is changed, rolling back means deleting the
  `local_profile` row, on a build that knows the table. The schema change (a
  new table, schema 16 to 17) is additive, but `AppDatabase.migration` has no
  downgrade path today: V1-03 specifies and tests what an older build does
  with a version 17 file (for example an explicit downgrade step that keeps
  every row), before any real install migrates.
- **No loss:** no data row and no owner-keyed metadata entry of any owner is
  deleted or rewritten by the migration.

## Boundary with V2 accounts

- V1 never sets `linked_account_id` and shows no sync, account or "backed up"
  wording.
- V2 links a profile to an account explicitly. If the account id equals the
  profile id (an adopted install), the link keeps every row as is. Otherwise V2
  needs its own decision to re-own or merge; nothing is merged silently.
- Dormant owners stay available for V2 to offer, account by account.

## Scenarios (for the V1-03 tests on real SQLite)

| Scenario | Before | After first V1 launch |
| --- | --- | --- |
| New install | Empty database | New profile (random id, `source = new`); starter lists seeded offline. |
| One former account | Rows of one owner A | Profile `id = A`, `taken_over`; every list, FSRS state, history and study day of A visible; no row changed. |
| Several owners | Rows of A and B | Profile adopts the owner chosen by the rule; the other stays dormant, untouched and unseen. |
| Interrupted first launch | Process killed before commit | No profile; the next launch redoes the inventory and gets the same result. |
| Second launch | Profile exists | Nothing migrated again; the same data is shown. |
| Signed out before V1 | Rows remain from the last account | Same as "one former account" or "several owners". |

## Decisions of Thomas

The page proposed the technical model; the user data choice belongs to Thomas
(offline V1 plan, "Decisions to obtain"). On 18 December 2026 Thomas chose
the recommended option of each question: adoption; the last signed-in
session when its owner owns rows, otherwise the most recent activity; and a V1 streak from the local
study days only.

1. **Identity model.** Chosen: *adoption* (the profile takes the chosen
   owner id; no data rewrite). Alternative: a new UUID for everyone and a
   transactional rewrite of every owner column and grammar row id. The rewrite
   touches every table (and the owner part of the `shared_import_bootstrap`
   ids), is longer to recover after a failure, and makes the V2
   link always need a re-own step.
2. **Which existing set is taken over.** Chosen: the owner of the last
   signed-in session if its id is still stored on the device and that owner
   owns rows in the database; otherwise the owner with the most recent
   activity (ties: the smaller id; an empty owner value never) (the case after a sign-out, which
   removes the stored session). The others stay dormant and can be
   offered in V2. Alternative: ask the user on first launch when several owners
   exist, which adds a V1 screen about accounts that V1 does not have.

3. **The V1 streak.** Chosen: the streak counts only the study days recorded
   on the device, which replaces in V1 the server chain of the
   [offline streak decision](../decisions/2026-12-04-offline-streak.md); a
   streak known only by the server can shrink once at the first V1 launch.
   Alternative: a step before V1 stores the server chain on the device so
   that V1 extends it, at the cost of more code and one more ticket.

Every install that receives V1, Thomas's device included, is taken over by
the fixed rule of decision 2, with no confirmation step (Thomas, 18
December: the fixed rule is enough, nobody has used the app yet). The
counts of step 1 are still written to the log, without content.

## Implementation (V1-03 and V1-04)

- **Table and migration.** `local_profile` (`lib/data/datasources/local/tables/local_profile_table.dart`)
  arrives with schema 17, created with `CREATE TABLE IF NOT EXISTS`. An older
  build that opens a version 17 file runs no step, sets the version back to 16
  and keeps every row and the profile; the next V1 launch upgrades again and
  finds the same profile (`test/integration/database_upgrade_test.dart`).
- **Takeover.** `LocalProfileDao.ensureProfile` runs the inventory, the
  choice and the insert in one transaction. The last signed-in session is read
  from what supabase_flutter left in SharedPreferences
  (`sb-<project>-auth-token`), without initialising Supabase. Since V1-19
  (23 December) the V1 build has no Supabase address, so the session of any
  project counts; sessions of several projects count as none. Precision on
  decision 2: that session's owner is taken over only if it owns rows in the
  database (any row of the inventoried tables, soft-deleted ones included:
  they stay with their owner either way); otherwise the most recent activity
  decides (ties: the smaller id). The activity is the latest date among the
  owner's lists, words and their variants (a word edit touches only those),
  progress, reviews, sessions, grammar rows and study days.
  An empty owner value is never taken over. The counts and the shortened
  owner ids are written to the log at the first launch; the test-tools screen
  shows the profile's shortened id and its source.
- **Consumers.** `localOwnerIdProvider` gives the owner to the lists, words,
  progress, sessions, grammar, statistics, seeding, streak, reminders and test
  tools. The account (`currentUserProvider`) is always null in V1
  (`AppConfig.accountsEnabled` off): sync, profile requests,
  `record_study_day`, RevenueCat and server audio never start.
- **Tests.** The six scenarios above are in
  `test/integration/local_profile_test.dart` (new install, one owner, several
  owners, interrupted first launch, second launch; "signed out before V1" is
  the several-owners case without a stored session). The flows run with no
  account (`test/helpers/flow_app.dart`).

- **Left for V1-05 and V1-06.** Screens that still read the account show it
  empty: the home avatar and the profile header show "?" (and "@" for the
  user name), the settings' account card has no name (golden captures
  `21-home-in-english`, `20-profile` and `20-settings`), and the account,
  subscription, sign-out, AI and share-link entries are still offered.
