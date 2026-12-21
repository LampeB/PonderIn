# Plan — tests measured by behaviour

*Translated from French on 9 December 2026; the original is in the git
history of this file.*

**Approved by Thomas on 2 December 2026.** It follows on from the
[plan of 30 November](2026-11-30-test-pyramid.md) after its lot 3: the target
"90 % of lines" gives way to the behaviour catalogue. One PR per lot,
in order; each lot starts only with Thomas's agreement. The pyramid of
[writing-tests.md §1](../tests/writing-tests.md#1-the-test-pyramids) stays the
rule: each behaviour is proved at the lowest level that can prove it.

## Why we change

The 90 % counted the lines run by the tests. That figure does not say whether
a behaviour is checked: a line can run without any test checking
its outcome, and a risk such as "an upgrade wipes the data"
matches no missing line. At lot 3, we had 90.2 % of lines while
the upgrade, relaunching the app, hands-free end to end and
review over several days were not tested.

We now measure three things, in this order of importance:

1. **Behaviours**: the share of the V1 behaviours of the
   [catalogue](../tests/behaviours.md) that have a test proving them. It is
   the main indicator and the CI check.
2. **Test strength (mutation)**: on the core logic, the share of deliberate
   errors that the tests catch (lot D).
3. **Lines**: a net against dead code, no longer the main target. The 90 %
   floor of `tool/check-coverage.ps1` stays in place for now
   (Thomas's decision of 3 December), to be discussed again when the behaviour
   check is strict.

## How it works

- **Catalogue**: [`docs/tests/behaviours.md`](../tests/behaviours.md), 291
  atomic behaviours in 22 areas. One behaviour = one action + one
  observable outcome = at least one test. Each row has an identifier
  (`HF-01`), a risk H/M/L (E/M/F in French until 12 December 2026), a status and its proofs. It replaces
  `feature-coverage.md`, archived in
  [docs/archive/tests/](../archive/tests/feature-coverage.md).
- **Proofs**: a column of the catalogue cites each test as
  `folder/file#fragment` (path under `test/` without `_test.dart`, a literal
  piece of the title). The 1,400 existing tests are not renamed. The file
  and the fragment are checked on every CI run.
- **Statuses**: ✅ verified, 🟡 partial, 🐞 known defect recorded, ❌ not tested,
  📵 device only, ⏳ feature not shipped yet. The catalogue defines them.
- **CI check**: `tool/check-behaviours.ps1`, in `pr-validation.yml` and
  `test.yml`. It fails if a proof is found in no test title,
  if a status does not match its proofs, if a row is malformed, or if
  the number of **H** ❌ behaviours exceeds its ceiling. On a PR, it also
  refuses that an H ❌ of the base leaves the count without a proof (except a
  reclassification noted "reclassified:") and that the ceiling rises (except
  by one per row noted "added:" or "downgraded:"). It writes the
  table by risk in the CI summary. Since 6 December, it also shows
  the behaviour coverage and refuses that a covered row stops being
  covered without a new "downgraded:" reason, or that an uncovered row
  leaves the count without a new "reclassified:" reason ([plan of 6 December](2026-12-06-behaviour-coverage-90.md)).
  The script reads these note keywords; until 12 December 2026 they were
  written in French (`reclassé :`, `ajouté :`, `rétrogradé :`).
- **Ceiling**: 51 H ❌ behaviours at lot A. Each PR that proves one
  lowers the ceiling in the same commit; it never goes back up. It is 0 at the
  end of lot B: from then on, no H behaviour without a test.
- **V1 release**: all H behaviours are ✅, or 📵 and covered by the
  V1-20 physical acceptance test; no 🐞 H left.

## Status at lot A

Snapshot of 2 December 2026; the CI summary gives the up-to-date figures. Out of 148
H behaviours: 20 ✅, 69 🟡, 2 🐞, **51 ❌**, 2 📵, 4 ⏳. The six review passes
of lot A brought more than 50 ✅ down to 🟡 or ❌: the rule is that a ✅ proves the whole
written outcome, where the row places it, and not an isolated pure rule.

## The lots

Lots 0 to 3: done, see the [plan of 30 November](2026-11-30-test-pyramid.md)
(pyramid, CI floor, missing V1 tests, Flow level, PR no. 37).

### Lot A — Catalogue and check by behaviour
- **Goal**: that CI measures behaviours and blocks any rise in
  H behaviours without a test.
- **Files**: `docs/tests/behaviours.md`, `tool/check-behaviours.ps1`, the
  two workflows, this plan, links of the old feature coverage
  updated. No product code or test changed (a single test comment
  pointed to the old page).
- **Done when**: CI green, table in the CI summary, ceiling at 51.

### Lot B — The missing H behaviours, in Thomas's order
0. **Database upgrades** (first, Thomas's decision of 3 December):
   UPG-01 to UPG-08. The real schema of each version present in `main`
   (1, 2, 10 to 15) is extracted from its commit into
   `test/fixtures/database_schemas/`. Versions 3 to 9 only existed on
   the multi-language branch squashed into commit 931913d, never released
   (confirmed by Thomas on 3 December): UPG-01 does not cover them. The test
   of UPG-08 found a defect: an upgrade stopped midway left the
   database half migrated, and the app never opened it again. Thomas chose to
   fix it in this lot: all the steps, and writing the new
   version, run in a single transaction.
1. **Relaunching the app keeps the data**: LIFE-01 to LIFE-05, LIFE-07 to LIFE-09
   on a real relaunch, SETG-05. The Flow tool learns to reopen the same
   file-based database (`relaunchFlowApp`, with the saved preferences). Done on
   3 December: everything is verified except LIFE-05, recorded as a known defect. Without
   network, the displayed streak drops to 0, because it only comes from the server
   profile; the fix belongs to V1-03 and V1-04 (local identity). Fixed on
   18 December by V1-03 and V1-04: LIFE-05 passes (local study days). The
   relaunch is a clean shutdown: a hard kill (LIFE-10 to LIFE-12)
   will need another variant. Debt: the test finds the menu of a list
   card through the name of a private class, closes the language choice with a
   tap at fixed coordinates and reads translated texts; `WidgetKeys`
   will replace them in a PR that may touch `lib/`.
2. **Hands-free end to end**: HF-01, HF-22, then HF-02, HF-05 and HF-06
   in the full journey, with the recognition simulator and a simulated
   voice. HOME-05 and HOME-06 (start in the chosen mode) follow.
   Done on 3 December (`test/flows/hands_free_flow_test.dart`): the cards
   are made due by moving their review date forward, as after a day.
   The simulator skips real listening (switch from speaker to microphone,
   engine race): the `quiz_screen` widget tests prove them
   card by card, but none goes as far as the summary. HF-01 therefore stays 🟡; lot
   E will prove it on a device. Since 6 December, HF-01 is ✅ (widget test
   up to the summary with real listening, plan of 6 December).
3. **Edit or delete a word, then study**: WORD-04, WORD-06, WORD-07,
   WORD-11, WORD-12 in a journey. For WORD-08, Thomas decided on
   4 December: an edited word counts as a deleted word then a new
   word, which starts from zero (clarification added to the ADR); the test will come with
   the fix (finally written before, as a known defect: see step 17). Done on 4 December
   (`test/flows/word_change_flow_test.dart`): WORD-06, WORD-07, WORD-11 and
   WORD-12 are verified. WORD-04 is recorded as a known defect: text
   typed already composed is kept as is, but text pasted in
   decomposed form (é written as e + accent) is saved as is, without
   NFC. The checking of vocabulary answers does not normalise this
   form: the same word typed normally ("été") is then refused in the quiz.
   Thomas chose to normalise on 4 December (see his decisions); the
   fix belongs to a PR that touches `lib/` (fixed on 20 December, V1-09: words are saved in NFC). The test also showed that the "Nouvelle liste" (new list) button
   covers the middle of the last list card on a phone screen:
   the new list can end up last, because the lists are sorted by their
   change date, to the second, without a second criterion. The test taps the
   visible part; the fix (second sort criterion, bottom margin at the
   height of the button) belongs to a PR that touches `lib/`. The journeys
   `own_list_flow_test` and `relaunch_flow_test` still tap the centre of
   the card: the `WidgetKeys` PR will share these helpers in `flow_app.dart`.
   WORD-07 is proved on a distant rewrite; an old form one typo
   away stays accepted, by the intended tolerance of the check.
4. **Hangul Level 0**: HAN-01 to HAN-05 stay ⏳; their tests come with
   the feature. *Done on 13 December: Level 0 shipped with PR 67,
   HAN-01 to HAN-05 are proven.*
5. **Spaced review over several days**: SRS-03, SRS-04, SRS-08, SRS-11,
   SRS-12, with a controlled clock. Done on 4 December
   (`test/flows/spaced_review_flow_test.dart`): the app reads the time everywhere
   with `DateTime.now()`, and a controlled clock would need a dependency
   (`clock`) and touching `lib/`. The test therefore makes time pass by
   moving back the saved review dates (progress, sessions,
   answers), then reopens the app on the same database for the 30-day absence
   and the clock set back. This amounts to the same for the due cards and their
   scheduling, which compare these dates with the current time; the study
   days and the streak are not shifted, so this substitute does not hold
   for them. The old wording of SRS-04 cited "Prendre la carte" (take the card), which
   opens the discovery of a list: the row now cites the daily
   review, like HOME-04, proved by the same journey. Before the 30 days and
   the clock set back, the cards are learned ("review" state) and one is
   forgotten ("relearning"): it is in these states that scheduling
   depends on elapsed time. SRS-01, SRS-03, SRS-04, SRS-08 and SRS-12 are verified. SRS-11
   (time zone change) stays ❌: the time zone of the test process cannot be
   changed midway; it will need the controlled clock or
   lot E. SRS-02 stays 🟡: the rule was set on 4 December (due from the start of the
   day), the fix remains to be done. Follow-up of 6 December: fixed in
   PR 3 of the [90 % plan](2026-12-06-behaviour-coverage-90.md), SRS-02 is verified.
   Follow-up of 21 December: the test process changes zone in place
   (`test/helpers/time_zone.dart`), SRS-11 is verified.
6. **Export then import**: IO-04 (the file goes to sharing), IO-05 to IO-07
   through the interface, IO-09, IO-10, IO-12. Done on 4 December
   (`test/flows/export_import_flow_test.dart`): an English → Korean list
   exported from its page goes to sharing as JSON, and the same file,
   reimported from the lists menu, gives back the same pair and the same
   words. IO-01, IO-04, IO-05 and IO-06 are verified; IO-07 already was at
   the repository level (the interface enters neither tags nor examples). An empty
   file and a file from another app are refused without creating anything, but
   with a raw English message: IO-09 and IO-10 are known defects
   (V1-10; fixed on 19 December, see the end of lot B). IO-12 (failure while writing) stays ❌: it needs a
   database failure in the middle of the import, which the Flow tool cannot
   do; it will come with the fix of V1-10 (finally proved at the
   repository level: see step 17).

**Rest of lot B**, in the order chosen by Thomas on 4 December
(H ❌ behaviours outside the six points):
7. **Lists**: LIST-08, LIST-10 (deleting a list leaves the others
   intact). Done on 4 December (`test/flows/list_delete_flow_test.dart`):
   cancelling the deletion removes nothing; confirming it removes the list and
   its progress, and all the other lists, starter lists included,
   keep their words and their progress.
8. **Double tap**: QUIZ-02. Done on 4 December
   (`test/flows/double_tap_flow_test.dart`): "Je savais" tapped twice,
   then again while the card leaves, grades the card only once;
   "Valider" and "Continuer" tapped twice when typing save a
   single answer and skip no card.
9. **Home**: HOME-10 (each direction keeps its path). Done on
   4 December (`test/flows/two_directions_flow_test.dart`): French →
   Korean and Korean → French are each studied from their daily
   path. Once ten cards of one and four of the other are due, the home screen of
   each direction shows its own "Mon parcours" (my path) block (current list,
   lessons to discover) and its own counter, never those of the other; its
   daily review only asks its own cards; going back to the first direction
   finds its path and its counter again. HOME-01 ("N cartes à revoir" on
   the home screen) is proved along the way.
10. **App killed mid-work**: LIFE-12, LIFE-13, QUIZ-07. Done on
    4 December (`test/flows/killed_app_flow_test.dart`). The Flow tool can
    simulate a hard kill: `FlowCrashRecorder` copies the database file
    and its journal after each write, and `relaunchFlowApp(killedAt:)`
    relaunches the app on one of these copies, as after a kill by the system.
    An import and a list deletion killed after any
    write leave the list absent or whole, never half. Three
    cards graded then "Quitter", or then a hard kill, keep their
    grades; LIFE-10 thus moves to verified. Mutations caught: write
    outside a transaction (import and deletion), grades saved later.
11. **Updated content**: LIFE-15. Done on 4 December
    (`test/flows/content_update_flow_test.dart`). The Flow tool can serve
    other content files, like a new version of the app
    (`serveFlowAssets`). The test found a defect: a new version of the
    content does not reach an install already seeded: the starter
    content is applied only once per pair, again only if a
    version changes the flag key by hand, and the content version
    is read nowhere (LIFE-14 becomes a known defect; fixed by V1-15 on
    21 December: the content version is recorded per pair and a higher
    one tops the pair up once more). When the content
    is applied again, its added word arrives and the words that
    the learner rewrote or deleted stay as they are: LIFE-15 verified.
    Mutations caught: content applied without recognising the existing
    words, content that rewrites the existing words.
12. **Interface in Korean**: SETG-04, UI-04. Done on 4 December
    (`test/flows/interface_language_flow_test.dart`), in English too
    (SETG-03, UI-03). Chosen in the settings, the language applies to
    each tab, to the daily path, to a list and its words, and to a
    card session up to the summary: no French interface text
    (found thanks to `fr.json`, anywhere in a displayed text, a tooltip
    or a screen-reader label, at each position of the lists) and
    no overflow. The Flow tool now loads all the languages of
    the app, with French as fallback, like the app; a test checks that
    its list stays that of `PonderInLocalization`. The four rows
    stay partial: only the absence of French is checked, and hands-free,
    write and voice modes, grammar lesson, import and export,
    first launch, statistics with sessions, profile sub-screens,
    editing or deleting a word, dialogs and transient messages are not
    covered. Finding: the
    names of the starter lists stay in the language of the first launch
    (learner data, editable), and the texts of the development section
    of the settings are in French, on purpose and in debug mode
    only. Thomas's decision of 4 December, content to complete (batch
    U8 of `docs/content-roadmap.md`): in Korean, the Grammar tab shows
    three rule titles in English ("The topic particle 은/는"…), because
    `assets/seed/grammar/ko/rules.json` only has the French and English titles
    and the app falls back to English. Mutations caught: missing Korean translation (the
    French shows as fallback), including in a composed text ("18
    mots") and at the top of the settings off screen, language name left
    in French, tooltips left in French ("Exporter", "Quitter"),
    overflow in Korean only.
13. **Streak**: QUIZ-14, STRK-01 to STRK-04. Done on 4 December
    (`test/flows/streak_flow_test.dart`), after Thomas's decision:
    the app computes the streak on the device, then syncs it
    ([ADR](../decisions/2026-12-04-offline-streak.md)). A single calculation
    (`displayedStreakProvider`) serves the home screen, the profile and the
    statistics; the Flow tool simulates the server (`FlowServer`), cut off then
    reached again during the journey (superseded on 18 December by V1-04: no
    account in V1, `FlowServer` removed, streak from local days only). Visible change: after a missed day,
    the displayed streak drops to 0 instead of keeping the server's old
    figure. LIFE-05 stays a known defect: the server profile is not
    kept on the device (V1-03); fixed on 18 December by V1-03 and V1-04.
    Mutations caught: home screen that reads the
    server profile, server chain ignored.
14. **Fonts and network**: OFF-05, OFF-06, OFF-07. Done on 4 December
    (`test/flows/offline_flow_test.dart`), three known defects. The Flow tool
    records the requests attempted by the Dart HTTP clients (`flowRequests`:
    account server, fonts, `dart:io` clients), without sending anything;
    native SDKs (RevenueCat, configured by `main()`, which the Flow tool does not
    run) are not seen and remain to be proved on a device. Without
    network, a V1 journey (home, list and words, session, summary) tries the
    profile and `record_study_day` (V1-04) and downloads the fonts. No
    interface font ships with the app, Hangul included: only the
    icon font does (V1-07). The Hangul glyphs will be checked by
    the lot F screenshots, once the fonts are bundled. **Update of 18
    December:** V1-04 removed the account server and V1-07 ships the fonts
    (`assets/google_fonts/`); the journey sends no request and the
    screenshots use the shipped files.
15. **Whisper engine**: VOICE-13, VOICE-14. Done on 5 December on
    the computer and not on a device
    (`test/widget/screens/quiz_screen_test.dart`), two known defects
    (V1-23): on Android, the Course setting, the default one, requests the
    142 MB model as soon as listening starts, in voice mode as in hands-free,
    with no consent and no way to refuse. The phone's engine already listens
    while the model is missing; only the System setting never requests it.
    A fake engine counts the model requests; the real
    download remains to be seen on a device. Mutations caught: request
    removed, request also in System mode. Fixed on 19 December by V1-23:
    the consent is asked before the session starts and both rows are ✅.
16. **Out-of-V1 screens still visible**: OFF-02, OFF-12, SETG-11. Done on
    5 December (`test/flows/v1_scope_flow_test.dart`), three known defects
    that will be reversed with V1-04, V1-05 and V1-06: without an account, the first
    launch opens on the sign-in screen (reversed on 18 December by V1-04: it
    opens on the home screen with a local profile); the settings keep
    COMPTE, ABONNEMENT and "Se déconnecter"; the profile, the add-word dialog,
    a list's menu and the list of lists offer
    sign-out, Premium, AI and the share link; social no longer has a tab
    but its route still opens the screen; the 4th list is refused and opens
    the subscription offer. Not covered yet: the 50-word cap, the
    AI quota and the `ponderin://import` and `ponderin://auth` links. Mutations
    caught: account section removed, share link removed, AI button of the
    dialog removed, social route removed, list cap raised. All three reversed on
    19 December by V1-06: the tests now prove that no entry, route or cap
    remains (the 50-word cap in `test/integration/paywall_gate_test.dart`).
17. **The last two**: WORD-08 and IO-12, on 5 December; the ceiling
    drops to 0, end of lot B. IO-12 is verified: a write that fails in the
    middle of an import cancels the whole import
    (`test/integration/vocabulary_repository_test.dart`, mutation caught:
    import without a transaction). WORD-08 was a known defect (fixed by V1-08, see below)
    (`test/flows/word_change_flow_test.dart`): the edited pair keeps the
    progress of its old form, whereas Thomas's rule makes it
    start from zero; the test comes before the fix, with Thomas's agreement
    to carry on towards the thresholds (5 December). The fix touches `lib/`
    and will be presented to him; it is attached to batch V1-08 (choice of
    5 December). On a write
    failure, the screen shows the raw technical message of the exception,
    like IO-09 and IO-10 (V1-10). Fixed on 19 December by V1-10: IO-08,
    IO-09 and IO-10 are ✅ and the write failure shows a translated message.
    WORD-08 fixed on 19 December by V1-08: an edited pair starts again from
    zero and the test now proves it.

### Lot C — The M behaviours
In order of risk, starting with the 🟡 whose note says what is missing.

### Lot D — Mutation tests on the core logic
- **Goal**: prove that the tests catch errors, not only that they
  run the code.
- **Tool**: Dart package `mutation_test` (development dependency).
  **New dependency: covered by Thomas's general agreement of
  4 December on test quality, to be announced to him when it is added.**
- **Scope**: FSRS, answer checking, session assembly,
  streak and reminder rules.
- **When**: every night and on demand, not on every PR (too long).
- **Done when**: mutation score per file; floor set with Thomas from
  the measure; each surviving mutant is caught by a new test or
  justified.

### Lot E — On-device E2E (former lot 4)
2 or 3 offline Patrol journeys on an emulator, every night. They take the
📵 behaviours that can be proved on an emulator. Depends on V1-04 (app without an
account); to discuss again before starting.

### Lot F — Rendering (golden, former lot 5)
*Delivered on 13 December 2026 (PR 144) with a wider scope, PR 2 of the
[coverage-by-feature plan](../decisions/2026-12-06-coverage-by-feature.md)
validated by Thomas:* not 5 screenshots but every screen of the V1 journeys,
31 screens at three sizes, light and dark (186 captures; dialogs not captured
yet), on PRs that touch
the app, nightly and on demand (`golden.yml`); see the
[writing guide §5.1](../tests/writing-tests.md#51-golden-layer-testgolden).
The captures first used test-only copies of the fonts; since V1-07 (18
December) they use the fonts the app ships in `assets/google_fonts/`, and
OFF-06 and OFF-07 are verified.

### Lot G — Test docs up to date (former lot 6)
`docs/tests/` describes the catalogue, the check, mutation and the real
pyramid.

<a id="décisions-attendues-de-thomas"></a>

## Decisions awaited from Thomas

None for now.

<a id="décisions-de-thomas-du-5-décembre"></a>

## Thomas's decisions of 5 December

- **No per-folder floor for the app**: the threshold stays global, 90 % of the
  lines of the whole app, enforced by CI. *Replaced on 6 December by
  [targets per feature](../decisions/2026-12-06-coverage-by-feature.md); the
  global floor stays.*
- **Batch for the fixes of WORD-08 and WORD-04**: the progress of an edited
  word (WORD-08, fixed on 19 December) goes to batch V1-08, which carries the durability of
  progress; normalising words on save (WORD-04, fixed on 20 December) is
  a follow-up of V1-09, already delivered for quiz input.

## Thomas's decisions of 4 December

Recorded in the ADR
[Word forms, edited words and day-based due dates](../decisions/2026-12-04-word-forms-edits-and-due-day.md):
normalise words (WORD-04), remove the progress of the old form
of an edited word, which starts from zero like a new word (WORD-08), card due from the start of
its day (SRS-02). Thomas also accepts any improvement of the
coverage or quality of the tests, provided he is told each
time what is put in place; the `mutation_test` dependency of lot D is
one application of it, to be announced to him when it is added.

## Thomas's decision on the streak (4 December)

[The streak is computed on the device, then synced](../decisions/2026-12-04-offline-streak.md),
with a general principle: compute locally, then sync with the
server.

## Known defects

The list of defects recorded by the tests (M11, M12, page not found,
unreadable list file) stays in the
[plan of 30 November](2026-11-30-test-pyramid.md#known-defects-recorded-by-the-tests);
in the catalogue, they are the 🐞 rows.

To examine later, with no fix for now (found on 4 December
2026 while stabilising `vocabulary_network_deadline_test.dart`): the
restore budget counts all the local SQLite work of the restore, not
only the network: opening and migrating the database, loading
the checkpoint and writing each page received
(`lib/data/repositories/vocabulary_repository_impl.dart`, `_restore`). On
a slow device with a large catalogue, this local work may consume a
share of the time meant for the network. To confirm with a test before deciding whether it is a
defect.

## Sources
- [Requirements coverage (itemis)](https://www.itemis.com/en/glossary/requirements-coverage/)
- [100 % code coverage does not mean tested (DZone)](https://dzone.com/articles/100-code-coverage-means-tested)
- [Risk-based testing (Testlio)](https://testlio.com/blog/risk-based-testing)
- [Mutation testing (Wikipedia)](https://en.wikipedia.org/wiki/Mutation_testing)
- [mutation_test for Dart](https://pub.dev/packages/mutation_test)
