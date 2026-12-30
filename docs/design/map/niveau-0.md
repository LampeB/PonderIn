# Level 0: learning the script (hangul first)

**Status: 🟢 decided — structure validated 2026-08-13** ·
decisions 2026-08-13 · concerns languages with a new script
(Korean first; see [[course-home]] — optional Level 0 per language)

## Decided — V1 scope (user, 2026-11-29)
- Hangul Level 0 is **included in V1, without audio** (V1 has no TTS,
  no STT and no embedded audio for this course). V1 formats: MCQ
  romanisation→hangeul and hangeul→romanisation, syllable assembly with
  jamo chips, a mini reading test without audio.
- Postponed to V2 with voice: audio→hangeul, audio discrimination
  (가/카/까) and reading words aloud.
- The rest of the structure below (clusters, fading of the
  romanisation, "I can already read") applies. See the
  [V1 content decision](../../decisions/2026-11-29-v1-content-scope.md).

## Built (2026-12-04, batch 10, code)
- Content: `assets/seed/script/ko.json`, groups (`clusters`) with a title
  and an fr + en introduction, letters, syllables and words (revised romanisation,
  fr + en meaning). Format and checks in the
  [content guide](../../seed-content-authoring.md#niveau-0-hangul-assetsseedscriptkojson).
- Entry: the groups are the first lily pads of the Path when the studied
  language is Korean, optional and in any order, with their best score. The
  letters of a group and the whole hangul table, with their romanisation (the
  early support), open in a sheet (pond charter PR 5, 30 December; before, a
  card of the Lessons tab opened a separate list at `/script/ko`).
- `/script/ko/<group>`: 12 exercises drawn from the group, without audio:
  hangeul → romanisation, romanisation → hangeul, a syllable to assemble with
  letter chips (two extra letters), a word to read then its meaning.
  Distractors only come from groups already introduced. A group
  is "read" from 80 %. The best score stays on the device.
- Content (batch 10b): the five groups in teaching order, basic
  vowels (pilot), basic consonants, aspirated and tense, compound
  vowels, final consonants (받침). Each group has its letters, 17 to 18
  syllables (10 for the basic vowels) and 10 words (5 for the pilot).
  The 받침 reuse ㄱ, ㄴ, ㄷ, ㄹ, ㅁ, ㅂ and ㅇ with their final sound;
  a distractor never reads like the prompt (ㄱ does not have "g" as a
  wrong reading once it reads "k").
- Remaining: final mini reading test, fading of the romanisation and
  "I can already read" at placement, after the V1 acceptance test.

## Decided (user, 2026-08-13)
- Hangul is learnt through RECOGNITION, two bridges:
  **romanisation ↔ hangeul** (both directions) and **audio ↔ hangeul**
- Progressive granularity: **single letters (jamo) → syllables →
  words** — the goal is to train READING
- Eventually: a **timed** mode (reading speed)
- **No tracing for now** (maybe later) — reading only
- Level 0 **strongly recommended but NOT mandatory**: one can
  start Level 1 without it, placement can skip it
- Romanisation: the **revised one (RR)** — and a general project rule:
  when a standard has to be chosen, always the most recent or the
  most widespread (see [[multi-language]])

## Validated (user, 2026-08-13 — Claude's proposal accepted)
- Structure = the usual cluster model: jamo clusters (basic
  consonants · basic vowels · aspirated/tense · compound vowels ·
  받침), free order inside, a validation quiz per cluster
- Formats on the existing canvases:
  - Recognise: MCQ in both directions (romanisation→hangeul,
    hangeul→romanisation, audio→hangeul)
  - Audio discrimination (the pronunciation format): hear a
    syllable, choose between neighbours — 가/카/까, perfect for
    aspirated vs tense, unlimited replays
  - Build: ASSEMBLE a syllable from jamo chips
    (ㅎ+ㅏ+ㄴ → 한) — the existing chips mechanic, distractors from
    neighbouring jamo (ㅏ/ㅑ, ㄱ/ㅋ)
  - Words: read aloud (production, existing voice pipeline)
- Romanisation FADES with progress (the scaffolding that
  falls away, same philosophy as the ramp): everywhere at first,
  optional afterwards, absent at Level 1
- Exit: a mini reading test; at placement, "I can already read"
  skips Level 0 entirely
- If the user skips Level 0 WITHOUT being able to read (allowed, not
  blocked): romanisation stays shown at Level 1 and the app
  gently suggests Level 0 — the fading follows READING, not the
  level
- The timer = a gamified "reading sprint" mode, never blocking

## To decide 🔴
- (nothing — exact placement of the romanisation on screen = build)

Links: [[course-home]] · [[grammar-flow]] · [[grammar-drills]] ·
[[multi-language]] · [[onboarding]]
