# V0 — daily learning loop

> **Delivery scope superseded on 28 November 2026.** The current first release
> is the [fully offline V1](release-roadmap.md), with FSRS but without AI, TTS,
> STT, adaptive exercises, social, subscriptions or accounts. This document
> retains the broader historical learning-loop target and its implementation
> evidence; it is no longer the first release's definition of done.

**Status:** target V0; the visual/interaction slice is delivered, the complete
learning loop is not.
**Last updated:** 2026-11-27

## Implementation status — 29 September 2026

The V3 slice now provides real entry points for splash/auth, Today
(which replaced the plateau and the daily trail on 30 December), prerequisite
list, session setup, flashcards/mains-free and summary.
It deliberately does **not** yet fulfil this document's definition of done:

| Requirement | Current state |
| --- | --- |
| Free practice from a personal/imported list | **Delivered** |
| 80 % weighted / 70 % per-list lesson gate | **Delivered** |
| Pair selection FR→KO, EN→KO, KO→FR | **Delivered** |
| Discovery batch and ungraded echo | **Not delivered** |
| Authored first lesson + contextual example popup | **Partly delivered** — reader exists, reviewed V0 content and popup flow remain incomplete |
| Daily plan frozen/persisted per pair, completion and streak | **Not delivered** — current trail is a live recommendation |
| FR/EN/KO copy on every V3 surface | **Not delivered** |
| Physical-device validation of all three pairs and sync | **Not delivered** |

Use [PROJECT_STATUS.md](../PROJECT_STATUS.md) and
[V3 — Card trail](design/v3-card-trail.md) for the current code
status. The rest of this document remains the product target, not a claim of
delivery.

## Outcome

A new learner can open the app, understand their next action, meet a small
amount of useful language, practise only material they have already met, and
see that their progress was saved. This must work with device language and
teaching copy in French, English, and Korean.

The V0 does **not** include friendships or subscriptions. They must not appear
as incomplete primary actions in the daily loop.

## V0 language matrix

| Base (explanations/UI) | Target (learned language) | Role |
|---|---|---|
| French | Korean | Primary learner path |
| English | Korean | Multi-language proof path |
| Korean | French | First beta-validation path |

The existing N-language seed model remains general. This matrix limits what we
present and support in V0; it does not restrict future pairs.

## Evidence from the current repository

| Area | Current state | V0 implication |
|---|---|---|
| App locales | FR, EN and KO are registered; active V3 entry/path copy is translated | Localised UI foundation exists; every new key must be added to all three. |
| Pair model and seeding | Ordered base/target pairs; seed layers compose by language | The three V0 paths do not require a pair-specific data model. |
| Starter vocab | 111 aligned concepts in each of FR/EN/KO | Enough material for a focused first loop. |
| `starter-greetings` | 18 concepts, with examples present in all six language layers | Example backfill is integrated; native/teacher review remains pending before beta use. |
| Notes | KO: 111 entries with FR/EN notes; FR/EN: none | Helpful for learning Korean; Korean-base French needs Korean teaching copy. |
| Grammar | FR: 4 rules; EN: 4; KO: 5; French A1 rule cards also contain Korean teaching text | The Korean French-rule cards are integrated but still require teacher review for Korean → French. |
| Lesson viewer texts | No authored `lesson_pages`; legacy explanations/examples can be read | First unit still needs an authored, reviewed compact lesson. |

## Learner flow and acceptance conditions

```text
Home / Chemin du jour
  → Discover a small new batch
  → Lesson and tappable examples
  → light, ungraded echo practice
  → due flashcard review
  → calm result and persisted progress
```

For the first unit, each condition below must hold in the three V0 pairs:

1. The header shows the complete ordered pair, not merely the target language.
2. Home offers one obvious primary action. It names the next step and its
   amount (for example, a small discovery batch or the number of due reviews).
3. Lesson navigation uses the **dive-in** transition. An example can open a
   contextual popup; it does not navigate to a generic card screen.
4. The guided daily path may introduce an item before practising it, with an
   encouraging, ungraded first-contact step. This is a recommendation of the
   guided path, never a global lock: free vocabulary practice can start a quiz
   from any user or imported list immediately.
5. Flashcard stacks are reserved for the review session. Feedback makes the
   next action clear.
6. Scroll is avoided where possible; when necessary, an explicit visual cue
   reveals that more content is below.
7. Completion updates local progress and remains correct after an app restart
   and an offline-to-online sync.
8. Every displayed instruction, empty/error state and teaching explanation is
   available in the learner's base language; no English fallback for KO → FR.

## Implementation sequence

### 1. Make the loop selectable

- Establish the V0 language matrix in the language-pair picker and hide or
  label out-of-scope paths appropriately.
- Build the daily-path shell from existing due-review and list data, with
  deep-links into the current session flow.
- Verify the active pair is passed through every step and persisted.

### 2. Make discovery useful, without locking free practice

- Implement the discovery batch and its light echo practice for learners who
  follow the daily path.
- Preserve direct quiz access from every list, including user-created and
  imported lists. A learner must not need a curriculum, a lesson or a daily
  plan to study vocabulary.
- Use the `starter-greetings` unit as the first real data set only after its
  content work is complete.

### 3. Make the lesson legible

- Add the smallest reusable lesson data shape and viewer path.
- Implement tappable examples with contextual popups.
- Apply the documented interaction language: dive-in for normal navigation,
  stacked cards exclusively for review.

### 4. Close and test the loop

- Add the completion/bilan state and progress refresh.
- Test each V0 pair on-device: fresh profile, interrupted session, offline
  session, restart, then sync.
- Add focused widget/integration coverage for the gate, pair propagation and
  progress persistence.

## Content work for the first vertical slice

The first learning unit is a reviewable content deliverable, not an ad-hoc
translation during UI development:

1. Complete practical examples for all 18 `starter-greetings` concepts in
   the FR/EN/KO layers.
2. Author a short "greeting and introducing yourself" lesson in FR, EN and
   KO, including the Korean-base French version of its explanation.
3. Add a small, ungraded echo exercise set and a compact graded review set.
4. Get the teacher's review of accuracy, register, instructions and sequence.
5. Run the seed validity and grammar-module tests before it lands.

## Human validation needed later

No technical preparation is needed from the project owner now. Before a unit
is exposed to pupils, the teacher should review one concise diff/checklist:

- Is the French appropriate for the intended learner level and classroom
  context?
- Are the Korean instructions natural, respectful and unambiguous?
- Are examples useful in real life rather than mechanically illustrative?
- Does the order make sense for a beginner who has not seen the next concept?

That review is a release gate for teaching content, not a request for her to
test unfinished screens.

## Definition of done for the V0 slice

The slice is done when a Korean-speaking learner can complete the introductory
French unit on a physical device with a Korean interface and resume it after a
restart; the same loop must be demonstrably usable for FR → KO and EN → KO.
Separately, a learner must be able to create or import a vocabulary list and
launch a quiz immediately, without entering the daily path.
