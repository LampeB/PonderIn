# Today's path (the daily steps)

**Status: 🟢 principle decided · 🟠 mechanics proposed**

> **30 December 2026, pond charter PR 4.** The separate screen (S18,
> `/daily-path`) is removed: the [pond charter](../charte-etang.md) does not
> draw it, and **Today** (`/home`) now holds its three functions: review the due
> cards in one tap, study a list, open the lessons from the current one. Choosing the mode is
> "Change", then [Prepare a session](free-practice.md). The frozen daily plan
> below was never built and stays an idea. What follows is the history.

## Decided (user, 2026-07-22)
- Two flows: Learn (new, never graded at first contact) / Review
  (known, FSRS) — composed into a daily plan
- "Today's path/plan" navigation chosen among the options

## Decided (user, 2026-08-07)
- Today's path has its own DEDICATED SCREEN (S18), opened by a
  "Today's path" card on the home screen
- Design base validated "for now": the dark panel with steps

## Implemented (V0, 2026-09-12)

- The home card now opens S18 (`/daily-path`): a dedicated entry,
  set in the context of the active pair.
- This first slice only links capabilities that already exist: review
  of what is due per pair (with a mode choice), Lessons hub and Free practice.
  It creates neither a streak nor a fake completion.
- The path stays explicitly optional: lists and their direct quizzes are
  never blocked by this screen.

## V3 implementation — 2026-09-29

`DailyPathScreen` replaces this first slice with a V3 trail: due
reviews of the active pair, an entry to a vocabulary list and an entry to
the lessons. It starts the flashcards/hands-free modes and keeps free
practice. The path is still a live recommendation, not yet the
frozen, persistent and completable plan decided below.

## Decided (user, 2026-08-08 — mechanics settled)
- **Order: Review first** (warm-up on known material) → course
  lessons → grammar drills → Reinforce last
- **Frozen at generation**: generated at the first launch of the day; due
  items that come up later wait until tomorrow
- **Successful day = ALL the steps** of the path (celebration at the
  last one)
- **Path AND streak PER LANGUAGE**: each language has its path and its
  own flame 🔥 (the header shows the one of the current language)

## Proposed (user, 2026-08-08)
- Rename "Today's path" to "**Today's tasks**" (daily tasks) —
  a clearer label to answer "what do I do
  today?"

## Proposed — not yet vetted (Claude, build settings)
- Quotas: 2-5 steps/day, 1-2 grammar; new-word budget
  **settled 2026-08-21**: 5-10/day, adaptive per week (see
  [[vocab-flow]]); steps of 2-5 min; big day of due items →
  max ~20 words per Review step, the rest in a 2nd step or towards
  Free practice
- Yesterday disappears without guilt; a skipped step stays available
- Session summary with a "what's next" block (Continue the path)

## To decide 🔴
- (nothing structural — the numbers above are tuned at build time)

Links: [[course-home]] · [[vocab-flow]] · [[grammar-flow]]
