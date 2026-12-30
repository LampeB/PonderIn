# Course (formerly "Study"): language page + A1→C2 course

> **Tab renamed 2026-08-13**: "Study" → **"Course"** —
> Vocabulary and Lessons are also used to study, so the name did not set
> this tab apart; "Course" matches what it shows (a route with
> nodes + today's path + position). See [[navigation]].

**Status: 🟢 model decided · 🟠 details proposed**

> **30 December 2026, pond charter PR 4.** `V3HomeScreen` is replaced by
> **Today** (`TodayScreen`, see the [pond charter](../charte-etang.md)). The
> route is the **Path** tab (PR 5, same day): one lily pad per lesson, not one
> node per group, and no separate Lessons tab.

## V3 implementation — 2026-09-29

From 29 September to 30 December the home screen was `V3HomeScreen`, routed directly from `/home`:
active pair, today's activity, course entry, metrics and entries to the
lists/free activities. It did not render the full route of
nodes/clusters nor the per-level teaching counters defined below.
The items decided further down remain the product direction, not a description of
the delivered screen.

## Decided (user, 2026-08-06)
- The home screen shows the current language (the last one studied if several)
- Progress overview card at the top
- A1→C2 course: expandable level cards, progress x/20 lessons
- Expanded card = scrollable list of lessons, windowed around the
  current one (e.g. at the 7th: 5-6-7-8-9, 5 and 6 ticked)
- Starting a higher level requires passing a test proving
  mastery of the previous levels
- (2026-08-07) The home screen carries a "Today's path" card that OPENS
  the dedicated screen S18 — the day no longer lives in an overview card
- (2026-08-07) The "Study" tab is wired to the quizzes and the
  grammar lessons — new screen needed (the current setup is too
  cluttered); 🟠 assumed: this tab IS the home screen and carries path +
  progress + course

## Decided (user, 2026-08-13) — levels "Level 1-6", no more CEFR on screen
- Levels are shown as "Level 1 … Level 6" — NEVER A1-C2:
  CEFR labels sound like a certification commitment
  (legal/marketing risk, feedback from a ko-fr teacher)
- CEFR remains the INTERNAL TARGET (content tags, teaching
  goals, tests) — mapping Level N ↔ A1…C2 in the data,
  invisible to the user
- Optional **Level 0** per language: learning the script before
  vocabulary (Korean: hangul; later Japanese, etc.) — absent
  for Latin-alphabet languages

## Decided (user, 2026-08-13) — the course is a ROUTE with nodes
- The course looks like a real PATH: a route where each
  node is a cluster — revises the "cards" decision of 2026-08-08
  ("cosy" visual environment, you see where you are at a glance)
- States of a node: **?** in a circle (not known yet) · **open
  book** (being studied) · **✓** (validated)
- Click on a node → it EXPANDS (or opens a bottom sheet) and
  shows its content — the lessons of the cluster
- (2026-08-13) The CURRENT node shows a numeric summary directly
  on the route: "X/5 lessons · Y/2 lists mastered" — not
  just a silent ✓/📖/? state; the same summary at the top of the cluster
  sheet (consistency between the two views)
- Absorbs Q7 (resolved: node = cluster); Q5 becomes "in-place
  expansion vs bottom sheet" (to decide)

## Decided (user, 2026-08-09) — the path is a sequence of CLUSTERS
- Each course step = a MIXED cluster of ~5 related lessons
  (vocab lists + rules that build on them), free order
  inside, validated by the Mix → next cluster
- See [[grammar-flow]] for the full mechanics

## Validated (user, 2026-08-08 — wireframe accepted as a base)
- Structure of the Study screen: header (language chip · streak · avatar)
  → Today's path card (dots, next step, Continue chip,
  chevron) → progress card (CEFR position + bar) → course as
  level cards (no Duolingo trail — Q1 settled: cards)
  *(revised 2026-08-13: the course becomes a ROUTE with nodes again)*
- Weekly summary slides in above on Sundays

## Decided (user, 2026-08-13, feedback: "bland and messy") — screen redesign
- Today's path becomes a REAL hero card again (dark, icons of the
  4 steps of the day, built-in CTA) instead of a teaser card identical
  to the others — it is the main thing to do today, it
  must stand out
- The "Progress" card (CEFR + bar) becomes a thin line again
  under the hero rather than a full card — the information stays (decided
  2026-08-08), the presentation gets lighter
- The Weekly summary card becomes a thin banner again, visible only
  on Sundays (already decided 2026-07-22: "slides in above on
  Sundays" — not respected in the first draft of the playground, fixed)
- Free practice goes back down to a simple pill, minor visual weight
- Implemented in the playground — to validate by clicking

## Proposed — not yet vetted (Claude)
- Streak (flame) in the header — the v1 dark hero card dies
  *(nuance 2026-08-13: the dark hero card comes back, but ONLY
  for today's path in the page body — not as a full-width home
  card as in v1; the flame also stays in the header)*
- Language picker = flag chip + autonym in the header
- Nodes of 3 types: Vocabulary · Grammar (rule) · Mix
- Partly filled levels allowed ("13 lessons available")
- A "lesson" only counts learning moments (never
  FSRS reviews)

## Decided (user, 2026-08-21) — node = IN-PLACE expansion (settles former Q5)
- Tapping a Course node unfolds it IN PLACE in the route (accordion,
  only one node open at a time) — never a navigation to another
  screen. The unfolded "Everyday life" node shows the full sheet
  (lessons + Mix); the other nodes show a short summary +
  an action when relevant (reread, take the test…)
- The FULL-SCREEN sheet (S9 → Lessons tab) stays separate and
  unchanged: the Course keeps the flow in the route, the Lessons tab
  remains the "textbook" that can be browsed in depth — two entries,
  two uses, not a regression of one towards the other
- Implemented in the playground (accordion route)

## Decided (user, 2026-08-21) — no more CEFR shown, counters instead
- The position line under today's path NEVER shows a
  CEFR-style percentage (already settled: "Level 1-6", never A1-C2)
  — replaced by TWO numeric counters x/goal:
  **lessons done** (x/20, the figure already decided for the course) and
  **nodes (clusters) passed** (x/4 per level)
- The Course shown is ALWAYS that of the language currently
  selected in the header (consistent with the language picker of
  2026-08-13) — never a composite course mixing all languages
- Implemented in the playground (posline with two counters)

## To decide 🔴
- Visibility of the skip test on a locked level (Q6)

Links: [[daily-chain]] · [[level-test]] · [[grammar-flow]] · [[vocab-flow]]
