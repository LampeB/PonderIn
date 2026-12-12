# Revalidations: marking them in the catalogue

*Translated from French on 9 December 2026; the original, including the
exact wording of the quote marked "translated from French", is in the git
history of this file.*

Plan approved by Thomas on 7 December 2026 (choice "Approve as is"), after
the "Stacked bar" lot of the [dashboard plan](2026-12-05-dashboard-example-look.md).

Thomas's rule (6 December): a behaviour counts only once, at the
lowest level that tests it. A higher test is accepted only if it
checks what cannot be checked lower down; it says so clearly and does not
count in any measure.

Thomas's clarification (8 December): "for me the rule and the screen are two
different things, so it makes sense to count both tests, but we just must
not say that they test the same thing" (translated from French). A higher
test that proves another part of the "then" therefore counts, and says so; only a test that redoes the same
check is a revalidation.

## Lots: 2 PRs, one at a time, then lot 2 (Trend) of the dashboard

1. **R1: convention, CI check and triage.**
   - In `docs/tests/behaviours.md`, a proof above the lowest
     level carries, right after its reference, "(part: what it proves on
     top)" if it proves another part of the "then", or "(revalidation:
     the same check, redone in the context of this level)" if it redoes the same check.
     The script reads these keywords; until 12 December 2026 they were
     written in French (`partie :`, `revalidation :`).
   - `tool/check-behaviours.ps1` refuses a higher proof without a note, an empty
     note, a malformed one, one placed on the lowest level or one that does not
     directly follow its proof, a proof outside the pyramid folders, and a row whose
     proofs all carry a note. Its cases are in
     `tool/test-check-behaviours.ps1`.
   - Triage of the behaviours proved at several levels: each higher
     proof gets its note, or is removed if it checks nothing more
     (duplicate) or is about something else (off topic). On a 🐞 row, the
     test that pins the defect counts, and a lower test that passes is removed.
     The table of decisions is in the PR.
2. **R2: dashboard.** The page reads these notes: a revalidation is
   excluded from the measures because it is marked, and appears as
   "revalidation" in the Behaviours tab; a part counts, and appears
   as "part". The texts of the page that still say a higher test
   never counts (`tool/test_dashboard.py`) are revised in this lot. A test of the lowest level
   skipped one night leaves the behaviour at 0 that night (it does not move to
   the level above).
