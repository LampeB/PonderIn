# Audit of main — triage by V1/V2/V3 release

*Translated from French on 12 December 2026; the original is in the git
history of this file.*

Read-only audit of 28 November on
`fe881fcdbda62717d0fa2aedb344d86085b75166`, after the merge and the PonderIn
rename. Four independent agents returned 25 raw reports, grouped into
**22 findings: 17 Important and 5 Suggestions, no `Bloquant` (Blocking) finding**.

The double counting of mastery and its detailed reading share M14; the totals
limited to 100 sessions share M15. Each group keeps the highest severity. The
initial priority is the audit's, from before the new product decision. The
release assignment below is neither a fix nor a downgrade. The
[roadmap](../release-roadmap.md) is the reference.

## Local core to handle for V1

| ID | Type | Initial priority | Finding |
| --- | --- | --- | --- |
| M02 | Important | P1 | FSRS grade lost despite a successful check. |
| M03 | Important | P1 | Answers that change the meaning accepted as correct; typed input is still affected without STT. |
| M04 | Important | P1 | Malformed JSON tags accepted, then the list becomes unreadable. |
| M09 | Important | P1 | List detail not reachable with the keyboard. |
| M10 | Important | P1 | Back from Progress throws an exception from the root tab. |
| M14 | Important | P2 | Mastery doubled for both directions, and every progress record read to count. |
| M15 | Important | P2 | Totals limited to the last 100 sessions without saying so. |
| M16 | Important | P2 | New list (`lists.fab_new`) contrast at 2.97:1. |
| M17 | Important | P2 | File picker exception not caught. |
| M20 | Suggestion | P3 | Streak unit "j" (`stats.streak_value`) not localised. |
| M22 | Suggestion | P3 | Gradle distribution checksum missing. |

M02/M03 come from two causes and need two separate proofs: saving a grade
correctly does not fix a wrong verdict, and the reverse. M14 also requires a
decision on how to present the old measures already saved.

## Local reminders compatible with V1

| ID | Type | Initial priority | Finding |
| --- | --- | --- | --- |
| M11 | Important | P1 | Test notification replaces the recurring reminder, and the time is computed wrongly at minute 59. |
| M12 | Important | P1 | Exact alarm refusal presented as a success. |
| M18 | Suggestion | P2 | No next-day warning when the app stays closed. Extension of the behaviour to be decided. |

## Before online services or accounts return

| ID | Type | Initial priority | Assignment |
| --- | --- | --- | --- |
| M05 | Important | P1 | Share import truncated under the PostgREST cap; before any return of link sharing. |
| M07 | Important | P1 | Reset without a new-password step; V2 accounts. |
| M21 | Suggestion | P3 | Rename triggers a reread of the children; before optimising remote sync. |

The return of these capabilities does not follow from their presence in the
current code. V1 uses local files for the exchanges it keeps.

## Before commercial entitlements return in V3

| ID | Type | Initial priority | Finding |
| --- | --- | --- | --- |
| M01 | Important | P1 | Profile allows users to grant themselves subscription fields. To close before these remote entitlements are used at all, even if that came back as early as V2. |
| M06 | Important | P1 | Failed RevenueCat reread leaves stale entitlements after reconnecting. |
| M08 | Important | P1 | Import bypasses the free list quota. Offer caps are out of the V1 scope. |

## Social: no planned return

| ID | Type | Initial priority | Finding |
| --- | --- | --- | --- |
| M13 | Important | P1 | Social avatar can contact a server chosen by another account. |
| M19 | Suggestion | P2 | Leaderboard score editable, with no reliable producer identified. |

The decisions on public profile fields and avatar origin are still to be made
before a social return. The information shown before a cloud voice upload is
still to be framed before that online capability returns.

## Leftovers and limits

- Unversioned CocoaPods lock: historical Suggestion, still relevant for the
  reproducibility of an iOS build, even offline.
- Late error of an optional clip with no fallback: documented audio limit, to
  revisit when the audio concerned returns.
- Spanish feminine agreement: historical native review to carry out for the
  languages actually shipped; no new defect confirmed in this audit.
- The microphone, TTS, Store and two-device sync trials are no longer
  conditions for a V1 that excludes these capabilities. They are still needed
  before those capabilities come back. The physical trials of the offline core
  remain.

The host tests and local probes of the pass were completed by six PostgreSQL
suites, 66 Edge tests, seven bundles, 53 Python tests from the repository and
ten Python E2E tests. They prove neither physical delivery nor hosted
configuration. The probes established the defects; they are not the fixes.

## First proposed sequence

The [V2](../plans/2026-11-29-accounts-ai-v2.md) and
[V3](../plans/2026-11-29-subscriptions-v3.md) plans now name the owners:
M01 → V2-04, with a V3-03 non-regression check; M07 → V2-05; M21 → V2-07
if sync is kept; M05 → V2-16 before link sharing returns;
M06 → V3-04; M08 → V3-06. These assignments do not declare any fix.

1. Specify local identity and data takeover, then decouple startup.
2. Isolate V1 from the postponed capabilities and check the first launch with
   no network, with every needed resource bundled.
3. Handle M02/M03, then local imports and interface flows.
4. Fix the aggregates and the kept reminders, and validate offline persistence.
5. Then reactivate the capabilities of later releases in targeted PRs.

## Sources

- [Current status](../../PROJECT_STATUS.md)
- [Three-release decision](../decisions/2026-11-28-offline-v1-and-release-phases.md)
- [Integration records](../archive/reviews/2026-11-28-integration-cycle2.md)
- [Quiz grading and persistence](../../lib/presentation/providers/quiz/quiz_provider.dart)
- [Import and data](../../lib/data/repositories/vocabulary_repository_impl.dart)
- [Notifications](../../lib/services/notifications/notification_service.dart)
- [Server profiles](../../supabase/migrations/000_complete_setup.sql)
