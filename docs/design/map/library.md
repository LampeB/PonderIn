# Vocabulary & Lessons tabs (formerly Grammar)

> **30 December 2026, pond charter PR 5.** The Lessons tab is replaced by the
> **Path** (see the [pond charter](../charte-etang.md)).

> **31 December 2026, pond charter PR 9.** The lists screen and the list detail
> follow the [pond charter](../charte-etang.md): the current list is a large card,
> the others are rows, and renaming, deleting and ordering are in the list.

**Status: 🟢 two separate tabs decided · 🟠 details**

## Decided (user, 2026-08-06/07)
- Users create VOCABULARY lists, never grammar lists
  (built-in curriculum, read-only)
- (2026-08-07) TWO separate TABS — the merged "Library" is
  dropped: **Vocabulary** = see the lists + CRUD; **Grammar**
  = read the lessons

## Proposed — not yet vetted (Claude)
- Vocabulary: v1 My lists kept (cards, detail, add a word) +
  Families index (M8) hosted here
- Grammar: "textbook" — group cards x/5 + Mix +
  prerequisite bars when locked; group detail: rule rows
  ●●●, "Reread the lesson", "Practise now"
- Persistent per-pair filter chips at the top of both tabs

## Also decided (validated 2026-08-07)
- Families under Vocabulary; the Grammar tab can start a drill
  from a sheet ("Practise now")

## Proposed — not yet vetted (Claude, 2026-08-13) — Vocabulary overview
- List cards (not flat rows): colour dot, tag
  **COURSE** vs **PERSONAL** (tells curriculum lists apart from
  lists created by the user — consistent with the decision of
  2026-08-06 "personal lists do not count in x/20"), word
  count, "X to review" badge (draws on FSRS due items — brings
  the list to life beyond the static %), mastery % + mini-bar
- Sort (pill "⇅ Recent/Mastery/A→Z", cycles on tap) — answers the
  historical proposal "persistent per-pair filter chips"
  (implemented here for the pair; sorting is an addition)
- **Word families**: treatment resolved — a separate card, a warm
  gradient distinct from the list cards, 🌳 glyph — visually not one
  more list (answers the historical 🔴 "visual treatment of the
  Families entry")
- Implemented in the playground — to validate by clicking

## Decided (user, 2026-08-13) — visible CRUD on lists
> Since 31 December 2026 (PR 9), renaming and deleting are in the list itself,
> behind "Edit", with "Add a word" above its words; no longer on each card.

- CRUD buttons explicitly requested: each card + the header of the
  list detail (S8) carries a "⋯" button opening Rename /
  Add words / Delete; "+ New list" really creates
  a list (no longer a mere stub)
- Design consequence (Claude, to validate): CRUD is active
  ONLY on **PERSONAL** lists — **COURSE** lists are
  curriculum content (like grammar), so read-only;
  their "⋯" button shows "managed by the level, not editable here"
  instead of the actions. Consistent with the COURSE/PERSONAL distinction
  set the same day in the overview.
- Implemented and working in the playground (rename, add/
  remove a word, delete a personal list, create a list)

## To decide 🔴
- (nothing — overview proposal + course/personal CRUD awaiting
  validation)

Links: [[navigation]] · [[grammar-flow]] · [[word-families]] · [[vocab-flow]]
