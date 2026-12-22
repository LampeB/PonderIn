---
status: accepted
date: 2026-12-04
owners: [Thomas]
supersedes: []
---

# Decision — the streak is computed on the device, then synchronised

## Context

The displayed streak of study days (home, profile, statistics) came only from
the server profile, updated by the `record_study_day` RPC. The app already
recorded every study day in its local database, offline too
(`quiz_study_days`), and replayed them to the server when the network came
back (`StudyDaySync`), but did not take them into account for the displayed
number. Offline, the streak therefore did not move before reconnecting,
whereas V1 must work without network. The `computeStreak` computation
existed, tested, but was called nowhere.

Alternative ruled out: leave the server as the only judge and accept a frozen
streak offline.

## Decision

The app computes the displayed streak on the device: the profile's chain as
the server last confirmed it, extended by the study days recorded locally,
sent or not. A chain stays displayed as long as the last study day is today or
yesterday; after a missed day, it shows 0, then 1 at the next session. The
server stays the shared record: the local days are replayed to it afterwards,
and its function does not change.

General principle given by Thomas: compute locally, then synchronise with the
server.

## Consequences

- `displayedStreakProvider` (`lib/presentation/providers/quiz/streak_provider.dart`)
  gives the number on home, profile and statistics. The profile's best streak
  cannot be smaller than the current streak.
- The shared computation is `latestStudyChain` (`lib/core/utils/streak.dart`),
  also used by the streak reminder (`streakToProtect`).
- The current day is read again at midnight and when the app returns to the
  foreground: a screen left open moves to the new day. A profile dated after
  today (travel westwards, clock behind) keeps the confirmed length; local
  days count up to today, and a local day dated after today does not hide
  them.
- Known gap: the social screen shows friends' streaks as the server keeps
  them, without resetting them to 0 after a missed day; it is outside V1.
- Remaining limit: the server profile is not kept on the device. After a
  restart without network, only the local part of the chain counts, until the
  local identity (V1-03, V1-04).
- Update of 18 December (V1-03, V1-04): V1 has no account, so the streak comes
  from the local study days only, with no server chain (decision 3 of the
  [local identity](../plans/2026-12-18-local-identity.md)); V2 brings the
  server chain back.
- Update of 22 December: for the same reason, the profile's best streak
  (`bestStreakProvider`) is the longest run of local study days, no longer the
  account's `longest_streak`. V2 will have to bring the account's record back.

## References

- Tests: `test/flows/streak_flow_test.dart`, `test/unit/social/streak_test.dart`,
  `test/unit/providers/displayed_streak_provider_test.dart`.
- Specifications: [synchronisation](../synchronization.md),
  [V3 card trail](../design/v3-card-trail.md).
- Catalogue: STRK-01 to STRK-04, QUIZ-14, LIFE-05 in
  [`docs/tests/behaviours.md`](../tests/behaviours.md).
- Plan: step 13 of [`docs/plans/2026-12-02-tests-by-behaviour.md`](../plans/2026-12-02-tests-by-behaviour.md).
