# Vocabulary flow: introduction + gate

**Status: 🟢 model decided · 🟠 details proposed** ·
diagram: `../diagrams/word-lifecycle-gate.svg`

## Decided (user, 2026-07-22, clarified on 2026-09-12)
- The guided course introduces new words in batches before their graded
  practice: discovery and echo remain the recommended first contacts.
- This gate is **not global**: from any created or imported list,
  the user can immediately start a vocabulary quiz,
  even for words never seen yet. The course suggests an order; it must
  never lock in the user who only wants to review a list.
- Vocab lists can still be created by the user (2026-08-06) —
  unlike grammar.

## Proposed — not yet vetted (Claude)
- Intro deck: one word per page (word, translation, auto audio + replay, highlighted
  example), batch of 5-10, free swipe
- "Echo" practice: ungraded MCQ in both directions right after the batch
- End screen: chips of the batch + "they will show up in your reviews"
- Course vocab units = themed batches tagged by level; personal
  lists can be offered in Discover without counting in x/20
- Free practice on an unstudied list → immediate quiz possible; Discover
  stays a recommendation, never a block

## Decided (user, 2026-08-21) — daily new-word budget
- **5 to 10 new words per day** — range chosen to last over
  time: 35-70/week, 150-300/month, a sustainable pace without
  burning out (the user's reasoning, not just an arbitrary
  number)
- **Adaptive, re-evaluated EVERY WEEK**: at the end of the week, the
  system checks whether the user kept up with the given pace (words
  introduced vs words actually absorbed/reviewed on time) and adjusts the
  next week's budget within the 5-10 range — lowers it
  if it overflows, raises it if it is too easy
- Proposed starting default (Claude, to validate): 6/day, until the
  first weekly re-evaluation
- Settles the historical 🔴 ("default daily budget ~8?") —
  replaced by a range + adaptive mechanics rather than a fixed number

## To decide 🔴
- Size of the introduction batch in one session (5-10 words per BATCH is still
  open — different from the DAILY budget above, which can be
  spread over several Discover steps); the exact form of the echo
  (is an MCQ enough?); the exact weekly re-evaluation formula
  (which follow-through threshold triggers a decrease/increase, and by how much)

Links: [[daily-chain]] · [[course-home]] · [[grammar-flow]] (prerequisites)
