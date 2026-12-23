# Cross-review of all V1 content texts

- Unit: `v1-full-cross-review`, every V1 content text in French, English and
  Korean: 111 vocabulary concepts (words, accepted forms, examples, notes), 13
  grammar rules with their lessons and the forms the engine expects, 5 Level 0
  clusters and the texts of their course, list names and descriptions, drill
  instructions.
- Author: Claude, which also read everything again before the corrections.
- Reviewer: Codex (codex-cli 0.172.0, read-only), 23 December 2026.
- References: King Sejong Institute curriculum, level 1, and Revised
  Romanization of Korean (ko); CEFR A1 (fr, en).
- Not covered: the interface texts outside the `seed.`, `grammar.` and
  `script.` keys, and the de, es, it and ja layers. Every key under these three
  prefixes is covered, the buttons and labels of the grammar and Level 0
  screens included.

## Passes

| Pass | Commit | Read by Codex | Findings (Important) |
|---|---|---|---|
| 1 | a5afb44 | all the texts except those of pass 5, in five parts | 24 lines, 4 of them in the discarded part |
| 2 | 9b30d8c | the texts changed after pass 1, the forms of the 13 rules, and the discarded part again | 6 |
| 3 | 549eda9 | the two texts changed after pass 2 and one reason not to apply a finding, given in the prompt | none |
| 4 | after e22ed3f | the texts added during the review of the pull request, given in the prompt: have and has in a lesson page and in the expected forms, photos in the expected forms | 2, on the two languages of the lesson page; the replacement texts of Codex were taken word for word |
| 5 | after 16675f8 | the 20 texts of the Level 0 course (`script.*`), left out until then, and the Korean note of `bonne-nuit`, made as precise as the English one, given in the prompt | none |

In pass 1, the part with the first 36 concepts (greetings, numbers and time)
was discarded: three of its four findings quoted sentences that are not in the
files. In pass 2 Codex copied the three examples of each of these concepts,
and the 108 copies match the files.

## Corrected

Found by Claude:

| Text | Before | After |
|---|---|---|
| `manger`, example (ko) | 아침 빵 먹어요. ("morning bread") | 아침에 빵을 먹어요. |
| `etudier`, example (ko) | 아침 공부해요. | 아침에 공부해요. |
| `mauvais-au-gout`, notes | maseopda | madeopda (맛없다 is said [마덥따]) |
| `grammar.drill.particle_variant` (fr) | "la particule de objet" once assembled | "la particule d'objet" |
| `particule-theme-eun-neun`, lesson (fr) | "Comparez", the lesson says "tu" | "Compare" |

Found by Codex:

| Text | What was wrong |
|---|---|
| `kimchi`, notes | romanization is gimchi; not always cabbage, nor at every meal |
| `restaurant`, notes | 식당 is any restaurant, not only simple Korean food |
| `ko-de-possession`, example (ko) | "my" was missing: 제 친구의 책 |
| `bonne-nuit`, notes of the French word | also said when parting late at night |
| 아저씨 (Level 0) | a middle-aged man, not any man |
| `seed.list.starter-ko-particles.desc` | not every Korean sentence has a particle |
| `grammar.drill.spoken_particle` (fr) | did not say to choose the right form |
| `en-present-3sg-s`, description, explanation, lesson, expected forms | be and have are irregular; the exercise expected "haves" |
| `en-plural-s-es`, description, explanation, lesson, expected forms | not every noun in -o takes -es; the exercise expected "photoes" |

## Not applied, then accepted by Codex

Findings of pass 1, whose reasons Codex accepted in pass 2:

- `ecole`, 우리 학교 for "my school": it is the natural phrase; the note now
  explains it.
- `rue-chemin`, gender tag f for "rue / chemin": a word with " / " is never
  used in an article drill, and the tag is never shown.
- `negate_en_first_person`, `negate_fr_first_person`, "you may leave out I":
  the exercise accepts the verb form alone; the lessons teach the sentence.
- 한국 = Korea: everyday meaning; the note of `coree` says "(South) Korea".
- `en-plural-s-es`, time stays time: the concept taught is uncountable.
- `donnez-moi-s-il-vous-plait`, "please give me…": the ellipsis marks the
  missing object, and the example has it.

Accepted in pass 3:

- `je-moi-forme-humble`, "(humble)" on the French and English cards: it
  describes the Korean word to find, 저 and not 나.

Raised while the pull request was reviewed, not applied:

- `mauvais-au-gout`, "madeoptta" instead of "madeopda" (one Codex reviewer of
  the code, on 9a5cfc4): 맛없다 is said [마덥따], but the Revised Romanization
  does not write a consonant that becomes tense, as in 압구정 Apgujeong or
  낙동강 Nakdonggang ([National Institute of Korean
  Language](https://www.korean.go.kr/front_eng/roman/roman_01.do), section
  3(1)). The other notes follow the same rule: 식당 sikdang, 학교 hakgyo.

## Limit

Two models can share the same mistake. No native speaker has read these texts.
