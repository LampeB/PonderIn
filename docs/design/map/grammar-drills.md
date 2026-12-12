# Grammar exercises (drills / "grammar quizzes")

**Status: 🟢 formats validated as a base (2026-08-09) · 🟠 settings · Mix 🔴**

The flow (when a drill comes up) is covered in [[grammar-flow]]; this
note covers the CONTENT of the exercise sessions themselves — an area
explicitly flagged as undecided (2026-08-07).

## Decided (user)
- v1 existed: written/spoken drills judged too hard without a lesson (2026-07-22)
- Exercises must only use mastered prerequisite vocab
- Availability and generation use the same pool, restricted to the
  list copies resolved for the rule's prerequisites. A word mastered
  in another list does not fill their minimum of usable vocabulary.
- An article exception whose form is the bare noun excludes that sense from the
  pool and from the exercise minimum. This avoids applying `a/an` to the
  uncountable nouns of the studied vocabulary.
- A prompt for a particle with phonological variants names its
  forms, such as `은/는` for the topic and `이/가` or `을/를` depending on the role
  asked for. In hands-free, the forms of the selected variant are
  spoken in the studied language before the word to transform. For `에`
  and `에서`, the prompt states the role and lets the learner find
  the particle, which does not vary with the final sound.
- A Korean exception that fixes the position of `안` provides the form to
  accept, for example `안 좋아해요` for `좋아하다`. When the lesson prefers
  an antonym such as `맛없어요`, both grammatical answers
  (`맛없어요` and `안 맛있어요`) are accepted in typing and in voice.
- The visual and spoken prompt states the form actually expected:
  short negation with `안` in the polite present in Korean, or the taught exception;
  first person singular present without a subject pronoun for the current
  Spanish, Italian and German exercises. The dedicated French and English
  prompts keep their optional subject and their taught
  forms. This clarification does not widen the accepted answers to other
  persons, registers or negative constructions.
- Morphology and eligibility inputs are composed in Unicode NFC
  before computing the final sound and looking up exceptions, like the answers of
  strict grading. A word stored in NFD must generate the same form as NFC;
  this removes neither accents, nor endings, nor particle distinctions.
- The current French plural generator asks for an isolated word: forms
  with a silent `-s` are therefore assessed in writing. The voice modes of this rule
  stay unavailable as long as an audible utterance does not distinguish the form.
  The same protection applies to `fr-present-er`: answers such as
  `travaille` and `travailles` are homophones. The configurator disables voice
  and hands-free and the provider also refuses starting them directly. Typing
  keeps the spelling distinction and strict grading. The
  FR/EN/KO prompt says the subject is optional. The conjugated form alone is
  accepted, as is the one with the requested subject (`je`, `tu`, `il`, `elle`),
  with elision and reflexive pronoun when the form requires them.
- The English and German present-tense exercises also accept the
  subject pronoun of the taught person. The learner can write or say
  `work` or `I work`, `studies` or `she studies`, `stehe auf` or `ich stehe auf`.
- In hands-free, Skip postpones each grammar exercise once to
  the end of the session. Skipping a postponed exercise moves the session on. These skips
  do not grade an answer and the summary keeps the planned number of cards.
- The French negation exercise asks for the first person singular
  present. The expected verb form (`ne travaille pas`) and the sentence
  with a subject (`je ne travaille pas`) are both valid. Both
  negation markers remain required and elisions apply.
  The FR/EN/KO prompt explicitly names `ne` or `n’` with `pas`, **even when
  speaking in this exercise**. The informal use without `ne` described in the lesson
  is not the form asked for here; the accepted answers are unchanged.
- (2026-08-09) Where the sentences come from: a bank of TEMPLATES authored
  per rule, slots filled by the engine with the vocab the
  user knows — no LLM generation at runtime (see
  [[lesson-viewer]]: same model for the lesson examples)

## Validated (user, 2026-08-09 — sketches accepted as a base)
- Recognise: "pick the right form" MCQ, ~8 items, immediate feedback
- Build: sentence to assemble with chips, ~6 items — with
  mandatory distractors (see below)
- Write (in the Mix): typed production, AI correction, ~5 items
- Speak (in the Mix): spoken through the voice pipeline, ~5 items
- All ~2-3 min, on the existing canvases, teal theme (Review)

## Decided (user, 2026-08-09) — Build against "position logic"
- Problem identified (Duolingo-style): with exactly the right
  tiles, subject-verb order + elimination are enough — you answer
  correctly without applying the grammar rule
- So: MORE chips than needed, with three families of
  distractors:
  1. the same verb conjugated in other persons/tenses
  2. morphological variants of the other words (gender, number,
     article, deliberately wrong form)
  3. off-topic decoys unrelated to the sentence
- Goal: prove that the user actively applied the rule and the
  conjugation, not deduced it from position
- The engine can generate the distractors from the same template (the
  mechanics also produce the WRONG forms)

## Decided (user, 2026-08-13) — exercises for the pronunciation & writing types
- PRONUNCIATION type, two formats:
  1. **Production** — the user pronounces the word/the
     sentence clearly; existing voice pipeline (VoiceTurnMachine / SttRace,
     never an ad hoc audio call)
  2. **Discrimination** — the app plays X versions of the word of which only ONE
     is correctly pronounced; UNLIMITED replays of each
     option, then the user submits their choice
- Technical note (proposed): the wrong versions = TTS on the phonetic
  spelling of the wrong pronunciation (hangul being phonetic,
  we write the wrong form, e.g. 학년 read [학년] instead of [항년]) —
  variants carried by the lesson DATA, the usual
  mechanics+data pattern; X can follow the difficulty ramp
- WRITING type: the existing TYPED exercises are enough (per-language
  validation already in place — elisions, ligatures, hangul decomposition)
- The difficulty of Build RISES with practice:
  1. at first: few/no distractors — you apply, you analyse
  2. after a few successful attempts: more and more distractors
  3. eventually: no chips at all — the user TYPES the sentence
     themselves
- Build → Write is therefore a difficulty CONTINUUM on the same
  rule, not two sealed formats; consequence for the ramp of
  [[grammar-flow]] (Write "in the Mix" only) to re-examine
- Trigger: COMBINATION — the ramp moves forward with successful
  attempts on THE rule, and its SPEED is indexed on overall
  maturity (number of grammar rules + vocab known): an
  advanced learner crosses the tiers faster, or even starts higher
- Why: in the first lessons you discover at the same time the vocab,
  the lesson format and the general rules of the language → the app
  is gentler; over-assisting an advanced learner = boredom + being talked down to

## Default settings (delegated to Claude by the user, 2026-08-09 — to adjust to the data)
- Build tiers (you move up after N SUCCESSFUL attempts on the rule):
  - **P0** exact chips, zero distractors (apply, analyse) → P1 after 2
  - **P1** +2-3 distractors, aimed at the rule (wrong
    conjugations, 0-1 morpho variant, no decoy yet) → P2 after 3
  - **P2** +4-6 distractors, all 3 families, ratio ≈ 2 conjugations:
    2 variants: 1 decoy → P3 after 3
  - **P3** no more chips: typed production
- Why this ratio: wrong conjugations test the rule, decoys
  mostly test vocab recognition — we favour
  what forces grammar
- Speed by maturity (PER studied language, mastered rules):
  novice < 5 rules: thresholds 2/3/3 · intermediate 5-14: 1/2/2 ·
  advanced ≥ 15: starts at P1, thresholds 1/2 (never sees P0 again)
- Failure: 2 consecutive failures → drop by ONE tier (P3→P2,
  never below P0); an isolated failure serves the same tier again
- UI safeguard: ≤ 12 chips shown per item

## Fine default settings (delegated to Claude, 2026-08-13 — to adjust to the data)
- Items: Recognise ~8 · Build ~6 · Mix mixed session ~10
- Immediate feedback everywhere EXCEPT in exams (Mix, level test)
- Hint: on the 1st failure on an item, a short re-explanation of the rule
- Template bank: ≥ 6 per rule; never the same template twice
  in one session; tone = the examples' style rule (sentences
  usable when travelling)
- Screens: reuse the existing canvases (no new design)

## Decided (user, 2026-08-13) — the Mix recipe (validated with adjustments)
- Combination lesson (4-6 pages, S4 viewer) then a QUIZ of AT
  LEAST **20 questions** — "be sure they understood, not a stroke
  of luck"
- The combination covers **at least 4 lessons** of the cluster
- Items = the lessons **applied to the cluster's vocab** — NO
  pure vocab items (vocab is tested through FSRS, not here)
- 2-3 spoken items at the end of the session · 80 % bar · failure → retried
  tomorrow with an easier mix (proposal adopted)
- Size consequence: a cluster carries ≥ 4 typed lessons (+ its
  vocab lists) — default adjusted in [[grammar-flow]]

## To decide 🔴
- (nothing — everything is decided or in adjustable defaults)

Links: [[grammar-flow]] · [[lesson-viewer]] · [[quiz-canvas]]
