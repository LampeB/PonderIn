# Lessons flow (formerly "grammar"): clusters of small lessons

> **Renamed 2026-08-13**: "grammar" disappears from the UI — we say
> **LESSONS**. The file keeps its historical name.

**Status: 🟢 model decided · 🟠 mechanics proposed** ·
companion: `../../grammar-lessons-redesign.md` ·
diagram: `../diagrams/grammar-stage-ramp.svg`

## Decided (user, 2026-08-07)
- Many SMALL rules, organised in GROUPS (~5 rules)
- Rules are learnt one by one, then you learn to MIX them,
  then you move on to the next group *(revised 2026-08-09: FREE order
  inside the cluster — see below; the Mix remains the exit)*
- Vocabulary prerequisites: lists must be MASTERED to
  understand the exercises — different lists possible per
  level/group
- Mastery exam at the end of a tier
- Reminder (2026-08-06): grammar is an app curriculum, users
  do not create it
- Reminder (2026-07-22): progressive ramp, "less of a quiz, more of a lesson"

## Decided (user, 2026-08-08) — multi-language
- Grammar curricula for the 6 languages (es/it/fr/en/de join ko):
  5 A1 rules per Latin language (articles, present, negation, plural),
  ids prefixed by language (`es-…`), contents in locale cards, each
  rule carries its test_vectors run against the module in CI
- Engine: generic mechanics (article/gender through the m·f·n tags of words,
  conjugation by persons p1sg-p3sg, negation by `{verb}` pattern,
  plural); per-language morphology in `latin_grammar_modules.dart`,
  lexical exceptions in the content — the same code/data split as
  the Korean module
- Prerequisites by catalogue list `seed_id` (never by name again)
  and exact target language. A personal list with the same name does not count;
  adopting old names stays reserved for the starter list migration.

### Delivered reactivity and observation lifetime

The lessons' SQLite subscriptions follow the life of their consumers.
Prerequisites aggregate
the live concepts of the account's catalogue copies for the target language.
Exercises resolve its graded concepts in that language then restrict them
to the selected prerequisite copies. A foreign write can make
these bounded projections be checked again without changing their results. The graph
releases subscriptions after the last consumer leaves. On each
launch and relaunch, the quiz reads a transactional snapshot of the prerequisites
and of the current pool, then applies the gate and the eligibility minimum before
generating. It does not reuse a possibly stale interface status and
keeps no subscription after preparation. A block offers the required
list or the lessons, without artificial answers or mastery. The thresholds and
teaching minimums remain those of the contract below.
The reader stays accessible after its mastery gate, even if the minimum
of words eligible for the exercise is not reached yet. In the configurator
opened from this reader (one screen since 31 December: lesson, mode, number of
cards), the reason stays visible above the disabled start. An action opens its resolved prerequisite list, or the
lessons if no copy is available; it does not lower any threshold.
Today does not compute this graph: its lesson card only uses the
rule catalogue and the active account's grammar progress.

## Decided (user, 2026-08-08, clarified on 2026-09-12) — hybrid gate
- A rule's gate is computed over ALL its prerequisite lists:
  known words / total words ≥ **80 %**, weighted by the number of words.
- Each list must also reach **70 %** at least. A complete list
  therefore cannot hide a second list that is too incomplete (100 % + 60 %
  stays locked), while avoiding the leech wall of a 90 % per-list threshold.

## Decided (user, 2026-08-13) — typed "lessons", not "grammar"
- The word "grammar" is MISLEADING depending on the language (feedback from a
  ko-fr teacher): each language has its own balance between grammar,
  conjugation, WRITING rules and PRONUNCIATION rules (sounds/words
  that change with the sentence — liaisons, mutations)
- "Rules" become **typed lessons**: grammar ·
  conjugation · writing · pronunciation (+ future types) — a
  `type` field on the lesson, the UI just says "lesson"
- The current engine covers grammar/conjugation; the writing and
  pronunciation types need their exercise formats (see To decide)
- (2026-08-13, continued) The list of types is OPEN — languages have
  their own SYSTEMS that deserve dedicated lessons + exercises:
  Korean counters (개/명/마리…), the TWO Korean number systems
  and base 10,000 (만), German genders der/die/das/die,
  honorifics…
- Structural principle: a lesson = authored text + PLUGGABLE
  `mechanics` (like article/conjugation today, with test_vectors).
  A new system = a new mechanic type (code) + data
  — never a schema overhaul. Der/die/das is ALREADY covered
  (article mechanic + gender tags); Korean counters and numbers =
  future `counter` and `number` mechanics

## Decided (user, 2026-08-09) — unlocking by CLUSTERS
- A level's path = a sequence of CLUSTERS (~5 lessons linked
  together), unlocked one by one — the existing "groups" ARE the
  clusters, unlocking happens at that granularity
- Inside an open cluster: FREE CHOICE of the lesson order
  (the vocab gates stay active on each rule)
- Cluster validated = the ~5 lessons done + a small quiz that mixes
  the 5 concepts → the next cluster opens
- This quiz IS the Mix: the Mix is the cluster exam, no
  separate exam (settles the question below)
- The NUMBERS are explicitly not fixed (lessons per level, per
  cluster, number of clusters) — proposed default: 5 lessons/cluster (±1
  for leftovers), number of clusters derived from the level's real content
- MIXED COMPOSITION (confirmed 2026-08-09): a themed cluster =
  its VOCABULARY lists + the rules that build on them (e.g.
  "Everyday life": daily life list + present + negation) —
  vocab is integrated into the path, the cluster's lists feed
  the gates of its own rules
- Consequence: the one-by-one staging of the Latin prerequisites (U6)
  is obsolete in its original form — staging lives at the
  cluster level

### Local generation and prerequisites

The mastered pool stays limited to the list copies resolved for the lesson.
The per-category minimums also count the preparation words that do not
themselves receive the transformation: verbs, for example, prepare
the Korean particles applied to nouns and places. For a transformed
category, only morphologically eligible words count. At least
one transformable word is still needed to start an exercise. Attaching
the subject particle uses the contracted forms 제가, 내가, 네가 and 누가;
the other particles follow their ordinary rule.
Comparisons of written and spoken forms use Unicode NFC: canonically
equivalent representations are identical, but accents,
endings and particles that really differ remain significant.
The normalisation library is `unorm_dart` 0.3.4, under the
[MIT licence](https://pub.dev/packages/unorm_dart/license).
The Italian lexical forms `studi` and `mangi` are in the conjugation
data. They do not justify systematically removing an `i` from every
`-iare` verb: the vector `inviare→invii` keeps this distinction.
[Treccani reference](https://www.treccani.it/enciclopedia/verbi-in-iare_%28La-grammatica-italiana%29/).

## Proposed — not yet vetted (Claude)
- Split of the ramp: stages 1-3 per rule (short lesson →
  Recognise D+1 → Build D+2, dots ●●●); stages 4-5
  (Write/Speak) carried by the Mix — ⚠️ to re-examine: the
  Build→Write continuum decided 2026-08-09 ([[grammar-drills]])
  brings typed production in PER rule, with the group's practice
- Mix = combination lesson + mixed exercises (Write, Speak,
  combined cloze); passed → group ✓
- ONE active group per language; ≥80 % passes a drill, otherwise retried
  tomorrow with an easier mix; without a microphone → "mastered (written)"
- Real gate: group reached but vocab not mastered → the path serves
  these reviews until it opens (per-list bars visible)
- After the group: upkeep through cloze/dialogues in the reviews

## Proposed (user, 2026-08-08 — to validate technically)
- "Known word" based on ACCURACY rather than FSRS state alone:
  `times_shown`/`times_correct` already exist in the database; graduation =
  seen ≥ N times AND correct-answer ratio ≥ X %. Setting to plan:
  window over the latest attempts (otherwise the failures at the very start
  drag the ratio down for life)

## Default settings (delegated to Claude by the user, 2026-08-13 — to adjust to the data)
- "KNOWN" word: seen ≥ 4 times AND ≥ 80 % correct answers over the
  last 6 attempts (windowed — the failures at the very start do not drag
  the ratio down for life)
- Pace per lesson: Recognise D+1 · Build D+2 (the
  existing proposal, adopted)
- Cluster: **4-6 typed lessons** (≥ 4 — the Mix combines at
  least 4, decided 2026-08-13) + 1-2 vocab lists; number of
  clusters per level derived from the real content (~3-4 at launch)

## Proposed (Claude, 2026-08-13) — clarified cluster sheet (user feedback: unreadable)
- ONE single grammar of states, the same as the route: ✓ done ·
  📖 in progress · ▶ ready · 🔒 locked — no more mixed labels
  ("free", "your turn", silent dots)
- Each lesson carries a sub-label: its TYPE + its next step
  ("conjugation · next step: Recognise")
- The vocab gate is shown ON the lesson it blocks (mini-bar
  64 % / 80 %) — no more separate "Gates" card
- The Mix = a distinct goal block with its progress ("opens when
  the 5 lessons are done · 2/5")
- The CTA names the action ("Continue: The present tense — the lesson",
  "Start the Mix") instead of a generic one
- Implemented in the playground — to validate by clicking

## To decide 🔴
- (nothing — the Mix recipe is validated 2026-08-13, quiz ≥ 20
  questions without pure vocab: see [[grammar-drills]]; the clarified
  sheet above awaits validation)
- ~~Level 0 content and flow~~ → axes decided 2026-08-13, its map note:
  [[niveau-0]] (remaining: tracing?, mandatory?, romanisation)

Links: [[lesson-viewer]] · [[grammar-drills]] · [[level-test]] ·
[[vocab-flow]] · [[library]]
