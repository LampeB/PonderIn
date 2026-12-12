# Plan — 90 % of behaviours covered by a test

*Translated from French on 9 December 2026; the original is in the git
history of this file.*

**Approved by Thomas on 6 December 2026.** It follows the
[plan of 2 December](2026-12-02-tests-by-behaviour.md): all the
High behaviours have a test (ceiling at zero); the task now is to cover 90 % of
the whole [catalogue](../tests/behaviours.md). Only measure: the rate per
behaviour, not lines.

## Calculation rule

- **Covered**: ✅ (verified) or 🐞 (a test records a known defect, with its ticket).
- **Not covered**: 🟡, ❌, and 📵 as long as the acceptance test or the on-device E2E has not proved it.
- **Left out**: ⏳ (feature not shipped yet).
- `tool/check-behaviours.ps1` shows the rate and fails if a row covered
  at base no longer is without a new "downgraded:" reason, or if an
  uncovered row leaves the count without a new "reclassified:" reason
  (French "rétrogradé :" and "reclassé :" until 12 December 2026)
  (rules detailed in the header of `docs/tests/behaviours.md`).
- A behaviour is proved at the lowest level. A higher test only serves
  for what cannot be checked lower down, is called a "revalidation" and does not
  count (Thomas's rule of 6 December). Clarified on 8 December: a higher test
  that proves another part counts; see the
  [revalidations plan](2026-12-07-revalidations.md).

Starting point: 152 / 285 = 53 %. 90 % = 257 behaviours covered.

## Lots: 6 PRs, one at a time, by feature

| PR | Catalogue sections | Gaps targeted | Planned step |
|---|---|---|---|
| 1 | Hands-free (13), Voice (12) | 21 | 61 % |
| 2 | Write (11), Cards (10) | 15 | 66 % |
| 3 | Preparing a session (8), common (9), spaced review (14), streak (15) | 21 | 73 % |
| 4 | Lists (5), Words (6), Import and export (7) | 17 | 79 % |
| 5 | Home (4), Progress (18), Settings (20) | 25 | 88 % |
| 6 | Grammar (16), Reminders (19), Data (1, 2), Startup (3), Interface (21), Content (22) | 27 | 90 % reached during the lot |

A test that reveals a defect moves the row to 🐞 with its V1 ticket;
these PRs do not fix the app. A probable defect without a ticket stays 🟡 or ❌
with a note, and Thomas decides on the ticket. On 6 December, Thomas decided to
fix in PR 2 the defects found by PR 1 (VOICE-01, VOICE-05,
VOICE-06, HF-11) and those of PR 2 (TYPE-10, CARD-09), and to change the
labels of the Write verdict (TYPE-01, TYPE-02).

## Progress

- **PR 1**: 16 behaviours covered, 168 / 285 = 58.9 %. Still out of
  reach on the host: HF-23 (real incoming call). A decision by Thomas
  is awaited on VOICE-01 ("Écoute en cours" only exists in hands-free).
  Three probable defects, found by reading the code, await a
  ticket: VOICE-05 (refused microphone shown as "Pas reconnu" in voice mode, "pas
  entendu" in hands-free), VOICE-06 (without an engine, "Pas reconnu" instead
  of "Aucun moteur"), HF-11 (misunderstood answer graded wrong without a
  message).
- **PR 2**: 19 behaviours covered, 187 / 285 = 65.6 % (planned 66 %).
  Fixed in the app on Thomas's decision: VOICE-01 ("Écoute en cours"
  in voice mode), VOICE-05 (refused microphone: message and keyboard), VOICE-06 ("Aucun
  moteur" when the microphone is tapped), HF-11 (wrong but close answer: "pas
  bien compris — répète"), TYPE-10 (empty field ignored), CARD-09 ("Écouter"
  button); Write labels "Correct !" and "À revoir ! Réponse :"
  (TYPE-01, TYPE-02). Remaining: TYPE-12 (the phone's Korean keyboard, on a
  device).
- **PR 3**: 19 behaviours covered, 206 / 285 = 72.3 % (planned 73 %).
  Fixed in the app on Thomas's decision of 6 December: SRS-02 (a
  card is due from the start of its day, rule of the ADR of 4 December).
  The end time of a session is read from the study-day clock, to
  prove STRK-05 (the calendar day of the end of the session counts, as
  [synchronisation](../synchronization.md) says). QUIZ-04 reads
  "card passed without an answer": a wrong answer is graded and does not come back;
  the catalogue wording says so, a reading for Thomas to confirm. Still out of reach on the host: SRS-10 (daylight saving change) and
  SRS-11 (time zone change): the tests run in a single time zone.
- **PR 4**: 17 behaviours covered, 223 / 285 = 78.2 % (planned 79 %:
  the three features are fully covered, the gap comes from
  the estimate). Fixed in the app on Thomas's decision of 6 December:
  LIST-16 (failed read: translated message, without the raw error), WORD-14
  (a pair already present, case and spaces ignored, is refused with a
  message; another translation stays a new word), IO-11 (file over
  5 MB refused with a message), IO-14 (picker that does not open:
  translated message). LIST-13 is rewritten on Thomas's decision of 6 December: My lists shows all the
  pairs, each card shows its own ("FR → KO"), because a free list
  can have a pair outside the six of the header (multi-language decision of
  13 August); filtering would make it impossible to find. Rule noted in
  [multi-language](../design/map/multi-language.md).
- **PR 5**: 17 behaviours covered, 240 / 283 = 84.8 % (planned 88 %:
  25 gaps were left, not 28). Fixed in the app on Thomas's decision
  of 6 December: HOME-07 ("Reprendre" follows the last list
  studied, on the home screen and the daily path), V1-12 (Progress opened as a
  tab no longer has a Back that fails; from the profile, Back returns there),
  V1-13 (totals of sessions and cards over the whole history, a word mastered
  in both directions counts once, streak unit translated). V1-13 stays
  open on three points: "Maîtrisés" that takes the last summary
  (STAT-03 at 🟡), the format of numbers and percentages (STAT-08 at 🟡) and
  measuring the cost on a large volume. Summaries saved before the
  fix keep their doubled count (Thomas's decision of 6 December). Reclassified ⏳: HOME-03 (the label
  "M mots à découvrir" was removed on 27 November, because its number was
  made up) and HOME-12 (the frozen daily plan remains to be built). Still
  partial: SETG-03 and SETG-04 (language of the whole interface), SETG-07 (the
  recordings keep their pitch), SETG-09 (listening duration).
- **PR 6**: 17 behaviours covered, 257 / 283 = 90.8 %, **target
  reached**. Verified: GRAM-03, GRAM-04, GRAM-05, GRAM-09, GRAM-10, GRAM-16,
  OFF-08, REM-05, REM-06, REM-08, REM-13, LIFE-06, LIFE-11. Defects recorded
  by a test that describes them: OFF-11 (offline banner that still speaks of
  synchronisation on the home screen and the lists, V1-06), UI-05, UI-06 and UI-07 (screen-reader names,
  target sizes and contrasts of the tabs, V1-11). V1-11 is widened to these three
  defects (Thomas's decision of 6 December). Probable defects without a ticket, left as they are: OFF-09
  (a failed startup opens the home screen without "Réessayer") and UI-10 (system
  Back on a tab root quits the app).
- **After PR 6**: on Thomas's decision of 6 December, OFF-09 and UI-10
  get a ticket, V1-24 (message and "Réessayer" at startup) and V1-25
  (system Back on the root of the tabs). A test describes each defect;
  the two rows move to 🐞: 259 / 283 = 91.5 %.
