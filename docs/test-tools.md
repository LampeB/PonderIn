# Test tools (hidden admin screen)

A screen reserved for test builds, to prepare an account by hand during
acceptance testing or debugging. Delivered in batches, one PR at a time,
following the [decision of 5 December](decisions/2026-12-05-test-tools-screen.md).

## Where it exists

| Build | Screen |
| --- | --- |
| Debug (`flutter run`) | present |
| Acceptance testing: release built with `.env.recette.json` ([runbook](runbooks/recette-staging.md)) | present, only if `SUPABASE_URL` is the staging relay |
| Production (release without `TEST_TOOLS`) | absent: the code is removed at compile time |

- `tool/recette_env.py` writes `TEST_TOOLS=true` and `GIT_SHA` (short commit,
  with a `-dirty` suffix if the working tree is modified) into
  `.env.recette.json`. The base `.env.json` (the dev project today, production
  later) does not contain them.
- The gate is `lib/core/config/test_tools.dart`: `testToolsCompiled` is a
  constant (debug or `TEST_TOOLS`), so a production build contains neither the
  route nor the gesture. In release, `testToolsEnabled` adds the same address
  rule as `recette_env.py` (https, first segment `staging`, `test` or
  `recette`, alone or as a suffix).
- Proof: CI compiles `test/helpers/check_release_test_tools.dart` in product
  mode three times (no flag, flag + another server, flag + relay) and checks
  that the gate is open only in the last case. Removing the code itself relies
  on tree-shaking of constant guards: every guard keeps the form
  `testToolsCompiled && testToolsEnabled`.

## Opening the screen

A two-finger long press on the Settings page (Profile, then Settings), and only
there (Thomas's choice of 9 December: that way no quiz or lesson is open under
the screen): two fingers down for 1.5 s without moving more than 20 px
(`TwoFingerLongPress`, placed at the root by `MaterialApp.router.builder`). It
listens to raw events without entering the gesture arena: buttons, scrolling
and swiping do not change. When it fires, it cancels its two pointers, so the
tap started under the fingers does not arrive. A long press under the fingers
(about 0.5 s) still fires first: the test screen then opens on top. A pinch, a
two-finger scroll, a third finger or a lifted finger cancel it. Anywhere other
than Settings, or while the local profile is not ready yet, the gesture
does nothing. While
"Marquer connue" (mark as known) or "Remettre à zéro" (reset) runs, the screen
does not close. The route is `/test-tools`, outside the shell. Since V1-04 the app
has no account: the screen works on the local profile.

## Contents

Texts deliberately not localised (test tool). The French labels quoted below
are the ones the screen shows today, with an English gloss.

| Batch | Contents | Status |
| --- | --- | --- |
| 1 | Environment: server, commit, build type, local profile (its id shortened to 8 characters and its source, `new` or `taken_over`; since V1-04 there is no account). The "Grammaire : tout débloquer" (grammar: unlock everything) switch, moved from Settings and also active in acceptance-testing builds. It unlocks the lesson, but its exercises draw known words: on a new profile, use batch 2 first. | delivered |
| 2 | The local profile's lists, each with "Marquer connue" (mark as known): every card the list's quiz serves (the list's direction, the quiz selection, multiple variants included) moves to review, 21 days, 3 repetitions (`MarkListKnown`, `lib/services/test_tools/`). The Patrol step `theStarterListIsKnown` calls the same service. The writes go through the progress repository like an answer: in V1 they stay on the device (no account); with accounts (V2) they sync like an answer. A failure is shown without closing the screen, with the number of cards already marked; running the action again rewrites the same values. | delivered |
| 3 | "Remettre à zéro" (reset, in the "Progression des mots" (word progress) section), after a confirmation: deletes all the word progress of the local profile on the device (`ResetProgress`, `lib/services/test_tools/`). **Since V1-04 (no account), the reset is local only**: no server deletion and no pull, as the [local identity](plans/2026-12-18-local-identity.md#scope-of-data-and-resets) asks; what follows about the server describes the two passes the code still runs when accounts are on (V2). With accounts, it deletes on the server then on the device, in two passes. Sync does not propagate deletions: without the server deletion, the next pull would bring everything back. During the whole reset, pushing is paused (`PushSync.whilePaused`): a push in progress finishes first, none starts during it. No quiz or lesson runs during that time: the screen only opens from Settings, and it cannot be left while the operation runs (back is blocked). As a safety net, the repository's local progress writes are closed (`ProgressWriteGate`): a write still in progress finishes first, a new one is refused. Between the two passes, it waits for the pull in progress (or starts one): a row it had already read on the server arrives on the device, then the second pass deletes it. A row the device already had is ignored by that pull anyway, because the local deletion advances the local modification clock. All words become new again and grammar lessons not yet passed lock again (unless "Grammaire : tout débloquer" is on). Lessons already passed stay passed and open, because their grammar progress is not deleted. Also left intact: the lists, the review history, the day streak and the progress of another account on the same device. Another device of the same account keeps its local copy (signing out does not delete it): run the reset there too, or reinstall the app. The number shown counts the cards deleted on this phone. "Marquer connue" and "Remettre à zéro" never run at the same time: during one, the buttons of the other are greyed out (the lock is kept outside the screen, `testToolsBusyProvider`). "Mastered" (`stats.chip_mastered`, Statistics) shows the new number the next time Statistics opens (STAT-03, [behaviours](tests/behaviours.md)); the chart keeps the counts recorded at each session. If the server refuses or does not answer within 15 s, the failure is shown; on the first deletion, nothing is deleted on the device yet. After a timeout, the server may have deleted anyway: running the action again brings both back in line. | delivered; in V1, confirmed by Thomas on 6 December ([decision follow-up](decisions/2026-12-05-test-tools-screen.md#follow-up)) |

## Rules

- In V1 (no account), every action applies to the local profile on this
  device only, with no server call. With accounts (V2), everything goes
  through the signed-in account's session and RLS. The app contains no admin
  key or `service_role`.
- No action touches any owner other than the local profile (V1) or the
  signed-in account (V2).
