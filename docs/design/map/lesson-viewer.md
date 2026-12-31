# Lesson viewer (grammar)

**Status: 🟢 principles + content model decided · 🟠 details proposed · templates/tone 🔴** ·
companion: `../../grammar-lessons-redesign.md`

## Decided (user, 2026-07-22)
- A lesson spans several screens, never a block of text
- Alternate explanation → example(s) → explanation…
- Free manual navigation (forward/back)
- Not too long
- Coloured words to highlight what matters
- Multi-voice TTS reading: one voice for the rule, another for the
  examples, several if needed (dialogues)

## Decided (user, 2026-08-09) — content model
- The lesson TEXT is authored and FROZEN (seed content, through the
  content pipeline) — no dynamic generation of the course itself
- Lesson EXAMPLES and exercise sentences draw on the
  vocabulary the user already KNOWS: sentence templates
  authored per rule, slots filled by the engine with known vocab
  (no LLM at runtime) — the learner sees how to apply what
  they have just learnt
- Composed sentences remain subject to the style rule: each
  sentence must be usable when travelling / in real conversation

## Proposed — not yet vetted (Claude)
- 3-6 pages for a small rule (6-10 before the groups), ≤2-3 sentences/page
  *(nuance 2026-08-21: can go up to ~6 full pages when the rule
  covers several persons/forms — see pacing below)*
- Highlight markup `[[clay]]` / `((teal))`, pure Dart parser
- Page types: explanation, example (audio per line), quick-check
  (ungraded MCQ every 3-4 pages), dialogue (2 voices, coloured bubbles)
- Voice role registry → ElevenLabs per language; system TTS on free
- Pagination dots + resume where you stopped; free rereading
  from the group sheet

## Decided (user, 2026-08-21) — navigation and content pacing
- **Real swipe** in addition to the tap zones (horizontal gesture, distance
  threshold) — not only tap zones
- **Page-turn visual effect** on each change (the leaving page
  rotates/slides slightly, the arriving one enters mirrored) —
  not an instant cut. Implemented in the playground (`rotateY` +
  fade, respects `prefers-reduced-motion`)
- **Example on the SAME page as the explanation**, as much as possible —
  no more "explanation only" pages followed by "example only" pages
  one after the other: each page teaches AND shows in context
- **Quick-checks keep their own page** (the only exception to the
  merge above — a test, even an informal one, deserves its own time)
- **User feedback on the first draft**: the "The present tense" lesson
  explained "I" then jumped straight to the exercise without covering
  "you"/"he" — pace too fast, paradigm incomplete before
  testing. Fixed: the lesson now covers yo/tú/él BEFORE the
  quick-check (which tests tú, not only yo), + a page dedicated to
  frequent irregular verbs (ir), + a dialogue that reuses everything —
  6 pages instead of 5, each denser but complete

## Decided (user, 2026-09-11) — contextual deepening
- The lesson remains a reading surface; it does not use a stack of
  cards. An example, a word or a rule can be clickable to open a
  **contextual popup card** (detail, variant, translation, explanation,
  audio) above the page.
- Closing the popup restores the exact reading position. The component
  offers an explicit close, Escape and focus returning to the trigger;
  it is not used to stack new destinations.
- Scrolling remains possible when it protects readability, notably with an
  enlarged text size, but must be announced visually. See
  [[interaction-language]].

## V0 foundation implemented (2026-09-12)

- The reader route is opened from an unlocked rule and keeps
  reading separate from the exercises.
- A mastered rule keeps the same access to the reader and its examples.
  Its mastery badge does not hide the lesson; the practice controls
  stay in the dedicated flow and back restores the real entry point.
- Examples open a context popup with an explicit close; the
  page stays in place underneath.
- The example's title, its translation, its possible details and Close
  share a signalled scrolling surface when the popup lacks room.
  The KO→FR flow with doubled text stays readable at 568 × 320 and 320 × 568;
  closing restores the reading position.
- The reader uses the existing explanations/examples until a U7 unit
  has added its reviewed `lesson_pages`. Its scroll chevron appears if
  the text really continues below the visible area.
- In compact format, the title and pagination share the page's
  scrolling: they can no longer shrink its reading area to zero. The horizontal
  gesture and the manual controls stay usable in the shell,
  at 568 × 320 and doubled text, with a scroll signal before any gesture.

## On the pond (31 December 2026)

[Pond charter](../charte-etang.md), PR 6. It replaces two points of the
foundation above: the title is now in the sheet of each part, and an example
opens in a sheet from the bottom instead of a dialog. New: the part being read
("Part 2 of 6"), and the **summary** (forms, whole rule, examples), one touch
away from every part. With reduced motion, a page changes at once.

### Field research (2026-08-21)
Two references used to recalibrate the pacing:
- **Talk To Me In Korean** — an almost systematic structure: explain
  the point with the WHY (not just the rule) → examples in
  context → conjugation across forms/persons → irregulars
  last. Confirms: show the full paradigm before moving on
  to the exercise, not just one case.
  [TTMIK review](https://www.alllanguageresources.com/talk-to-me-in-korean/)
- **PACE model** (ACTFL, inductive grammar teaching) — the
  MEANING in context before the isolated FORM. Confirms: example on the
  same page as the explanation, never the bare rule first.
  [PACE Model](https://wlclassroom.com/2017/04/08/pace-model/)

## Decided (2026-12-04) — V1 template and fixed quick-check
- Fixed V1 exercises = the lesson's `check` pages: a localised question,
  2 or more choices in the studied language, the correct answer and an
  explanation shown after any choice. Ungraded, nothing
  is recorded; the learner can try again.
- Template: 5-6 pages, explanation + real example on the same page,
  full paradigm before the first check, 2 checks per lesson, the
  last of which closes the lesson. The pages replace the explanation in the
  reader: they cover everything, exceptions included.
- Pilots: topic particle 은/는 (base fr, en), le/la/l' (base en,
  ko), a/an (base fr, ko). Contract: `seed-content-authoring.md`.

## To decide 🔴
- **Lesson templates**: V1 template settled on 2026-12-04 (see
  above); still open are the template per rule type beyond A1 and
  the place of the dialogue
- Exact frequency of quick-checks; place of the dialogue in a small
  lesson vs in the Mix

Links: [[grammar-flow]] · [[grammar-drills]] · [[multi-language]] · [[interaction-language]]
