# Content roadmap — what's missing, and how to order it from an agent

Companion to `seed-content-authoring.md` (the format contract). This doc is
the **shopping list**: every missing piece of content, cut into units small
enough that a single agent run can generate one and pass the validity gate.

How to order a unit: invoke the `seed-content` skill (or the
`seed-content-author` agent, which loads it) with the unit id and its
parameters, e.g. *"U3: backfill examples for the 71 concepts without one"*
or *"U5: generate the A2 grammar group for Spanish"*.

## Current content inventory (2026-11-27; delivery status in `PROJECT_STATUS.md`)

| Asset | Have | Missing |
|---|---|---|
| Vocab lists | 5 universal A1 lists + 1 ko particles list (111 concepts) | Everything A2→C2 |
| Language layers | 6 (fr en it de es ko), 111/111 entries each | New languages; native review of en/it/de/es (LLM-drafted) |
| Example sentences | 111/111 concepts across all 6 layers (56 added 2026-11-29 as U3 batches 1–2) | Codex cross-review of the U3 batches; native review of earlier added examples |
| Teaching notes | ko: 111/111 (fr+en); fr: 72 selected entries (en+ko); en: 49 selected entries (fr+ko), added 2026-12-04 (lot 8) | de/es/it: 0 notes; native review of the Korean notes on the fr/en layers |
| Grammar rules | A1: 4/lang (latin), 5 (ko), texts fr+en; four French A1 rule cards also have Korean teaching text | A2→C2 groups; native review of Korean French-rule text; other locale coverage |
| Lesson texts (viewer) | none (🔴 in map) | All levels, all languages |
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

The V0 is deliberately narrower than the seed catalogue. Its shipped pairs
are **fr → ko**, **en → ko**, and **ko → fr**; the first learner validation is
for Korean-speaking French learners.

Before broadening A1 or adding A2, make one small, teacher-reviewed unit
usable from first contact through review for all three pairs:

- Start from `starter-greetings` (18 concepts). Its example backfill is
  integrated in all six layers; it is not teacher-approved or lesson-ready yet.
- **En cours de relecture native (2026-09-12)** : les 18 exemples de
  starter-greetings sont désormais présents et alignés dans les six couches
  de langue. Les formulations KO/DE/ES/IT ajoutées doivent être validées par
  l'enseignante avant la bêta.
- Add authored introductory `lesson_pages` in **fr, en, and ko**. Korean
  teaching text already exists on the four French A1 rule cards, but this
  does not replace the reviewed, sequenced V0 lesson pages.
- **En cours de relecture native (2026-09-12)** : les quatre cartes A1 de
  grammaire française ont désormais leurs titres, descriptions, explications
  et exemples de travail en coréen. L'enseignante doit valider ces formulations
  avant de les montrer à la bêta coréen → français.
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
  and contextual-example contract is ready; it deliberately contains no
  unreviewed lesson copy. U7 can now add one reviewed unit at a time.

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

### U3 — Examples backfill (A1)
- **Input**: the 56 remaining example-less concept ids (inventory above).
- **Output**: aligned `example` in all 6 layers per concept. Do in 2–3
  batches. Should ship **before** the intro screens (they lean on
  examples for first contact).

### U4 — Teaching notes for a language layer
- **Input**: language (de/en/es/fr/it — ko is done); which concepts need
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

> **Obsolète dans sa forme d'origine (2026-08-09)** : le déverrouillage
> par CLUSTERS (ordre libre dans le groupe, voir
> `design/map/grammar-flow.md`) supprime l'échelonnement un-par-un.
> U6 devient : vérifier que les prérequis du cluster A1 latin pointent
> sur les bonnes listes — diff minime, plus de staging par règle.
- Verify each cluster against the exact prerequisites and eligible words
  already taught. Do not introduce a rule-by-rule sequence or replace the
  prerequisites uniformly across languages. The 2026-11-27 decision for
  `en-articles-a-an` is `starter-food` + `starter-greetings`, with five
  eligible nouns minimum; keep the usual 80 %-weighted gate and 70 % floor
  per list. See [the article contract](seed-content-authoring.md#grammar-article-overrides).

### U7 — Lesson texts (schema available; reviewed writing remains open)
- **Input**: rule/group ids for a language × level.
- **Output**: short lesson pages (locale cards) per the lesson-viewer
  design — « moins un quiz, plus une leçon ».
- P3's optional `lesson_pages` slot is delivered. U7 can author one reviewed
  unit now; teacher/native review and the V0 scope above still apply.

### U8 — Grammar texts in more UI locales
- Rule titles/descriptions/explanations exist in fr+en. The four French A1
  rules also include Korean titles, descriptions, explanations and examples,
  awaiting native review; do not regenerate those translations as missing.
  U8 adds only missing locale maps in other rules/curricula. Missing de/es/it/ja/ko
  teaching text uses the en fallback. One run per added locale.
- À faire (décision de Thomas du 4 décembre 2026) : les règles de
  `assets/seed/grammar/ko/rules.json` n'ont pas de titres coréens, donc
  l'onglet Grammaire de l'interface coréenne les montre en anglais. C'est du
  contenu à compléter dans un lot U8 (locale `ko`), pas un défaut de l'app.

### U10 — Cours d'écriture Niveau 0 (nouveau, 2026-08-13)
- Les niveaux s'affichent « Niveau 1-6 » (les tags internes restent
  CEFR `a1…c2` — P1/P2 inchangés, mapping d'affichage seul). Les
  « règles de grammaire » deviennent des **leçons typées** (grammaire ·
  conjugaison · écriture · prononciation — liste OUVERTE : compteurs,
  systèmes de nombres, honorifiques…) — champ `type` à ajouter au
  schéma des rules avec P1/P2. Un système nouveau = une mécanique
  moteur nouvelle (code ticket) + données, pas un changement de schéma.
- **U10** : le cours d'écriture d'une langue à script (Niveau 0) —
  premier cas : le hangul coréen. Flux décidé (2026-08-13, voir
  `design/map/niveau-0.md`) : reconnaissance romanisation↔hangeul et
  audio↔hangeul, jamo → syllabes → mots, chrono plus tard. Contenu =
  clusters de jamo + syllabes/mots d'entraînement (données pures une
  fois les mécaniques `script` posées — code ticket d'abord).

### U9 — Native review pass
- en/it/de/es layers are LLM-drafted (`tool/seed/generate_layers.py`,
  flagged pending review). A review unit = one language: check register,
  gender tags, example naturalness; clear the pending flag in the file
  header.

## Suggested order

1. **U6** (audit cluster prerequisites) + **U3** (examples backfill) — content-only,
   immediate pedagogy wins on what's already shipped.
2. **P1/P2** schema tags, then **U2 × A2** for the launch languages and
   **U5 × A2** groups — kills the ~2-week content cliff.
3. **U4** notes + **U8** locales + **U9** native review — polish.
4. **U7** reviewed lesson writing using the available P3 schema.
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
