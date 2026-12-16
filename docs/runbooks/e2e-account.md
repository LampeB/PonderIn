# Permanent E2E accounts per scenario

Decision of 1 October 2026: **each scenario has its own account**, reused and
put back into a known state before every run. The catalogue
[scenarios.json](../../tool/e2e/scenarios.json) contains 40 stable IDs,
including the old tests. No personal account may be registered.

## Supabase activation

1. Reactivate the project if needed. Apply the missing migrations in the
   order of [the PostgreSQL CI](../../.github/workflows/pr-validation.yml),
   up to [029](../../supabase/migrations/029_review_event_readiness.sql).
   Patrol requires the guards of [013](../../supabase/migrations/013_e2e_isolation.sql),
   the persistent deletions of [014](../../supabase/migrations/014_vocabulary_tombstones.sql),
   the owner-qualified IDs of [015](../../supabase/migrations/015_vocabulary_owner_namespace.sql),
   the write check of [016](../../supabase/migrations/016_vocabulary_write_order.sql),
   the inventory and catch-up of [017](../../supabase/migrations/017_vocabulary_pull_catchup.sql),
   the progress and tombstone protections of [018](../../supabase/migrations/018_vocabulary_progress_boundaries.sql),
   the challenge references checked by [019](../../supabase/migrations/019_challenge_list_boundaries.sql),
   the convergence after physical purge of [020](../../supabase/migrations/020_vocabulary_physical_purges.sql),
   the friendship consent of [021](../../supabase/migrations/021_friendship_consent.sql),
   the study days of [022](../../supabase/migrations/022_study_days.sql)
   and the catalogue identity of tombstones of 023. Migration 024 extends the
   visibility of a list to its concepts and variants for confirmed friends.
   [025](../../supabase/migrations/025_patrol_upgrade_readiness.sql) repairs
   the old 012/015 paths and requires `study-catalog-v2`. Migration 026
   adds the reservation of catalogue clips and does not change this preflight.
   Migration 027 ties seed reads to an upload proof and reinstalls the SELECT
   guards. It establishes `study-catalog-v3`, with an exact check of the
   commands, roles and read predicates, on top of the write protections and
   the private bucket established in 025.
   Migration 028 restores the real consent of `lists_friends` and then
   requires `study-catalog-v4`: the seven permissive read policies on content
   are checked exactly, with no extra permissive one, and the required
   triggers keep their full scope with no inhibiting WHEN.
   Migration 029 restores the owner boundary of `review_events` and
   establishes **`study-catalog-v5`**. It requires RLS on, the expected
   effective client rights and the exact permissive policy, with no role that
   bypasses that RLS.
   The current version of
   [007](../../supabase/migrations/007_audio_storage.sql) closes client reads
   of `vocab-audio` until the final rules of
   [012](../../supabase/migrations/012_security_boundaries.sql).
   If the project applied an old version of 007 and is still waiting for
   012, replay the current version of 007 before the other steps. If the
   current version of 012 is already applied, move on to the missing
   migrations.

   If 008, 009 and 012 to 029 are still to apply and migrations 000,
   004 to 007, 010, 011 and `add_subscription_type.sql` are already present,
   the generator
   `python3 tool/e2e/build_activation.py > /tmp/activate-vocab-e2e.sql` groups
   008, 009 and 012 to 029 in one transaction. If an old version of 015
   to 021 is already present, first close the reset RPC to client roles
   with `REVOKE EXECUTE ON FUNCTION public.reset_e2e_account(text) FROM PUBLIC, anon, authenticated;`.
   Apply the missing migrations. Migration 020 updates an old 017 without
   replaying the applied migrations. Migration 025 establishes the v2 write
   check; 027 completes Storage in v3, 028 establishes v4, then 029 v5,
   before any activation. If 023 is already installed, apply only the missing
   migrations 024 to 029, without replaying the earlier migrations.

   Migrations must be applied with LF line endings. The readiness checks
   compare the text of multi-line rules word for word: a script pasted with
   CRLF (Windows copy) applies without an error but leaves
   `e2e_patrol_contract()` at NULL. `.gitattributes` forces LF for `.sql`
   files and the generator always writes LF. Seen on 5 December 2026 on the
   test project, fixed by recreating the functions without `\r`.

   First hosted run (5 December 2026): every suite failed before its first
   screen, because the GET call to `e2e_patrol_contract` without `params`
   raises an ArgumentError in postgrest before any request. The helper now
   passes an empty map.

   The checked historical 012/015 paths are those of `90a8298`. An earlier
   version of 012 without the restrictive SELECT policies is still refused
   from 013 on: diagnose that schema before going further, without bypassing
   the preflight. The v5 contract checks the active Storage protections, the
   scope of commands and roles, their predicates, RLS and the private bucket,
   then the namespace guards of 015 and write order of 016, with all the later
   checks.
2. Before publishing the CI secret, create the GitHub Actions environment
   `patrol-e2e`. In *Deployment branches and tags*, select the explicitly
   allowed branches and tags and add only the `main` branch.
   From the root of the repository, with `.env.json` configured for this
   project:

   ```bash
   python3 tool/e2e/provision.py --publish-github
   ```

   Type the Supabase `service_role` key or secret key into the terminal's
   hidden prompt. Do not paste it into a chat. It stays in memory and is sent
   neither to GitHub nor to the APK. Provisioning requires the HTTPS origin of
   the Supabase project and stops on any redirect. The GitHub option needs
   `gh auth login` and writes the accounts secret into the `patrol-e2e`
   environment.
3. Back up `.e2e/accounts.json` **privately**. This file, ignored by Git,
   keeps the passwords and UUIDs; `test.accounts.env.json` is generated for
   Patrol. The files are written with 0600 permissions on POSIX and an ACL
   limited to the current user on Windows.
4. Once the migrations are applied, check the Patrol schema of the project
   that matches the CI secrets with the read-only check.

   ```bash
   python3 tool/e2e/check_activation.py --config .env.json
   ```

   When the check passes, set the GitHub repository variable
   `PATROL_E2E_ACTIVATION` to `study-catalog-v5` to allow manual and
   scheduled CI. A missing or different value keeps CI off. Remove the
   variable to suspend the runs. Then start a suite and check its real
   result.

   Every night on `main`, if the variable does not have that value, the
   *Nightly E2E dispatch* workflow fails with a message that says why the
   suites did not run, and GitHub sends its failure notification. For a
   deliberate pause, set the variable to `paused`: the workflow stays green
   and only notes the pause.

The tool creates the accounts through the admin API, with a confirmed email and
admin metadata identifying the scenario. It registers them through an RPC
reserved for the server role. A rerun resumes an interrupted creation without
changing the passwords or recreating the identities. An existing remote account
without a local backup, or an inconsistent identity, causes a stop, with no
adoption and no deletion. The `.e2e/project.json` file ties the data to the
project. The generated addresses can be read in the private file; nothing to
invent or type by hand for each test.

The old shared account stays unassigned and can no longer call the reset.
No existing account is deleted by this migration.

## Isolation and initial state

Every `isolatedPatrolTest` receives an explicit `scenarioId`. The
`TEST_ACCOUNTS_JSON` configuration maps each ID to a UUID, email, password and
username. UUIDs and emails must be distinct; no shared fallback entry.
Before `app.main()`, the helper:

1. checks the hosted Patrol schema read-only, selects the scenario's account,
   signs in and checks the UUID and email;
2. calls `reset_e2e_account(p_scenario_id)` and checks the identity, scenario,
   username and the `empty-free-v1` baseline;
3. empties the SQLite tables in a transaction, then the local preferences;
4. empties the app's own folders (documents except the database, support,
   cache, app-specific external folder) and cancels the scheduled
   notifications;
5. starts the app, then the `given.*` steps build the preconditions.

The server checks the account/scenario mapping under a lock. The
`e2e_private.accounts` list has RLS on with no client policy and its rights
removed. The function without an argument is private; the client cannot target
another UUID. An error cancels the reset and fails only the scenario concerned.
The other suites go on even after a failure. Android processes are renewed by
Test Orchestrator, without `clearPackageData`: the system wipe of the app data
between scenarios could get the next process killed ("Destroy timeout of
remove-task", nights of 14 to 16 December 2026), so the helper resets that
data itself (steps 3 and 4). A new kind of local storage must be added to that
reset and its tests. App startup uses the usual
Supabase initialisation and each scenario signs in with its dedicated account.
The Patrol helper refuses the `TEST_SESSION` define.
Migration 012 extends the transaction lock to the relation and content tables
before the precheck: a cross-account write arriving during the reset waits for
it to end instead of being deleted after a check that already passed.
Migration 013 refuses at write time cross-account friendships, requests,
challenges and progress involving an account assigned to a scenario. It also
checks the owner of the challenge's list or of the variant studied.
An E2E account's progress on its own lists is still allowed.
The CI preflight, the Patrol helper and the reset all require
`study-catalog-v5` from `e2e_patrol_contract()`. That answer confirms the
prerequisites of 012, the isolation triggers of 013, the deletion guards of
014, the owner-qualified keys of 015, the write check of 016, the inventory and
catch-up triggers of 017, the protections of 018 and 019, the handling of
purges in 020 and the social and history rights of 021, the study day RPC of
022 and the catalogue tombstones of 023, with the repair and effective guards
of 025, then the Storage reads and provenance of 027, the effective consent of
the content policies in 028 and the effective isolation of the history in 029.
The preflight and the helper refuse v1 to v4 answers: the old checks could
accept a policy name or a text fragment kept in a weakened predicate.
Validation clients call the reset only after the v5 preflight.
After 029, the reset checks this contract on every call. Historical approvals
are not a green light for current clients. Install 027 before the fixed
publisher, then 028 before the new audio provisioning Edge function, 029 before
the v5 preflight, and check the preflight read-only before turning on the jobs.
The generated activation protects the same transaction window; on its own, it
activates no hosted project.

The reset deletes the account's lists, concepts, variants, progress, Supabase
subscriptions, notifications and ranking. It recreates its free profile with
the registered username. The optional server histories are deleted too.
Friendships, requests, challenges and progress of other accounts on its lists
make the reset **refuse**: do not create fixtures shared between scenarios.
Future social tests will need a dedicated, documented strategy.

The Auth identity is kept. The reset does not delete Storage objects or the
state of external services. RevenueCat is turned off in test mode and STT is
simulated. Any new synced table must be added to the reset and its tests. In
`TEST_MODE`, creating lists does not trigger automatic seeding either: the
fixtures alone are responsible for the lists present.
Teardown stays best-effort; it never replaces the setup.

## Finding the accounts on another machine

The addresses and passwords of the E2E accounts are **never** in the
repository. They exist in only two places: the private `.e2e/accounts.json`
file on the machine that ran `provision.py`, and the GitHub secret
`E2E_ACCOUNTS_JSON` of the `patrol-e2e` environment, which cannot be read back.

- Back up `.e2e/accounts.json` and `.e2e/project.json` in a password manager
  right after provisioning, and note the original machine here.
- On a new machine: copy these two files into `.e2e/` at the root of the
  clone, then rerun `python3 tool/e2e/provision.py` (without
  `--publish-github`). The rerun picks up the existing accounts without
  changing their passwords and regenerates `test.accounts.env.json`.
- Without the backup, `provision.py` stops on purpose (remote accounts without
  a local copy). Then run
  `python3 tool/e2e/provision.py --recover --publish-github`: only the accounts
  the tool created for this scenario (metadata `e2e_managed_by` and
  `e2e_scenario_id`) get a new password, written to `.e2e/accounts.json` before
  the remote call. The CI secret is republished with the new passwords;
  without `--publish-github`, CI keeps the old ones and fails at sign-in. No
  account is deleted or recreated. Back up the new file right away.

For manual acceptance testing on a phone, take an account whose Patrol scenario
is not running at the same time: the next run of that scenario resets the
account and deletes what the testing created there. Sign-in is done by hand in
the app; an agent session does not type a password towards the hosted
Supabase.

## Adding or running a scenario

Add a stable ID in the test and in the catalogue, then rerun the provisioning
script. Renaming a description changes neither the ID nor the account.

```bash
patrol test --target patrol_test/quiz_test.dart \
  --dart-define-from-file=test.accounts.env.json -d <device-id>
```

CI creates **ten independent jobs**, one per suite, with **at most three jobs
at once** (`max-parallel: 3`, `fail-fast: false`). GitHub starts a waiting suite
as soon as a slot frees up. Each job has its own emulator.
A suite whose first attempt fails **without any failed Dart scenario** is
retried **once** in the same job (`tool/e2e/run.sh`, decided by
`tool/e2e/retry.py`): Gradle build failed (Maven Central answers 429),
instrumentation process crashed when a scenario starts ("Test instrumentation
process crashed": Patrol counts one test fewer and prints `Failed: 0`), or a
hang until the timeout. A scenario that fails on an assertion is never retried,
even when the attempt then hangs: Patrol's `❌` line of that scenario is enough.
Any other failure without a failed scenario (a Dart compile error, for
example) is retried too: it costs one attempt and hides nothing. A suite green
on its second attempt is marked flaky (`retried` in its report, "flaky
suite(s)" banner on the dashboard, a meaning distinct from the flips of the
flaky list); the first attempt's reports stay in
`e2e-reports/build/e2e-first-attempt/`, and after each failed attempt the
device logcat and the test orchestrator files go to
`e2e-reports/build/e2e-device/`. The Gradle cache (`setup-java`,
`cache: gradle`) keeps the ten suites from downloading every dependency again;
it is saved by the first job of a cold run that succeeds, so the first suites of a run
after a change of the Gradle files can still meet a 429, which the retry
covers. The timeout is **3 minutes per scenario**, **22 minutes per Patrol
attempt** (build included, forced stop after a 30-second grace period) and
**60 minutes per job** (setup, emulator and second attempt included).
Choosing a file by hand creates only one E2E job. The catalogue of the ten CI
suites is in `tool/e2e/matrix.py`; add any new suite to that list.
The lock stays at the level of the whole workflow, to stop two runs from using
the same scenario's account at once.

CI pins `patrol_cli` to **4.4.0**, compatible with `patrol` **4.6.1**.
Use the same version locally: `dart pub global activate patrol_cli 4.4.0`.
An update of the Patrol package must reassess this compatibility.

Only jobs from `main` use the `patrol-e2e` GitHub environment.
`E2E_ACCOUNTS_JSON` belongs to that environment. `SUPABASE_URL` and
`SUPABASE_ANON_KEY` stay repository secrets for the Android CI. On
27 November, the historical secret was moved under sealed encryption to that
environment's key, then its repository copy was removed after the write was
checked. The credentials were not displayed. Reading the secret from the
integrated runner is still to be confirmed after merge and migrations.
The old `TEST_EMAIL` and `TEST_PASSWORD` secrets are no longer required.
[GitHub Actions environments](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments).

The first job checks the contract on the targeted project before selecting the
suites. Each suite's precheck then validates the full catalogue without
changing the accounts. For each job, the build file contains only the accounts
of the targeted Patrol file. The manual target `quiz_all_test.dart` receives
the scenarios of its imported suites. Only the running scenario resets its
account.

After activation, the dispatcher targets `main` every night at 22:17
Asia/Seoul (13:17 UTC). The `supabase-e2e-account` lock serialises the runs; do
not run the same scenario locally during CI. A successful dispatcher does not
prove that the "E2E (emulator)" run succeeded.
Traffic does not contractually guarantee that Supabase will not pause.

## Checks

- `python3 -m unittest discover -s tool/e2e -p 'test_*.py'` checks the
  catalogue, uniqueness, resuming provisioning without rotating identities and
  the refusal when the hosted check is missing or negative.
- `flutter test test/unit/e2e_scenario_accounts_test.dart test/integration/e2e_reset_test.dart`:
  selection, no shared account, local reset and rollback.
- On a **throwaway** database, apply the bootstrap and the migrations in the
  order of [the PostgreSQL CI](../../.github/workflows/pr-validation.yml).
  The tests of [reset](../../supabase/tests/reset_e2e_account.sql),
  [account binding](../../supabase/tests/e2e_scenario_accounts.sql) and
  [write isolation](../../supabase/tests/e2e_isolation.sql) check the
  permissions, the rollback, the refusals and that other accounts are kept.
- CI calls the reset with an account registered after 009 and at each step
  from 012 to 022, checks the refusal and checks that its data is intact.
  After 023 it checks the [challenge references](../../supabase/tests/challenge_list_boundaries.sql),
  the [progress references](../../supabase/tests/vocabulary_progress_boundaries.sql),
  the [friendship consent](../../supabase/tests/friendship_consent.sql)
  and the [recording of study days](../../supabase/tests/study_days.sql).
  The [concurrency test](../../supabase/tests/study_day_concurrency.sh)
  checks that two days received out of order are serialised on the profile.
  A second database tests the upgrade from the historical 017.
- Hosted database activated on 5 December 2026; first real Patrol run green
  on `main` (run 47540331468, after rerunning two infrastructure jobs).
- `supabase/tests/reset_concurrency.sh`, on a throwaway PostgreSQL whose name
  ends in `_test`, checks with two connections that a concurrent friendship
  request waits for the reset lock and is then refused by the E2E isolation.

## Local voice diagnostics

The routes, links and recorders of the STT labs require a debug build run with
`--dart-define=STT_DIAGNOSTICS=true`. This option turns on the WAV files, the
corpus transcriptions and the raw log in that build.
The debug corpus receiver requires the `DUMP` system permission held by
`adb shell`, refuses ordinary apps, and limits its 30-second mono 16 kHz PCM16
WAV files to the build's external `files/corpus/` folder.
The Android rules of the debug build exclude from system backups and
device-to-device transfers the internal corpus `app_flutter/stt_corpus`, the
external log `files/stt_logs` and the external replay corpus `files/corpus`.
Manual extraction stays available through `adb pull` for the external files
and through `adb exec-out run-as` for the internal corpus of the debug build.
[Android backup and transfer rules](https://developer.android.com/identity/data/autobackup).

```bash
pkg=com.lampeb.ponderin.debug
mkdir -p tool/stt_corpus
extract_dir=$(mktemp -d tool/stt_corpus/extraction.XXXXXX)
adb pull "/sdcard/Android/data/$pkg/files/stt_logs" "$extract_dir/"
adb exec-out run-as "$pkg" tar -cf - app_flutter/stt_corpus > "$extract_dir/stt_corpus.tar"
```

The jobs keep the Android HTML/XML/text reports for 7 days, even on failure.
Configured credentials and JWTs are masked before upload; APKs and
configuration files are not included.
