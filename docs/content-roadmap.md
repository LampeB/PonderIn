# Content roadmap — what's missing, and how to order it from an agent

Companion to `seed-content-authoring.md` (the format contract). This doc is
the **shopping list**: every missing piece of content, cut into units small
enough that a single agent run can generate one and pass the validity gate.

How to order a unit: invoke the `seed-content` skill (or the
`seed-content-author` agent, which loads it) with the unit id and its
parameters, e.g. *"U4: write teaching notes for the Spanish layer"*
or *"U5: generate the A2 grammar group for Spanish"*.

## Current content inventory (2026-12-23; delivery status in `PROJECT_STATUS.md`)

| Asset | Have | Missing |
|---|---|---|
| Vocab lists | 5 universal A1 lists + 1 ko particles list (111 concepts) | Everything A2→C2 |
| Language layers | 6 (fr en it de es ko), 111/111 entries each | New languages; native review of it/de/es (LLM-drafted; fr/en/ko cross-reviewed on 2026-12-23) |
| Example sentences | 111/111 concepts across all 6 layers (56 added 2026-11-29 as U3 batches 1–2) | Native review of the de/es/it examples (fr/en/ko cross-reviewed on 2026-12-23) |
| Teaching notes | ko: 111/111 (fr+en); fr: 72 selected entries (en+ko); en: 49 selected entries (fr+ko), added 2026-12-04 (lot 8) | de/es/it: 0 notes |
| Grammar rules | A1: 4/lang (latin), 5 (ko), texts fr+en; the four French and four English rules also have Korean teaching text; cross-reviewed on 2026-12-23 | A2→C2 groups; Korean titles of the five Korean rules (U8); other locale coverage |
| Lesson texts (viewer) | `lesson_pages` for the 13 V1 A1 rules (fr, en, ko), each in its two base languages (26 lessons), cross-reviewed on 2026-12-23 | de/es/it A1 rules; A2→C2, all languages |
| Level tests | design only | Generated at runtime from vocab+rules — no seed content needed, but rules/lists must be level-tagged |

## V1 content scope (decision 2026-11-29)

Supersedes the V0 focus below for release scope. See the
[V1 content decision](decisions/2026-11-29-v1-content-scope.md).

- Six directions: fr→ko, en→ko, ko→fr, ko→en, fr→en, en→fr. No new concepts:
  the current A1 catalogue (111 concepts) is the V1 volume.
- Required before release: U3 (56 missing examples, done 2026-11-29), Korean
  texts on the four English rules (done 2026-12-04), declared answer variants for strict typing (V1-09, done 2026-12-04), U4 notes
  on the fr and en layers (done 2026-12-04), U7 `lesson_pages` plus fixed authored exercises for
  all 13 A1 rules in both base languages (26 lessons, no per-line audio), and
  U10 Niveau 0 hangul without audio (script mechanics first; code and pilot cluster done 2026-12-04, the other four clusters drafted the same day).
- Review: cross-review by two different models (Codex and Claude), each unit
  citing the reference curriculum point it covers (Sejong Institute for
  Korean, CEFR A1 for French and English), with the review status recorded per
  unit and checked by the content gate.
- Gate: `test/seed/v1_content_matrix_test.dart` and its ratchet
  `test/seed/v1_known_gaps.json` (381 gaps on 2026-11-29: 336 missing
  examples, 16 Korean texts for English rules, 26 rule lessons, 3 directions
  not offered; 42 left after the six directions and U3 landed the same day; 26
  left, all rule lessons, once the English rules got Korean texts on 2026-12-04;
  20 once the three pilot lessons with fixed quick checks landed the same day;
  12 once the four other Korean rules got their fr and en lessons; 6 once the
  three other French rules got their en and ko lessons; 0 once the three other
  English rules got their fr and ko lessons, all on 2026-12-04). Contract in
  [seed-content-authoring.md](seed-content-authoring.md#v1-direction-matrix-and-review-manifest-2026-11-29).

## V0 content focus (decision 2026-09-12)

> **Superseded** by the V1 content scope above. Kept as history: the examples
> and Korean cards below are delivered, and for V1 the cross-review by Claude
> and Codex replaces the teacher's review (`reviews/content/`).

The V0 is deliberately narrower than the seed catalogue. Its shipped pairs
are **fr → ko**, **en → ko**, and **ko → fr**; the first learner validation is
for Korean-speaking French learners.

Before broadening A1 or adding A2, make one small, teacher-reviewed unit
usable from first contact through review for all three pairs:

- Start from `starter-greetings` (18 concepts). Its example backfill is
  integrated in all six layers; it is not teacher-approved or lesson-ready yet.
- **In native review (2026-09-12)**: the 18 examples of
  starter-greetings are now present and aligned in the six language
  layers. The added KO/DE/ES/IT wordings must be approved by the teacher
  before the beta.
- Add authored introductory `lesson_pages` in **fr, en, and ko**. Korean
  teaching text already exists on the four French A1 rule cards, but this
  does not replace the reviewed, sequenced V0 lesson pages.
- **In native review (2026-09-12)**: the four French A1 grammar cards
  now have their titles, descriptions, explanations and worked examples in
  Korean. The teacher must approve these wordings before showing them to the
  Korean → French beta.
- Have the Korean-base French unit and the Korean copy reviewed by the
  teacher before beta use. Record review status in the content change.

This first unit is the content companion to `v0-daily-loop-plan.md`; only
after it passes learner testing should U3/U4/U7 be expanded across the rest
of the catalogue.

## Schema prerequisites (CODE, not content — do these first)

The parcours A1→C2 and level tests need level metadata the seed schema
doesn't carry yet. Small, but content generated before this lands would
need re-touching:

- **P1 — level tag on lists**: `registry.json` lists gain `"level": "A1"`.
  Existing 6 lists are A1. Seeder + validity test updated.
- **P2 — group + level on grammar rules**: rules gain
  `"level": "A1", "group": "<lang>-a1-g1", "group_order": n` so the
  ~5-rule groups of `grammar-flow.md` exist in data. Existing rules = one
  group per language.
- **P3 — lesson text slot**: ✅ implemented 2026-09-12 as the optional
  `lesson_pages` array on each grammar rule. The documented locale-aware page
  and contextual-example contract is used by the 13 V1 rules (U7).

## Units of work (the orderable menu)

Each unit = one agent run, one reviewable diff, gate green
(`test/seed/seed_catalog_validity_test.dart` + grammar module tests).

### U1 — New language layer (unlocks a new studyable language)
- **Input**: language code; registry + fr layer as semantic reference.
- **Output**: `assets/seed/vocab/lang/<code>.json` (all concepts, aligned
  examples, gender tags if applicable), `lang.<code>` keys in the 7
  translation files, `Languages._speechLocales` entry (tiny code edit).
  Non-latin languages also need a grammar module (code) before U5.
- **Size**: ~111 entries today; grows with every U2 shipped before it.

### U2 — Vocab pack for a level (the main cliff-filler)
- **Input**: level (A2…), theme list. Target per level: **8–10 lists ×
  18–20 words** (~160–200 concepts), themes chosen for practical use
  (travel, small talk, food, work, health, opinions…).
- **Output**: registry additions (new list + concept ids, `level` tag)
  **plus entries in all 6 layers** (gate fails otherwise), examples for
  every concept (see style guide), `seed.list.*` keys in 7 translation
  files.
- **Order**: one list per run is the comfortable diff size; a level is
  ~8–10 runs.

### U3 — Examples backfill (A1), done 2026-11-29
- **Input**: the 56 example-less concept ids of that time.
- **Output**: aligned `example` in all 6 layers per concept. Do in 2–3
  batches. Should ship **before** the intro screens (they lean on
  examples for first contact).

### U4 — Teaching notes for a language layer
- **Input**: language (de/es/it — ko, fr and en are done); which concepts need
  notes (function words, false friends, register traps — not every noun).
- **Output**: `notes` (fr + en minimum) on the selected entries.

### U5 — Grammar group for a language × level
- **Input**: language, level, group theme (e.g. es-A2: pretérito vs
  imperfecto). ~5 small rules per group per `grammar-flow.md`.
- **Output**: rules appended to `assets/seed/grammar/<lang>/rules.json`
  (prefixed ids, locale cards fr+en, `prerequisite_lists` pointing at
  that level's lists, mechanics from the generic engine, worked examples,
  **test_vectors** — CI runs them through the module). If the group needs
  a mechanic the engine lacks, that's a code ticket first, not a content
  run.

### U6 — Audit latin A1 cluster prerequisites (pure JSON)

> **Obsolete in its original form (2026-08-09)**: unlocking by CLUSTERS
> (free order inside the group, see `design/map/grammar-flow.md`) removes the
> one-by-one staging. U6 becomes: check that the prerequisites of the latin
> A1 cluster point to the right lists — a tiny diff, no more staging per
> rule.
- Verify each cluster against the exact prerequisites and eligible words
  already taught. Do not introduce a rule-by-rule sequence or replace the
  prerequisites uniformly across languages. The 2026-11-27 decision for
  `en-articles-a-an` is `starter-food` + `starter-greetings`, with five
  eligible nouns minimum; keep the usual 80 %-weighted gate and 70 % floor
  per list. See [the article contract](seed-content-authoring.md#grammar-article-overrides).

### U7 — Lesson texts (done for the 13 V1 rules; open for the others)
- **Input**: rule/group ids for a language × level.
- **Output**: short lesson pages (locale cards) per the lesson-viewer
  design — "less of a quiz, more of a lesson".
- The 13 A1 rules of fr, en and ko have theirs, cross-reviewed. What remains:
  the de, es and it rules, then each new group of U5.

### U8 — Grammar texts in more UI locales
- Rule titles/descriptions/explanations exist in fr+en. The four French
  and the four English A1 rules also include Korean titles, descriptions,
  explanations and examples, cross-reviewed; do not regenerate them as missing.
  U8 adds only missing locale maps in other rules/curricula. Missing de/es/it/ja/ko
  teaching text uses the en fallback. One run per added locale.
- To do (Thomas's decision of 4 December 2026): the rules in
  `assets/seed/grammar/ko/rules.json` have no Korean titles, so the Grammar
  tab of the Korean interface shows them in English. This is content to
  complete in a U8 batch (`ko` locale), not an app defect.

### U10 — Level 0 writing course (new, 2026-08-13)
- Levels are shown as "Level 1-6" (the internal tags stay CEFR
  `a1…c2` — P1/P2 unchanged, display mapping only). "Grammar rules"
  become **typed lessons** (grammar · conjugation · writing ·
  pronunciation — an OPEN list: counters, number systems, honorifics…) —
  a `type` field to add to the rules schema with P1/P2. A new system = a new
  engine mechanic (code ticket) + data, not a schema change.
- **U10**: the writing course of a language with its own script (Level 0) —
  first case: Korean hangul. Flow decided (2026-08-13, see
  `design/map/niveau-0.md`): recognition romanisation↔hangul and
  audio↔hangul, jamo → syllables → words, timer later. Content =
  jamo clusters + practice syllables/words (pure data once the `script`
  mechanics are in place — code ticket first).

### U9 — Native review pass
- it/de/es layers are LLM-drafted (`tool/seed/generate_layers.py`,
  flagged pending review). fr, en and ko are cross-reviewed for V1; a native
  pass on them stays welcome, not required. A review unit = one language:
  check register, gender tags, example naturalness; clear the pending flag in
  the file header.

## Suggested order

1. **U6** (audit cluster prerequisites) — content-only. **U3** (examples
   backfill) is done.
2. **P1/P2** schema tags, then **U2 × A2** for the launch languages and
   **U5 × A2** groups — kills the ~2-week content cliff.
3. **U4** notes + **U8** locales + **U9** native review — polish.
4. **U7** lesson writing for the de, es and it rules (done for fr, en and ko).
5. A3/B1… repeat U2+U5 per level; **U1** whenever a new language is
   wanted.

## Example-sentence style guide (user decision, 2026-08-08)

Every example and every sentence a learner is asked to build must be
something they could **actually say while traveling or talking to
people**. Concretely:

- Situational: ordering, asking the way, introducing yourself, small
  talk, transactions, feelings, plans. First person where natural.
- No Duolingo-style absurdism (« le gros concombre du renard » is
  banned), no toy sentences that exist only to exercise a rule.
- A1/A2 register: short, high-frequency words, present-tense-heavy early.
- A rule's worked_examples and test_vectors follow the same rule: drill
  the mechanic **inside a usable sentence**.
- Aligned across layers: the example is the same sentence translated in
  every language (the gate enforces presence, a human enforces meaning).

## The generation pipeline (agent + skill + flow)

- **Skill** `.agents/skills/seed-content/SKILL.md` — the how-to: format
  contracts, per-unit workflows, style guide, validation commands.
- **Agent** `seed-content-author` — the configured content agent; it loads the
  skill and produces exactly one unit per run, gate green, flagged for native
  review.
- **Flow** per run: pick unit → agent drafts JSON + translation keys →
  runs the validity gate + grammar tests → summarizes what needs human
  (native) review → you review the diff and commit. Content lands as
  data-only PRs; code tickets (new mechanics, schema tags) are filed
  separately, never smuggled into a content run.
