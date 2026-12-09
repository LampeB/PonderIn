---
status: accepted
date: 2026-12-05
owners: [Thomas]
supersedes: []
---

# Decision: a hidden admin screen in test builds

## Context

To test the grammar exercises by hand, an account must first know the starter
lists. Today, only the Patrol tests can prepare that
(`theStarterListIsKnown`). The "Grammaire : tout débloquer" (Grammar: unlock
everything) switch only works in debug (`kDebugMode`). Yet acceptance testing
runs in release on the staging relay
([runbook](../runbooks/recette-staging.md)).

## Decision

Plan presented then validated by Thomas on 5 December 2026, in the project
thread that prepares this screen:

- A hidden admin screen exists in debug builds, and in the acceptance build
  when two conditions are met: the `TEST_TOOLS=true` compile flag, written by
  `tool/recette_env.py`, and `SUPABASE_URL` equal to the staging relay. It is
  absent from production builds, which CI checks.
- The gesture that opens it is a two-finger long press anywhere in the app
  (restricted to Settings on 9 December, see Follow-up). Thomas chose this
  gesture rather than taps on a title or a press on the avatar.
- The "Grammaire : tout débloquer" switch moves from Settings to this screen.
  It therefore also works in the acceptance build, never in production.
- Everything goes through the session of the signed-in account and RLS, with
  no admin key in the app.
- Delivery in three batches, one PR at a time: 1) the base (gesture,
  environment, grammar switch); 2) marking a list as known, with the logic
  shared with Patrol; 3) resetting the progress of the signed-in account, with
  a confirmation. Whether batch 3 is in V1 remains to be confirmed by Thomas.

## Consequences

- In acceptance testing, a lesson unlocked by the switch no longer reflects
  the real locking. This is intended: the tester turns it on themselves.
- Any new guard of the test tools keeps the shape
  `testToolsCompiled && testToolsEnabled`. The constant prefix gets the code
  removed from production builds.
- Two-finger gestures stay free in the production app.

<a id="suivi"></a>

## Follow-up

- 6 December 2026: Thomas confirms batch 3 (progress reset) in V1, in the
  project thread that prepares this screen.
- Batch 2: the gesture does nothing while nobody is signed in, and "Marquer
  connue" (Mark as known) goes through the `MarkListKnown` service, shared
  with Patrol.
- Batch 3: the reset erases the progress of the words on the server (account
  session, RLS `progress_own`) and on the device, in two passes separated by
  waiting for the pull in progress, because sync does not propagate
  deletions, with sync uploads paused during the erase. It keeps the history,
  the streak and the passed grammar lessons (scope chosen by Thomas on
  9 December).
- 9 December 2026: Thomas restricts the gesture to the Settings page, so that
  no quiz and no lesson is open under the screen during a reset. The screen
  does not close while an action that writes progress is running.

## References

- Specification: [test tools](../test-tools.md)
- Code: `lib/core/config/test_tools.dart`,
  `lib/presentation/widgets/two_finger_long_press.dart`,
  `lib/presentation/screens/test_tools/test_tools_screen.dart`,
  `lib/services/test_tools/mark_list_known.dart` (shared with the Patrol step
  `theStarterListIsKnown`), `lib/services/test_tools/reset_progress.dart`,
  `lib/data/datasources/remote/test_tools_remote.dart`,
  `lib/presentation/providers/test_tools/test_tools_providers.dart`
- CI probe: `test/helpers/check_release_test_tools.dart`
