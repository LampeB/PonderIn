---
status: accepted
date: 2026-12-04
owners: [Thomas]
supersedes: []
---

# Decision — word forms, edited words and day-based due dates

## Context

The behaviour tests of batch B
([plan](../plans/2026-12-02-tests-by-behaviour.md)) raised three questions the
code did not settle:

- a word pasted in decomposed form (é written as e + accent) is saved as is,
  then the same word typed normally is refused in the quiz (WORD-04);
- when a word is edited, its progress has no written rule (WORD-08); today
  the variant keeps its id, and therefore its progress;
- a card is due at the exact planned time, not from the start of its day
  (SRS-02).

Thomas answered them on 4 December 2026 (translated from French):

> yes, in general we must normalise to avoid as much as possible the issues
> caused by different standards, and if for example someone forgets a "="
> it's fine, same for "'"
>
> if we edit a word we edit its progress and remove the progress of the word
> before the edit so as not to pollute the data
>
> due dates are by day, which means that technically someone could do one at
> 11:30 pm and one at 00:01 and chain two days, but that's fine, we accept it

## Decision

1. **Word forms.** Words are normalised to avoid differences between
   standards: Unicode form (NFC) and apostrophe variants (’ and '). In an
   answer, a forgotten "=" or "'" is tolerated. The rest of the punctuation is
   to be confirmed with Thomas in the fix PR.
   **Superseded on 7 December 2026** (Thomas's decision: "we only accept exact
   answers as we would see them in the dictionary"): in writing, apostrophes,
   hyphens and spaces are required as in the dictionary form, and "=" is no
   longer a separator; the Unicode form, apostrophe and hyphen variants,
   case, accents and punctuation stay normalised.
2. **Edited word.** Editing a word edits its progress, and the progress of the
   old form is removed so as not to pollute the data. Two readings remain to be
   settled with Thomas before the fix: the progress follows the edited word,
   or the new form starts from zero.
3. **Due date.** A card is due from the start of its day. A learner who
   reviews at 11:30 pm then at 00:01 and chains two days is accepted.

## Clarification by Thomas on 4 December 2026

Thomas settled the two readings of point 2 the same day (translated from
French):

> an edited word must be considered as a deleted word followed by the
> addition of a new word, so we forget the old one and start from zero on the
> new one

An edited word therefore counts as a deleted word followed by a new word
added: the progress of the old form is removed and the new form starts from
zero. The fix of WORD-08 follows this reading.

## Consequences

- V1-09 keeps Unicode and apostrophe normalisation among the documented
  tolerances; the tolerance of a forgotten "=" and "'" is removed on
  7 December 2026 (see point 1).
- WORD-04 (known defect) and SRS-02 (partial) are fixed in PRs that touch
  `lib/`, presented to Thomas beforehand; their tests then move to the target
  rule. WORD-08 gets its test with the fix.

## Follow-up of 5 December 2026

With Thomas's agreement to continue towards the test thresholds, the WORD-08
test is written before the fix: it records the current behaviour as a known
defect (the edited pair keeps the progress of its old form) and will flip
with the fix. The same day, Thomas let the batch be chosen: the WORD-08 fix
goes to batch V1-08, the WORD-04 fix (normalisation on save) is a follow-up of
V1-09.

## Follow-up of 6 December 2026

Thomas chose to fix SRS-02 in PR 3 of the
[90% plan](../plans/2026-12-06-behaviour-coverage-90.md): due cards, their
counters and the list statistics count every card planned before the start of
the next day (`lib/core/utils/due_day.dart`).

## Follow-up of 9 December 2026

The start of the next day is computed in Dart then passed to SQLite as a
value, for all due cards and their counters. Before, the counters asked SQLite
for it with `'localtime'`, which the SQLite shipped with Windows returns
empty: on a Windows PC, `flutter test` then found no due card (8 flows
failing). An open counter moves to the new day at its next periodic read.
Thomas chose this fix on 9 December. Test:
`test/integration/smart_lists_test.dart` (no query asks SQLite for the local
time).

## Follow-up of 19 December 2026

WORD-08 is fixed (V1-08, PR 6 of the V1 defects plan): a new text on either
side of a word removes the progress of the whole pair (every variant of the
word), both ways, in the same
transaction as the edit; the word then comes back like a new word. The review
history is kept, as when a word is deleted. Saving the same words or changing
only the register or the language keeps the progress. When a starter list
edited offline joins its server copy, a rewritten word does not inherit the
server copy's progress of its old form, even when the server copy already has
the same new text or the learner undid the edit (the edit is recorded when it
is made). A text change restored from a server copy edited on another device
does not reset the progress yet: V1 starts no server
([native boundary](2026-12-19-v1-native-boundary.md)); to handle with sync in
V2. The starter reconciliation itself runs only when a server copy is restored,
so never in V1; its WORD-08 cases are ready for the return of sync. Tests:
`test/integration/concept_variant_test.dart`,
`test/integration/seed_starter_lists_test.dart` and
`test/flows/word_change_flow_test.dart`.

## Follow-up of 20 December 2026

WORD-04 is fixed (V1-09, PR 7 of the V1 defects plan): a word added,
edited or imported is saved in the composed Unicode form (NFC), so a word
pasted in decomposed form is the same text as the word typed on a keyboard,
in the quiz and in the duplicate check. Apostrophes are saved as typed: the
quiz already treats ’ and ' alike. A word saved decomposed before the fix and
saved again unchanged keeps its progress and its audio, since only its form
changes. Words received from a server copy are not normalised: V1 starts no
server ([native boundary](2026-12-19-v1-native-boundary.md)); to handle with
sync in V2. Tests: `test/integration/concept_variant_test.dart`,
`test/integration/vocabulary_repository_test.dart` and
`test/flows/word_change_flow_test.dart`.

## References

- [Behaviour catalogue](../tests/behaviours.md): WORD-04, WORD-08, SRS-02.
- [Offline V1 plan](../plans/2026-11-29-offline-v1.md): V1-08, V1-09.
- Tests: `test/flows/word_change_flow_test.dart`,
  `test/integration/progress_repository_test.dart`.
