# App map — tracking product decisions

Open the repository root as an Obsidian vault, or read these notes on GitHub.
Each area has one note that separates **what is decided** (by
Thomas, with the date), **what is proposed but not yet vetted** (by
Claude), and **what is still open**.

**Upkeep rule:** every decision made in a session (or every new
choice proposed in the active specifications) must update
the matching note AND its status in the table below — otherwise the
map lies.

> **Important — decision ≠ delivery.** This map tracks product decisions and
> questions; it does not certify the state of the code. For the scope
> actually delivered, start with `../../PROJECT_STATUS.md` then
> `../v3-card-trail.md`.

Legend: 🟢 decided (user) · 🟠 proposed — to vet (Claude) ·
🔴 open (nobody has decided) · ⚪ established (v1, unchanged)

## Structure

| Area | Note | Status | Still to decide |
|---|---|---|---|
| Navigation & tabs | [[navigation]] | 🟢 | full model decided/validated 2026-08-07 |
| Course (formerly Study): structure validated | [[course-home]] | 🟢 | only Q6 remains (skip test on a locked level) — node = in-place expansion, counters without CEFR: decided 2026-08-21 |
| Today (home screen) | [Pond charter](../charte-etang.md) | 🟢 | — (delivered 30 December 2026, PR 4; it replaces the plateau and the Today's path screen, S18) |
| Preload gate | [[preload-gate]] | 🟢 | (mocked up 2026-08-21) retry after a failed preparation delivered (V1-24, OFF-09); remaining: offline design |
| Today's path (mechanics) | [[daily-chain]] | 🟢 | Today shows a live recommendation; the plan frozen each day was never built |
| Onboarding | [[onboarding]] | 🟢 | first launch screen delivered (1 January 2027); pace and placement stay 🟠 |

## Learn

| Area | Note | Status | Still to decide |
|---|---|---|---|
| Vocabulary flow (intro + gate) | [[vocab-flow]] | 🟢🟠 | echo, batch size — adaptive daily budget of 5-10 words/day decided 2026-08-21 |
| Lessons flow (clusters) — formerly grammar | [[grammar-flow]] | 🟢 | (complete — Mix recipe validated 2026-08-13: ≥ 4 lessons, quiz ≥ 20 q, no pure vocab) |
| Level 0 (script — hangul) | [[niveau-0]] | 🟢 | (jamo structure validated 2026-08-13) |
| Lesson viewer | [[lesson-viewer]] | 🟢🟠 | **templates/tone 🔴** — swipe + page effect + example on the same page as the lesson decided 2026-08-21 (pacing recalibrated, TTMIK/PACE) |
| Exercises (drills) — formerly grammar | [[grammar-drills]] | 🟢 | (complete — Mix recipe validated, fine defaults set 2026-08-13) |
| Level test / placement | [[level-test]] | 🟢🟠 | placement semantics, threshold |

## Review

| Area | Note | Status | Still to decide |
|---|---|---|---|
| Quiz canvas, voice, cloze, leeches | [[quiz-canvas]] | ⚪🟠 | flashcard/written confirmed 2026-08-21; cloze/voice/leeches never mocked up |
| Prepare a session (formerly Free practice) | [[free-practice]] | 🟢 | one screen since 30 December 2026, instead of the three-choice sheet; filter for difficult words still to deliver |

## Content & tracking

| Area | Note | Status | Still to decide |
|---|---|---|---|
| Lists tab (formerly Vocabulary), and the Lessons tab replaced by the Path (pond charter PR 5) | [[library]] | 🟢🟠 | Families entry (visual) |
| Word families | [[word-families]] | 🟢🟠 | screen design, free vs premium |
| Progress & weekly summary; the Pond in place of the Progress tab (pond charter PR 10), My sessions in place of the statistics (PR 11) | [[progress-tracking]] | 🟢🟠 | exact level breakdown — multi-series points/lines curve (never bars) decided 2026-08-21, no CEFR % shown any more |
| Challenges | [[challenges]] | 🟢🟠 | scope after the M9 audit |
| Content pipeline (generation) | [[content-pipeline]] | 🟢🟠 | lesson slot (P3), native review |

## System

| Area | Note | Status | Still to decide |
|---|---|---|---|
| Visual charter (pond): colours, type, ripples, screens | [Pond charter](../charte-etang.md) | 🟢 | delivered in 13 PRs from 29 December 2026; its open points are listed per PR |
| Interaction language (dive, flashcards, popups, scroll) | [[interaction-language]] | 🟢 | partial V3 slice; generalisation and gaps documented in the note |
| Multi-language (cross-cutting rules) | [[multi-language]] | 🟢 | — |
| App name | [PonderIn working name](../../decisions/2026-12-13-ponderin-name-and-ids.md) | 🟢 | trademark, domain and store availability before external release |
| Me: figures, My sessions, learning and display settings (pond charter PR 11) | [Navigation](navigation.md) | 🟢 | sign-out comes back with accounts (V2); the place of the subscription is to decide in V3 |

Active sources: `../charte-etang.md` · `../v3-card-trail.md` ·
`../../v0-daily-loop-plan.md` · `../../grammar-lessons-redesign.md` ·
`../../content-roadmap.md` · `../../PROJECT_STATUS.md`.
