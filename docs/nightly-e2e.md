# E2E suites of V1 on the emulator

V1 has no account, so its E2E suites need no account, no secret and no server
(V1-18, 24 December 2026). They run on an Android 14 emulator, in two workflows:

| Workflow | What it runs | When |
|---|---|---|
| [`e2e.yml`](../.github/workflows/e2e.yml) | the 8 suites at the root of `patrol_test/`, one job each | every night, by hand on any branch, and on the PRs that touch these suites or what runs them |
| [`e2e-offline.yml`](../.github/workflows/e2e-offline.yml) | `patrol_test/offline/`: no network, app reopened, reminders, calls ([writing guide §2.10](tests/writing-tests.md#210-offline-suite-patrol_testoffline)) | every night, by hand, and on the PRs that touch the app or its assets |

[`e2e-nightly.yml`](../.github/workflows/e2e-nightly.yml) starts `e2e.yml` on
`main` at 22:17 Asia/Seoul (13:17 UTC), with no variable to set. Its success only
says that the run started: read the **E2E (emulator)** run for the results. To
pause these nights, disable that workflow in the Actions tab; `e2e-offline.yml`
has its own schedule.

## What proves each V1 flow

| Flow | On the emulator | Setup |
|---|---|---|
| Create a list; add, edit and delete words | `user_flows_test.dart` | by touch |
| Import a file | `offline/no_network_test.dart` | Android's file app |
| Flashcards, typed input, voice, hands-free | `quiz_test.dart`, `quiz_ecrire_test.dart` | simulated answers |
| Language pairs | `language_pairs_test.dart` | list created by code |
| Review dates (FSRS) and statistics | `offline/no_network_test.dart` | the app without `TEST_MODE` |
| Resume after closing | `offline/no_network_test.dart` | a new process of the app |
| Lessons, their prerequisites and the hangul course | `lesson_prerequisites_test.dart`, `script_course_test.dart` | progress written by code |
| Navigation and daily path | `navigation_test.dart`, `daily_path_test.dart` | by touch, except the session setup, opened by its route |

The error messages (refused import, storage full, wrong file) are proved on the
host, not on the emulator: see IO-08 to IO-10, IO-12 and LIFE-16 in the
[catalogue](tests/behaviours.md).

## Run a suite

On a started emulator, or a phone **whose debug app holds nothing to keep**:
each scenario first erases the data of `com.lampeb.ponderin.debug`.

```bash
patrol test --target patrol_test/quiz_test.dart \
  --dart-define-from-file=patrol_test/e2e.env.json -d <device-id>
```

On GitHub: Actions, "E2E (emulator)", *Run workflow*; the target `all` runs the
8 suites, a file name runs one.

[`patrol_test/e2e.env.json`](../patrol_test/e2e.env.json) holds the settings of
the build and no secret: `TEST_MODE` (no animation, no starter list), French,
3 cards per session, simulated voice answers.

## Jobs, retry and artefacts

- One job per suite, four at once, 60 minutes each. A Patrol attempt has
  22 minutes, build included, and a scenario 3 minutes.
- A suite whose first attempt fails **with no failed scenario** (Gradle build,
  crash of the test process, hang) is retried once
  ([`run.sh`](../tool/e2e/run.sh), [`retry.py`](../tool/e2e/retry.py)). Green
  on that attempt, it is marked flaky. A scenario that fails on a check is never
  retried.
- Kept 7 days: `test-report-e2e-android-<job>` (the results, read by the
  [test page](tests/README.md#nightly-publication)) and `e2e-reports-<job>`
  (Android's text reports, and the device log of a failed attempt). The APK is
  not kept.
- A new suite at the root of `patrol_test/` must be added to
  [`matrix.py`](../tool/e2e/matrix.py): `test_matrix.py` fails otherwise. It
  also fails if a V1 suite uses an account or a V1 workflow reads a secret.

## Limits

- A debug build with `TEST_MODE`, on one emulator (Pixel 6, Android 14, x86_64).
  The app as learners have it, without `TEST_MODE`, is run by the offline suite.
- No real microphone, voice, phone maker or Korean keyboard: that is the
  [acceptance test on a phone](tests/v1-acceptance.md) (V1-20).
- No iOS run in CI.
- GitHub can disable the schedules of a public repository after 60 days without
  activity ([source](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#schedule)).

## Outside V1: the suites with an account

`patrol_test/accounts/` (sign-in, sign-out, sign-up, password reset) is kept for
V2. These suites prove nothing about V1 and **fail while
`AppConfig.accountsEnabled` is `false`**. Only
[`e2e-accounts.yml`](../.github/workflows/e2e-accounts.yml) runs them, by hand,
on `main`, with the accounts of the [account runbook](runbooks/e2e-account.md).
