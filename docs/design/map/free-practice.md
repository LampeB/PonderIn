# Free practice (entry in Course)

**Status: 🟢 sheet confirmed on 27 November 2026** ·
the entry lives on the Course plateau, in "Choose an activity".

## Decided (user)
- v1: language first, then lists split into "being studied" /
  "not studied yet", preview eye (2026-07, delivered) —
  these gains are kept

## Scope of the delivered sheet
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
- The short session uses the existing cap of 20 cards; the button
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
