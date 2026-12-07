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
2026-08-08, **pending native review**; English ko-note fallbacks likewise).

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
`안녕히 가세요`). Nothing may be added or left out: no article (`le chat` is
not `chat`), no `to` (`buy` is not `to buy`, `to to buy` is nothing). The text
without its annotation (`café`), an attached optional ending (`enchanté(e)`)
and each side of `riz / repas` (never both at once) are accepted forms of the
word. A gender ending glued to a slash is a whole word (`encantado/a` is
`encantado` or `encantada`, never `a`), and the `to` of an English verb holds
for every side (`to see / watch` is also `to watch`). There is no similarity, phonetics, word splitting or particle stripping
when typing, so `pas beau` is never `beau` and `사과를` is never `사과`.

A spoken answer is graded word by word (Thomas, 7 December 2026, revised
the same evening):

- **Every word of the answer is heard, in order.** This covers one side of a
  `/` without its annotation, and every part of a hyphenated word
  (`dix-sept` is neither `dix` nor `sept`). Each word is close enough on its
  own: the voice tolerance and phonetics apply to words of four letters or
  more. A shorter word is heard exactly, or as a listed homophone inside an
  answer of several words (`to` as `too`, never `top`); a Korean word of one
  syllable is heard as that syllable, with its particles (`여기` is not
  `역`); in driving mode only, dictation may swap a plain, aspirated or tense consonant (`팝` for
  `밥`), so `방` and `빵`, `자` and `차` are a known ambiguity. Words said together
  or apart match only when they spell the same (`aujourd hui`,
  `안녕히가세요`; `bientôt` is not `à bientôt`).
- **Around the answer, only words that cannot change it are heard** (a
  whitelist): hesitations and discourse words (`euh`, `hm`, `um`, `alors`,
  `well`, `bueno`, `also`), articles, Korean demonstratives (`이거`, `저`), a
  thanks (`merci`, `thanks`, `감사합니다`), a "yes" (`oui`,
  `yes`, `네`; never around a "no": `oui non` is not `non`), politeness
  (`s'il vous plaît`, `s'il te plaît`, `please`, `주세요`, even glued:
  `물주세요`, `커피좀주세요`, `좀`), `c'est` / `it's` (as a whole: `it` or `vous` alone
  fails), a Korean
  polite ending said apart (`커피 이에요`; glued ones too: `사과예요`), a
  counter after a number (`일곱 개`, `두 시간`), and the answer's own word
  said again (`personne personne`, `네 네`). Any other word fails the answer:
  `il est beau` for `beau`, `personne travaille` or `personne sympa` for
  `personne`, `sept et demi` or `dix sept` for `sept`, `커피 빼고요` for
  `커피`, `7 %` for `sept`. More than twelve extra words are not an answer.
  A learner who says more answers again. A
  negative answer may open with `non` / `no`, said once or repeated, after a
  hesitation (`Euh, non, pas bon`, `Um, no, no`). A `네` that opens an
  answer is "yes" (`네, 일곱` for `일곱`); known ambiguity: `네 시간` passes
  for the card `네`, `네 다섯` for `다섯`.
- **Known limit: the tolerance can hear another card's word.** A close word
  of four letters or more passes (`듣어요` for `듣다`), and so may a real
  word one sound away; a card should not hold two answers that close.
- **Negations.** A negation the answer has must be heard, one it does not
  have fails it (`pas beau` for `beau`, `안 좋아요` for `좋아요`, a glued
  `안가요` for `가요`); the card `안` is heard alone (`안먹어요` fails it), and a reversing prefix too (`impossible`, `unhappy`,
  `inintéressant`, `불가능`). A French `ne` may be dropped when another word
  carries the negation (`c'est pas bon`), never when it is the only one
  (`je peux venir` is not `je ne peux venir`). Known ambiguity: `j'ai que
  deux euros` is refused for `je n'ai que deux euros`.
- **Elisions and contractions.** An elision of the answer must be heard
  (`accord` is not `d'accord`); the article `l'` alone may be left out
  outside grammar cards (`eau` for `l'eau`), and only an article elision is
  dropped when the answer has none (`d'eau` for `eau`, never `m'aider` for
  `aider`, `d'où` for `où` or `d'ici` for `ici`). Known ambiguity: `c'est personne` passes for `personne`. English contractions read as
  their full words (`you're` = `you are`; `'s` and `'d` match `is`/`has` and
  `would`/`had`, `'s` only after a pronoun or a question word; `let's` is
  `let us`; dictation's `your welcome` is `you're welcome`). Known
  ambiguity: `my sister is car` passes for `my sister's car`.
- **Numbers** match by value, in figures or in the same language and series
  (`7`, `sept`; `17`, `dix-sept`, `dix sept`), with no spelling tolerance:
  `seven` is not `sept`, Sino-Korean `칠` is not native `일곱`, `eighth` is
  not `eight`, `13` is not `trois`. Only a well-formed number adds up (`un
  deux` is not `trois`, `four twenty` is not `eighty`); a thousands
  separator is read as such (`2,000` is `2000` in English and Korean,
  `2.000` elsewhere). A Korean number takes its counter and particles
  (`일곱개`, `7시예요`, `하나만`, `둘씩`; `백만` stays a million). A Korean
  number that is also an everyday word matches only itself: a bare `네` is
  "yes", `네 개` is `넷` (four), not the card `네`.
- **Korean verbs.** A dictionary verb is heard in its polite, formal or
  honorific form, contracted or irregular (`맛있어요`, `마셔요`, `와요`,
  `바빠요`, `들어요`, `도와요`, `도와주세요`, `갑니다`, `가세요`, `만듭니다`,
  `공부를 해요`, `배가 고파요`), the honorific verbs included (`주무세요` for
  `자다`, `드세요` for `먹다` and `마시다`, both right, `계세요` for `있다`), never with the wrong vowel
  (`먹아요`). A form another verb shares is left out
  (`삽니다` and `사세요` are `사다`, not `살다`), and `르` and `ㅎ` verbs are
  not covered.

So a negative meaning belongs in its own answer, never in an annotation.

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
article card copy is pending native review.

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
negation prompt are pending native review.

The English module's plural exercise instruction explicitly asks for the
plural **when one exists**, and otherwise asks the learner to repeat the
uncountable form. It uses `grammar.drill.plural_en_uncountable`; the shared
`grammar.drill.plural` instruction stays generic for the other languages.
In `starter-food`, `water` and `kimchi` stay eligible for the plural drill
and keep their form. The example “Kimchi is delicious!” uses the name of the
food in general. The catalog serving sense of `coffee` requires `coffees`.
The quiz expects the same forms in writing and by voice. The clarified
FR/EN/KO UI prompt leaves the rule's prerequisites, minimum known words,
and authored vocabulary senses intact. The Korean copy remains pending
native review.

## Korean A1 subject and object particles

Check the subject, object and topic forms when an eligible pronoun
appears in a particle lesson. The subject/object lesson uses `저` from
`starter-greetings`. The drills expect `제가` for the subject and `저를`
for the object. The topic lesson uses `저는`.

The revised French and English explanations and the Korean worked
example “제가 할게요.” are pending native review.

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
