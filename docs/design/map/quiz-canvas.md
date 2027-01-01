# Quiz canvas, voice, cloze & difficult words

**Status: ⚪ canvas established (v1) · 🟠 additions proposed** ·
memory: `VoiceTurnMachine` / `AudioDirector` / `SttRace` — every voice
change goes through these seams.

## Decided (user)
- The v1 canvas (progress bar, big word, waveform, modes
  Voice/Hands-free/Written/Cards) works — kept
- Features kept (2026-07-22): cloze (#3) and leeches (#4)
- (2026-08-08) Cards mode: after the flip, **swipe right/left** =
  "I knew it / I didn't know it", persisted in FSRS (good/again) —
  cards are no longer an SRS dead end (before: nothing was graded)

## Proposed — not yet vetted (Claude)
- Cloze card layout: gapped sentence (chip or typing) on the same canvas
- "Family" chip on the answer reveal (entry to [[word-families]])
- Teal theming of the Review surfaces (vs clay for Learn)
- Leeches: lapses ≥3 or accuracy <50 % over 10 → "Difficult
  words" source + Reinforce steps
- Session summary: "what's next" block towards the path

## Confirmed (user, 2026-08-21)
- What IS mocked up (flashcard with flip + swipe, written) is good as
  it is — no change requested when going over the screen again

## Decided (user, 2026-09-11) — the stack is a review metaphor
- Vocabulary quizzes and reviews are the **only** context that uses
  a stack of slightly tilted flashcards: the cards visible behind
  show the work left, then the active card is popped after the
  answer.
- The stack does not spread to the setup, mode selection or
  navigation screens leading to the quiz; those follow the dive transition defined
  in [[interaction-language]].

## On the pond (31 December 2026)

[Pond charter](../charte-etang.md), PR 7: the cards and the written quiz share
one stack, and a checked written answer shows its verdict on the card itself.
The summary lists the words to study, then the known ones, and opens Dive on the
missed words (PR 12, 1 January 2027; a normal session before). The "what's next" block proposed above is not built. PR 8:
the voice and hands-free modes leave the waveform canvas for one card and a
large microphone, and for one word with a very large Pause button.

## To decide 🔴
- Cloze, voice mode and leeches were never really mocked up
  (only flashcard/written are) — the exact cloze layout; where
  sentences come from before lessons exist; the leech
  definition (thresholds) to validate

Links: [[daily-chain]] · [[free-practice]] · [[grammar-drills]] · [[interaction-language]]
