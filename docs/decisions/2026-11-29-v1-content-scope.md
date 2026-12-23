---
status: accepted
date: 2026-11-29
owners:
  - Thomas
supersedes: []
---

# V1 content scope: six directions, fixed exercises, Level 0 and cross-review

## Context

The content review of 29 November (layers `assets/seed/vocab/lang/*.json`,
rules `assets/seed/grammar/*/rules.json`, translations `assets/translations/`)
shows that the 111 A1 concepts exist in French, English and Korean, but that
no `lesson_page` is written, that 56 concepts have no example, that no entry
declares an answer variant, that the notes only cover the Korean layer and
that the four English rules have no Korean text. The code only offers FR→KO,
EN→KO and KO→FR (`guidedLearningPairs`). The Notion ticket "Frame the six
directions" announced six directions; the V1 plan kept three. Thomas settled
the open questions on 29 November.

## Decision

1. **Six V1 directions**: FR→KO, EN→KO, KO→FR, KO→EN, FR→EN and EN→FR. Each
   direction is an exit condition. Adding a direction between these three
   languages does not add a language.
2. **Drills (V1-01, exercises part)**: **fixed exercises written in
   advance**, with answer keys and declared variants, embedded. Any adaptive
   exercise comes in V2 with AI.
3. **Volume**: the current A1 catalogue (111 concepts) is enough for V1; no
   new concept, A2 after learner feedback.
4. **Hangul Level 0 included in V1, without audio**: recognition
   romanisation ↔ hangul in both directions and assembling syllables from
   jamo. Audio → hangul, discrimination 가/카/까 and reading aloud are
   postponed to V2 with voice.
5. **Written lessons for every rule**: the 13 A1 rules studied in the six
   directions (5 Korean, 4 French, 4 English) get `lesson_pages` in their two
   source languages, so 26 lessons, without per-line audio.
6. **Review**: **cross-review Codex + Claude**, the author and the reviewer
   always being two different models. Each unit cites the point of the
   reference framework it covers (Sejong Institute curriculum for Korean,
   CEFR A1 for French and English), checked against the source documents. An
   unresolved disagreement goes up to Thomas. The review status is recorded
   per unit and checked automatically before integration.

The "full backup" part of V1-01 is not settled by this decision.

## Consequences

- The code must offer the six directions (selector, home, default preference,
  seeding and tests).
- A direction is ready only if examples, explanations, lessons, exercises and
  instructions exist in its source language; KO→EN requires the Korean texts
  of the English rules. The English fallback stays refused for a Korean base.
- The content gate must check this matrix per direction, the NFC
  normalisation of hangul, the format of variants and the review status.
- Level 0 first needs `script` mechanics in the engine (code), then the
  content of the jamo clusters.
- Accepted limit: two models can share the same mistake. A human pass on the
  Korean texts remains desirable but is not an exit condition.
- Confirmed by Thomas on 21 December 2026: the cross-review is what proves
  behaviour CONT-04. Each V1 content text has the fingerprint of its reviewed
  wording in [`reviewed-texts.json`](../reviews/content/reviewed-texts.json),
  and a test fails when a text is new or changed.

## References

- [Delivery roadmap](../release-roadmap.md)
- [Offline V1 plan](../plans/2026-11-29-offline-v1.md)
- [Multi-language](../design/map/multi-language.md)
- [Level 0](../design/map/niveau-0.md)
- [Content roadmap](../content-roadmap.md)
