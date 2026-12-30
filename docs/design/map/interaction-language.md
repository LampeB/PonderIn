# Interaction language — dive, review, go deeper

**Status: 🟢 decided (user, 2026-09-11)** · cross-cutting rule for
navigation, lessons and quizzes.

> **Implementation state (2026-11-27).** The V3 slice applies the stack/flip/
> swipe to flashcards and uses `DiveInPage` for the grammar reader (the daily
> path used it until its removal, 30 December 2026). The rule is not generalised
> yet: some V3 routes still open normally. Today signals scrolling,
> decorative stacks outside the quiz are removed and the verdict can scroll
> with enlarged text. See
> [`../v3-card-trail.md`](../v3-card-trail.md).

This document defines the metaphor to use depending on the intent of the action.
It avoids using the card as generic decoration: a card only
represents a physical stack when flashcards are really being reviewed.

## Decided (user, 2026-09-11)

### 1. Opening a screen = diving into the element

- For everyday navigation — opening a list, a level, a sheet,
  the settings, a quiz setup or another destination — the transition
  gives the impression of **diving into the touched element**.
- The source element expands and becomes the destination screen; going back
  makes the reverse movement towards the real source.
- These destinations are not stacked or tilted cards. Their
  layout stays a normal app surface, suited to the content.
- The transition serves to establish spatial continuity, not to delay the action:
  it must stay brief, interruptible, and be replaced by a simple fade
  if `prefers-reduced-motion` is active.

**V0/V3 foundation.** `DiveInPage` turns this principle into a short,
reversible Flutter transition; it accepts an approximate origin point and
respects reduced motion. The first migration was the opening of
Today's path, removed since; the grammar reader uses it. The other routes
will be migrated with their flows, not by a blind global change.

### 2. Reviewing a quiz = popping flashcards

- The stack of slightly tilted cards is reserved for **vocabulary quizzes and
  reviews**, where it literally represents the flashcards to work through.
- Only one card is active; the edges of the next ones make visible what
  is left. After an answer, the card leaves the stack then the next one
  becomes active.
- This metaphor does not extend to setup, lists, the course,
  settings or session-opening screens.

### 3. Going deeper into a lesson example = opening a contextual card

- A lesson is a reading surface, not a stack. An example, a word or
  a rule can however be clickable.
- This action opens a **contextual popup card** that brings the extra
  information without losing the position in the lesson: detail of
  the example, variant, translation, explanation or audio.
- On closing, the lesson reappears at exactly the same point. The popup has an
  explicit close button, closes with Escape, gives focus back to the trigger
  and must not contain a navigation stack.

### 4. Scrolling = rare but always announced

- Scrolling is reduced as much as possible, without being forbidden. It is allowed
  when it keeps content readable and avoids splitting it artificially
  (long lesson, list, settings, rich detail).
- When a surface is scrollable, this state must be noticeable without trying:
  content that continues under the edge, a downward chevron, or a short label
  depending on the context. A cut edge alone must not hide a primary action.
- Short content and quiz steps stay fully visible
  as much as possible. An enlarged system text size must be able to
  introduce scrolling rather than cut or shrink the text.

## Decision shortcut

| User intent | Visual treatment |
| --- | --- |
| Go to a destination | dive / zoom from the touched element |
| Answer a series of words | stack of flashcards to pop |
| Read more about a lesson element | contextual popup card |
| Read really long content | visible, signalled scrolling |

Links: [[navigation]] · [[quiz-canvas]] · [[lesson-viewer]] ·
[[free-practice]]
