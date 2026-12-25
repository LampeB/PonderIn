# Seed content authoring (starter catalog)

> Companion docs: `content-roadmap.md` (what's missing, generation units
> U1–U9, agent/skill pipeline) · `.agents/skills/seed-content/SKILL.md`
> (the how-to an agent follows). **Style rule (2026-08-08): every example
> or learner-built sentence must be practically usable in travel or real
> conversation — no Duolingo-style absurd sentences, anywhere, including
> grammar drills.**

The starter curriculum scales **per language, not per pair**: a
language-agnostic registry plus one content layer per studyable language.
Any ordered pair (source > target) is composed at seed time by
`StarterSeeder` — target layer supplies the studied words/examples, source
layer supplies the prompt side, target notes supply the concept notes.

## Files

```
assets/seed/vocab/registry.json      lists + concepts (no language content)
assets/seed/vocab/lang/<code>.json   one per studyable language (fr en it de es ko)
```

`tool/seed/` holds the one-shot generators that produced the initial layers
(fr/ko converted from the legacy fr→ko asset; en/it/de/es LLM-generated
2026-08-08; it/de/es are **pending native review**, fr/en/ko were cross-reviewed
on 2026-12-23, see `docs/reviews/content/v1-full-cross-review.md`).

### The `seed-content` skill

The single editable source is `.agents/skills/seed-content/SKILL.md`, read by
Codex and Claude Code. `.claude/skills/seed-content/SKILL.md` is a mirror kept
as a real file: Git symlinks are not followed on Windows checkouts that leave
`core.symlinks` off. Edit the `.agents` file, then copy it over the `.claude`
one; `tool/test_seed_content_skill_mirror.py` (run in PR validation) fails when
the two differ.

## Format contract

Enforced by `test/seed/seed_catalog_validity_test.dart` (CI):

- every registry concept id is unique and belongs to exactly ONE list;
- every language layer covers EVERY registry concept: ≥1 word, exactly one
  `is_primary`;
- `example` is the same sentence translated in every language — if one
  language has it, all must (aligned per concept);
- `notes` keys are UI locales; ko notes must include the `en` fallback
  (non-French learners of Korean read it via source → en fallback);
- word `tags` ∈ {m,f,n}: gender for common nouns only — proper nouns stay
  untagged so article drills skip them;
- `seed.list.<id>.name/.desc` exist in all 7 translation files;
- `target_langs` (null = universal) references studyable languages only.

### Declared answer variants (`accept`, V1-09)

A typed answer is right only when it is written as the dictionary writes
the expected answer or a declared variant (Thomas, 7 December 2026). Unicode
form, case, accents, ligatures, punctuation and extra spaces are ignored;
apostrophes, hyphens and spaces are part of the word (`aujourdhui`,
`peut etre` and `안녕히가세요` are wrong for `aujourd'hui`, `peut-être` and
`안녕히 가세요`). The `/` that separates two forms and the
parentheses around an annotation are not punctuation: `encantadoa`,
`riz repas` and `café [boisson]` are wrong. Nothing may be added or left out: no article (`le chat` is
not `chat`), no `to` (`buy` is not `to buy`). The text without its
annotation (`café`), an attached optional ending (`enchanté(e)`), each side
of `riz / repas`, and the answer exactly as the card shows it (`café
(boisson)`, `riz / repas`) are accepted forms of the word. A
gender ending glued to a slash is a whole word (`encantado/a` is `encantado`
or `encantada`, never `a`), and the `to` of an English verb holds for every
side (`to see / watch` is `to see` or `to watch`, never `watch`). There is no similarity,
phonetics, word splitting or particle stripping when typing, so `pas beau` is
never `beau` and `사과를` is never `사과`.

A spoken answer gets one similarity score (V1, Thomas, 7 December 2026,
evening). Speech is graded on what dictation wrote, and dictation is
approximate: `pas con` is most likely `pas bon` misheard, so it passes. The
transcript and each accepted form are put in lower case without accents or
punctuation (a French elision such as `l'` or `d'` goes too), and a figure from 0 to 10 reads as the language's word (`7` is
`sept`, `일곱`). The run of heard words that best matches the answer is scored
(letter pairs or edit distance, French sounds, Korean letters, a Korean
particle left out), so words around it (`euh`, `s'il vous plaît`, `커피
주세요`) do not count. The answer passes at the voice tolerance chosen in the
settings (Souple, Normale, Stricte). There is no rule on meaning, by choice:
a wrong answer that sounds like or holds the right one passes (`pas beau` for
`beau`, `dix sept` for `sept`, `homme` for `pomme`). Rules on negations and
numbers are an idea for later.

One exception, in Korean, where short words are close to each other (Thomas,
25 December 2026): when what best matches the answer is exactly another Korean
word the app knows, the answer is refused, whatever its score (`가다` for
`사다`, `안녕히 계세요` for `안녕히 가세요`, `저녁` for `저`). The app knows the words of the
catalogue and of the learner's lists, with their `accept` forms, read once at
the start of a voice or hands-free session.
These are still graded on their score alone: the answer or one of its accepted forms, also with a
particle (`사과를`; an answer of one syllable is refused when the whole is another
known word, `사과` for `사`) or among other words (`커피 주세요`); a word unknown to the
app (`오기` for `고기`), most likely the answer misheard; a word of the learner's
lists that has the same question as the card. When one result of a recognizer
holds several transcripts and one is another known word, a less likely one
passes only if it is the answer itself. A partial result that may still become
another known word (`저` before `저녁`) waits for what follows, or for the end of
listening, while the phone's recognizer listens; a recorded answer is complete
and never waits. The refusal keeps the score: hands-free asks to say a close answer again before it grades a miss (HF-11).
Limits: if the recognizer writes another known word by mistake, a right answer
is refused. Another known word shorter than the answer and followed by a
particle (`차가` for `자다`), or a second engine or utterance that only sounds
like the answer, may still pass. Two words that sound almost the same (`마시다`, `맛있다`) can still
be confused when the recognizer writes the expected one.

Any other acceptable answer is declared on the seed word:

```json
{ "word": "네", "is_primary": true, "position": 0, "accept": ["예"] }
```

`accept` forms are answers only: they never become study cards and never
appear on the card or in a correction. Declare a form only when it means the same thing
at A1 (a synonym, the other gender, a standard spelling). A form that changes
the meaning (`pas bon` is fine for "tastes bad", not for "good") stays out.
`test/seed/v1_content_matrix_test.dart` checks that each form is new once
normalised, declared once, and does not answer another concept of the same
list. A learner's edited word loses the seed's variants.

## Adding a language

1. Create `assets/seed/vocab/lang/<code>.json` covering all registry concepts.
2. Add the language to `Languages._speechLocales` (that's what makes it
   studyable) + `lang.<code>` keys per translation file.
3. Run the validity gate. Nothing else: seeding, pairing and sync are generic.

## Adding content

New concepts/lists go in the registry **plus every language layer** (the gate
fails otherwise). Never rename a concept id or list id — seeded rows are
reconciled by these ids (`concepts.seed_id`, `vocabulary_lists.seed_id`), and
grammar prerequisites reference list ids. List display names live in the
translation files; they are resolved once at seed time and user-editable after.

### Content version

Any change to `registry.json` or to a file of `assets/seed/vocab/lang/` raises
the registry `version` by one, in the same PR (grammar and script files are not
versioned). The app records, per pair, the version it seeded
(`StarterSeeder.contentVersionKeyFor`); a higher version tops the starter lists
of an install already seeded up once more, when the pair is next seeded (the
default pair at launch, another pair when a list is created for it): new
lists, new concepts, and the words of a language a concept has none of, arrive;
the words and lists the learner rewrote or deleted stay as they are.

Limit: a concept that already has words in a language gets nothing more in that
language. A corrected form, or a word added beside an existing one (a second
synonym), reaches new installs only: existing variants are never rewritten
(LIFE-15), and concepts adopted from before the catalogue carry variant ids that
cannot be matched to the seed's.

`tool/check_seed_content_version.py --base <commit>` enforces the rule against
the base of every PR (CI, "Check the starter vocabulary version"): content
changed (registry without `version`, or a vocab layer added, removed or
changed, compared as parsed JSON) requires the base version plus one; content
unchanged requires the base version.

## Grammar article overrides

Each key in `mechanics.article.overrides` matches the exact target word.
The value is the full expected form. When a learned sense takes no article,
map the word to itself, as in `"milk": "milk"`. The generator excludes
these entries from article exercises and from the corresponding
`min_known_words` counts. Check that the rule's prerequisite lists still
provide enough eligible nouns.

Use the aligned vocabulary examples to check the taught sense. In
`starter-food`, coffee keeps its countable serving sense for the a/an rule
because the English example is “A coffee, please.” The revised English
article card copy was cross-reviewed on 23 December 2026.

By the 2026-11-27 decision, `en-articles-a-an` requires `starter-food`
and `starter-greetings`, with a minimum of five known eligible nouns.
The food list supplies three eligible nouns and the greetings list adds
four. Both lists use the standard vocabulary mastery gate.

## English A1 negation and plural

The negative drill asks for the present tense with `I`. The learner may
include the subject and may use either `don't` or `do not` with the base
verb. The exercise also accepts `am not busy`, `I am not busy` and
`I'm not busy` for `to be busy`. The prompt is available in FR, EN and KO.

The English present and negation drills include a mastered word from the
prerequisite lists outside their usual categories when that rule defines its
form explicitly. For the present, the rule must supply a form for every
person it drills. `To be busy` keeps its catalog category `adjectif`, so it
does not count toward either rule's minimum of five known verbs.

The plural drill uses the same serving sense of coffee as the article
drill. Keep the `coffee` → `coffees` override and the ordering example
“Two coffees, please.” aligned with the catalog example “A coffee, please.”

The revised English negation and plural teaching text and the Korean
negation prompt were cross-reviewed on 23 December 2026.

The English module's plural exercise instruction explicitly asks for the
plural **when one exists**, and otherwise asks the learner to repeat the
uncountable form. It uses `grammar.drill.plural_en_uncountable`; the shared
`grammar.drill.plural` instruction stays generic for the other languages.
In `starter-food`, `water` and `kimchi` stay eligible for the plural drill
and keep their form. The example “Kimchi is delicious!” uses the name of the
food in general. The catalog serving sense of `coffee` requires `coffees`.
The quiz expects the same forms in writing and by voice. The clarified
FR/EN/KO UI prompt leaves the rule's prerequisites, minimum known words,
and authored vocabulary senses intact. The Korean copy was
cross-reviewed on 23 December 2026.

## Korean A1 subject and object particles

Check the subject, object and topic forms when an eligible pronoun
appears in a particle lesson. The subject/object lesson uses `저` from
`starter-greetings`. The drills expect `제가` for the subject and `저를`
for the object. The topic lesson uses `저는`.

The revised French and English explanations and the Korean worked
example “제가 할게요.” were cross-reviewed on 23 December 2026.

## Grammar lesson pages (P3)

Grammar rules may carry an optional `lesson_pages` array. It is authored
content, never generated at runtime, and is intentionally absent until a U7
unit supplies reviewed pages. Each page uses this compact shape:

```json
{
  "type": "explain",
  "text": { "fr": "…", "en": "…", "ko": "…" },
  "example": {
    "target": "Je parle français.",
    "translations": { "fr": "…", "en": "…", "ko": "…" },
    "detail": { "fr": "…", "en": "…", "ko": "…" }
  }
}
```

`type` is descriptive (`explain`, `example`, `check`, then future reviewed
types); the reader must degrade unknown types to readable text. `example` is optional. If
present, its `target` is in the studied language; `translations` is shown on
the page and `detail` is the short, localized copy for its contextual popup.
Every displayed page and example must carry each base language that reads it,
so a learner never falls back to English (for instance on the Korean → French
path). Since V1 that means the two base languages of the rule's directions
(listed below), not every UI locale: the V0 rule "fr, en and ko on every page"
is superseded, and the studied language itself is not required.

A `check` page is a fixed, authored quick check (V1 decision: fixed exercises
written in advance). It is not graded and records nothing:

```json
{
  "type": "check",
  "text": { "fr": "Tu parles de ton ami (친구). Quelle forme choisis-tu ?", "en": "…" },
  "choices": ["친구은", "친구는"],
  "answer": 1,
  "feedback": { "fr": "친구 se termine par la voyelle ㅜ : on ajoute 는.", "en": "…" }
}
```

`choices` are distinct target-language strings (2 or more), `answer` is the
0-based index of the right one, `feedback` explains the answer and is shown
after any choice. A check with an out-of-range answer is read as plain text.

Lesson template (V1, decided with the three pilot rules on 2026-12-04): 5 or
6 pages; each `explain` page teaches one point **and** shows it in a real-life
example on the same page; the full paradigm comes before the first `check`;
2 `check` pages per lesson, on their own page, the last one closing the lesson.
The pages replace the rule's `explanation` in the reader, so they must cover
everything it says (exceptions included). A rule's lesson carries every base
language of its V1 directions (ko rules: fr, en; fr rules: en, ko; en rules:
fr, ko).

## V1 direction matrix and review manifest (2026-11-29)

`test/seed/v1_content_matrix_test.dart` checks the six V1 directions of the
[V1 content decision](decisions/2026-11-29-v1-content-scope.md). For each
(base, target) direction it requires: the direction offered in
`guidedLearningPairs`; an example in both layers for every concept of the
target's lists; `title`, `description`, `explanation` and every worked-example
translation in the base locale for every rule of the target; and non-empty
`lesson_pages` whose text, example translations and details carry the base
locale, with at least one well-formed `check` page whose feedback carries the
base locale; and, for a target entry that has `notes`, a note in the base
locale (notes stay selective: register, false friends, gender, irregular
forms, pronunciation; the fr layer carries `en` + `ko`, the en layer `fr` + `ko`).

Missing items live in `test/seed/v1_known_gaps.json`. The file is a ratchet: a
new gap fails, and a filled gap fails until its line is removed, so the list
only shrinks. A content PR removes the lines it fills (the failure message
prints the current list). `flutter test --dart-define=V1_RELEASE_GATE=true
test/seed/v1_content_matrix_test.dart` requires the list to be empty and is the
V1 release check. Fixed exercises are the lesson `check` pages above; declared
answer variants (`accept`, see the format contract) have their own check in the
same test; Niveau 0 joins the matrix when its schema lands.

The same test checks that every seed and UI string is NFC-normalised without
double spaces (seed strings also without outer whitespace), that fr/en/ko UI
translations carry identical keys, and the review manifest below.

`docs/reviews/content/manifest.json` records cross-review per content unit:

```json
{
  "version": 1,
  "units": [
    {
      "id": "u3-examples-batch-1",
      "scope": ["assets/seed/vocab/lang/*.json: starter-food examples"],
      "author": "claude",
      "reviewer": "codex",
      "references": ["Sejong Institute curriculum, beginner 1, unit …"],
      "status": "reviewed",
      "report": "docs/reviews/content/u3-examples-batch-1.md"
    }
  ]
}
```

`author`/`reviewer` ∈ {claude, codex}; `status` ∈ {draft, reviewed,
disputed}. A non-draft unit needs a reviewer different from its author, at
least one cited reference and an existing report file. A disputed unit is
escalated to Thomas before integration.

`docs/reviews/content/reviewed-texts.json` holds, under the unit that reviewed
it, the fingerprint of every V1 content text in French, English and Korean:
each vocabulary concept (`vocab/<concept>`: words, accepted forms, example,
notes), each grammar rule (`grammar/<language>/<rule>`), each Level 0 cluster
(`script/<cluster>`), and each list name, list description, drill instruction
and Level 0 course text (`ui/<key>`, the `seed.`, `grammar.` and `script.`
keys of `assets/translations/`, buttons and labels included). The other
interface texts, and the de, es, it and ja layers, are not listed.

The romanizations in the notes are the Revised Romanization: they follow the
pronunciation, linking included (맛없다 madeopda), but never write a consonant
that becomes tense (식당 sikdang, 학교 hakgyo, not "sikttang" or "hakkyo").

The test fails as soon as one of these texts is added or changed. Then:

1. have the other model review the three languages of that text;
2. add its report and its unit to the manifest, or extend a unit;
3. copy the fingerprint printed by the test into `reviewed-texts.json`, under
   that unit (a text is listed once: remove its old line).

Never copy a fingerprint without the review: it is the record that the review
took place. The test cannot tell whether a translation is right.
Nor does it see a change of the grammar engine (`lib/core/grammar`), which can
alter the forms an exercise expects: `latin_grammar_test.dart` and
`korean_grammar_test.dart` (`test/unit/grammar/`) run every `test_vectors` line
of the bundled rules through the engine for that.

## Niveau 0 hangul (`assets/seed/script/ko.json`)

The writing course of a language with its own script (design:
`docs/design/map/niveau-0.md`). One file per language, `clusters` in teaching
order; each cluster has `id`, `title` and `intro` in fr + en, `letters`
(`glyph`, `rr`), `syllables` (`glyph`, `rr`) and `words` (`glyph`, `rr`,
`meaning` in fr + en). `rr` is the Revised Romanization.
`test/seed/script_course_test.dart` checks that every syllable romanises as
the RR rules for an isolated syllable say, that a cluster only uses letters
taught in it or before (ㅇ is allowed from the start, silent before a vowel),
and that glyphs and romanizations are unique within a cluster. Words take
their usual RR, which the test does not compute: pick words whose reading
has no sound change (linking, nasalisation) so that the RR spells them
letter by letter. A later cluster may teach a known letter again with
another sound (the 받침 cluster has ㄱ = k); the exercise generator keeps
every reading of a glyph out of its distractors.

## Generation prompt (for LLM-drafted layers)

Give the model: the registry concept ids with categories + the fr layer as
semantic reference. Ask for: A1-register primary word per concept, the aligned
example translation where fr has one, gender tags per the contract. Flag the
output file header as pending native review.
