# Progress: dashboard & weekly summary

> **Renamed 2026-08-21**: no CEFR shown anywhere in the app any more
> (consistent with "Level 1-6, never A1-C2", decided 2026-08-13) — the
> title and the decisions below that mention CEFR as a SCREEN
> LABEL are superseded; CEFR remains a possible internal use
> (data estimate), never shown to the user

> **31 December 2026, pond charter PR 10.** The Progress tab is replaced by the
> **Pond** (see the [pond charter](../charte-etang.md)): one leaf per word and
> per rule, the words under the name of their list since 1 January. Since PR 11, the same day, **My sessions**, opened from Me, replaces
> the Statistics screen: the history by day, the totals in one line, the chart of
> mastered words on a sheet, and the summary of each past session.

**Status: 🟢 features decided · 🟠 layouts proposed**

## Decided (user, 2026-07-22)
- Detailed dashboard: progress at several scales + levels
  A1/A2/B1… (CEFR estimate)
- Weekly summary kept (feature #6)
- (2026-08-06) the course anchors the notion of level — the CEFR estimate
  and the course position must tell the same story

## Proposed — not yet vetted (Claude)
- Dedicated Progress tab (replaces Stats under Profile) — tied to the
  navigation bet
- Order: pair chips → CEFR card (tappable breakdown) → scales
  Day/Week/Month/All → charts (reviews, accuracy, known words) →
  recent sessions → past summaries
- Weekly summary: celebratory full screen, screenshot-friendly, "big
  week" and "quiet week" variants, single CTA
- v1 CEFR thresholds by vocab size (A1≈500 … C1≈8000) + grammar weight;
  per-word CEFR tags in v2

## Decided (user, 2026-08-13) — richer history + new stats
- The dashboard must show a LONGER story: a timeline
  of the user's journey (key events — level started,
  cluster validated, streak reached, test passed…), not just
  the current snapshot
- New statistics requested: average time to master a
  vocab list · average time to master a lesson · time
  actively spent studying each day · number of active days per
  week · number of study sessions needed to validate a
  level
- Mocked up in the playground ("Your pace" card + "Your
  journey" card), sample numbers

## Code finding (2026-08-13) — what is already there vs what is missing
- **Good surprise**: the Notion ticket "Review-event log — capture
  every answer (foundational for stats)" (High, marked Todo) is
  actually ALREADY implemented — `review_events_table.dart` +
  `review_event_dao.dart` exist, with `responseTimeMs`,
  `correct`, `rating`, `createdAt` per answer. The Notion board is
  out of sync with the code on this point — to fix there as soon as
  possible.
- **Already computable**: time to master a LESSON (grammar_progress
  has `createdAt` + `masteredAt` per rule); time to master a
  LIST (variant_progress + review_events, once the "known
  word" rule is set); vocab active days (dates of `quiz_sessions`)
- **Really missing**: `review_events.mode` only covers
  flashcard/typing/voice/handsFree — no timestamped event for the
  lesson drills (Recognise/Build/Mix) nor for the time
  spent in the lesson viewer. So **active time/day**,
  **active days/week** and **sessions to validate a level** are
  only complete once session tracking is extended to the lessons side
  — probably by widening `mode` (or a sibling table) rather
  than by touching `quiz_sessions`. Ticket to create on the code side, separate
  from content.

## Decided (user, 2026-08-21) — multi-series curve, never a histogram
- The "this week" chart becomes a **points/lines curve**
  (SVG, light area under the main curve), not bars — allows
  several overlaid series to stay readable (e.g. words reviewed · lessons
  done) and a window LONGER than a week (7 d / 30 d toggle
  mocked up)
- Also replaces the CEFR % of the position card with the TWO counters
  of the Course (lessons x/20, nodes x/4 — see [[course-home]]); no more
  generic progress bar on this card
- Implemented in the playground ("Your curve" card)

## To decide 🔴
- How to merge the course position (curriculum) and a possible
  internal level estimate (data) if the latter stays useful behind
  the scenes; the exact content of the breakdown
- Exact content of the timeline (which events count as
  "key"?); depth of history shown

Links: [[navigation]] · [[course-home]] · [[level-test]]
