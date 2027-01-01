# Prepare a session (formerly Free practice)

**Status: 🟢 one screen since 30 December 2026** ([pond charter](../charte-etang.md),
PR 4). It replaces the three-choice sheet of 27 November and the general set-up.

## Delivered

- **Entries**: Today, by "Change" (opens on the due cards or the list that the
  large card shows; number and direction are the last ones prepared, while Today
  itself starts the stack size chosen in Me, 20 cards by default, both
  directions) or
  "Another activity" (opens on the last choices); a list, by "Set up session"
  (opens on that list and its pair, including outside the pairs of the header).
- **One screen, four choices**: what to study, mode, number of cards, direction,
  filled with the last choices (the first time: due cards, or else the list
  studied last; cards to turn, 20 cards and both directions).
  The choices are kept when a session starts, on the device only; the list is
  kept for its own two languages. When the last choice was the due cards and none
  is due, the list studied last replaces them.
- **What to study** opens a sheet: due cards of every list, words being learnt,
  then every list of the pair in two groups, "being studied" and "not studied
  yet", each with the preview of its words. The groups wait for a confirmed read
  of the study history; while it loads or after an error, the lists stay
  selectable without an invented status, with a retry of that read only.
- **Number of cards**: 10, 20, 50 or 100. The button shows the number that will
  really start: the number chosen, or the playable cards of this source, pair
  and direction when there are fewer. No card is repeated to reach the number.
  A concept playable in both directions counts as two cards.
- A count that is loading or failed is never a zero: the start stays closed
  while it loads, and a failure says so, with a retry.
  A choice without a card cannot start; a source that has become empty lets the
  user try again or go back, without an artificial summary.
- Loading checks again the ordered pair and the playable variants of the
  counter. A prompt or answer that is empty after normalisation gives no card; a
  playable secondary variant can provide the main word and its audio. Due cards
  remain the only ones eligible when the source is "due cards".
- Any list can be studied, the starter ones and those not studied yet included:
  Discover never blocks it (user decision, 2026-09-12).
- Today and this screen read the counts only while they are on screen: coming
  back opens a new read, unknown until confirmed.
- The button of a list starts at once, without this screen: the words to study
  (all of them once each is known), both ways, in the last mode used, and never
  the same card twice (LIST-18,
  31 December 2026). Hands-free, in the menu of the list, starts at once too and
  still repeats a short list up to 10 cards.
- The filter dedicated to difficult words is still to deliver.

# History: the sheet and the general set-up, until 30 December 2026

## Decided (user)
- v1: language first, then lists split into "being studied" /
  "not studied yet", preview eye (2026-07, delivered) —
  these gains are kept

## Scope of the sheet
- The pair is the one chosen in the plateau header, shown in the sheet.
- Three choices: **What → Direction → Mode**, then the quiz starts directly.
- The sources use existing capabilities: due cards, words being
  learnt or a personal/imported list of the active pair. The filter
  dedicated to difficult words is still to deliver; it is not treated as words
  that have merely been started.
  The direct list choice uses copies with origin `user`, which include
  personal creations and imports. Automatic `starter` copies and
  other catalogue origins are not offered as direct lists;
  their cards stay available through the matching review sources.
- The word preview and the studied/unstudied list groups are kept.
  The groups wait for a confirmed read of the study history. While
  it loads or after an error, the lists stay selectable without an invented
  study status, with a local retry of that read only. The preview
  controls also announce the name of their list in the three V0 locales.
- The short session uses the stack size chosen in Me (20 cards by default); the button
  shows this cap, reduced to the number of playable cards of the selected source,
  pair and direction when that is lower. A choice without a
  card cannot start the quiz; a pool that has become empty lets the user try again
  or go back, without an artificial summary.
  Loading revalidates the ordered pair and the same playable variants as
  the counter. A prompt or answer that is empty after normalisation does not provide
  a card, even if its row already existed in SQLite. A playable secondary
  variant can provide the main word and its audio. A pair change
  between selection and loading leaves a recoverable empty state.
  An announced card is dealt only once: filling uses
  the other available direction or the list's already scheduled cards, without
  repeating a card to reach the cap. Due cards remain the only ones
  eligible when the chosen source is "due cards".
  There is no fourth quantity picker in the sheet.
  The start label shows **cards**: a concept playable in
  both directions announces and starts two cards, in the three V0 locales.
- The initial choices are due cards, both directions and flashcards. Remembering
  the last choices and a quantity setting are not delivered.
- Unstudied list → immediate start possible; Discover can be
  offered as the first course step, but never blocks free
  practice (user decision, 2026-09-12)

## Decided (user, 2026-08-21)
- **Bottom sheet confirmed** — the playground mockup (3 choices: what,
  direction, mode, then "Start") is validated as it is, no full
  screen

## Decided (user, 2026-11-27)
- After comparing the two mockups, the user keeps **2/2**, the
  sheet planned in August. The full configurator stays available for
  lesson flows and the existing entries; free practice on the
  plateau uses the three-choice sheet.
- From a list detail, the "Set up session" action opens the
  existing full configurator with that list and its pair, including
  outside the three pairs highlighted in the header. Direction, mode and quantity
  stay adjustable there; the Cards/Hands-free shortcuts and going back to the
  detail keep their roles.
  The configurator also keeps the study history as unknown during
  loading/error, without classing lists as "not studied yet". They
  stay selectable and a local retry reloads only that
  history. The groups only appear after confirmation. Its read
  stops when the List accordion is closed or the route is covered, then resumes
  on reopening. Plateau and sheet share their two-direction counter.
  The plateau and the path observe this counter only if their route and
  the shell's are visible. When the last visible consumer leaves,
  the SQLite subscription and its timer stop; coming back opens a new
  read, unknown until confirmed. Two visible surfaces always share
  the same query.

## To decide 🔴
- (nothing — bottom sheet settled; the pill entry under the course
  remains the tested form)

Links: [[navigation]] · [[quiz-canvas]] · [[vocab-flow]]
