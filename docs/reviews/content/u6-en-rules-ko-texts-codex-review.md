> Historical record, kept in French.

# Relecture Codex — u6-en-rules-ko-texts (lot 4)

- Unité : textes coréens des quatre règles anglaises (`assets/seed/grammar/en/rules.json`).
- Auteur : Claude. Relecteur : Codex (codex-cli 0.172.0, lecture seule), le 4 décembre 2026, sur le commit 3363345.
- Références : CECRL A1 (grammaire anglaise), Institut Sejong débutant 1 (합니다체 pour les consignes, 해요체 pour les exemples).

## Rapport brut

Relecture terminée en lecture seule : 25 champs contrôlés, 17 OK et 8 corrections proposées. Aucun problème bloquant.

| Règle | Champ | Verdict |
|---|---|---|
| `en-articles-a-an` | `title.ko` | OK |
|  | `description.ko` | **Important** — formulation redondante et mal construite : « 명사 앞에는 자음 소리 앞에서 ». Proposer : `단수 셀 수 있는 명사 앞에서는 자음 소리 앞에 a를, 모음 소리 앞에 an을 씁니다.` |
|  | `explanation.ko` | **Mineur** — exact dans l'ensemble, mais préférer la terminologie `단수 셀 수 있는 명사` et compléter les parenthèses. Ex. : `단수 셀 수 있는 명사 앞에는 a나 an을 씁니다. … a university(‘유’ 소리로 시작). … an hour(h는 묵음).` |
|  | `worked_examples[0..2].translations.ko` | OK — `책 한 권`, `사과 한 개`, `커피 한 잔 주세요.` |
| `en-present-3sg-s` | `title.ko` | **Mineur** — `현재 시제` ne distingue pas explicitement le présent simple. Proposer : `단순현재와 3인칭 단수 -s` ou `현재형과 3인칭 단수 -s`. |
|  | `description.ko` | OK |
|  | `explanation.ko` | **Mineur** — remplacer `현재 시제에서` par `단순현재에서`. Préférer `철자 규칙:` à `철자:`. Le reste est exact et naturel. |
|  | `worked_examples[0..2].translations.ko` | OK — `저는 아침에 일해요.`, `그녀는 아침에 공부해요.`, `제 친구는 학교에 가요.` |
| `en-negation-dont` | `title.ko` | OK |
|  | `description.ko` | OK |
|  | `explanation.ko` | **Important** — « 본동사 끝의 -s를 뺍니다 » est pédagogiquement faux pour `-es` et `-ies` : *studies → doesn't study*, non *studie*. Proposer : `he, she, it 뒤에서는 doesn't를 쓰고 본동사는 원형으로 씁니다.` |
|  | `worked_examples[0..3].translations.ko` | OK |
| `en-plural-s-es` | `title.ko` | **Mineur** — ordre peu naturel. Proposer : `복수형: -s / -es`. |
|  | `description.ko` | **Mineur** — préciser les noms concernés. Proposer : `대부분의 명사에는 -s를 붙입니다. -s, -sh, -ch, -x, -o로 끝나는 명사에는 -es를 붙이고, 자음 + y로 끝나는 명사는 y를 -ies로 바꿉니다. 불규칙 복수형과 셀 수 없는 명사도 있습니다.` |
|  | `explanation.ko` | **Mineur** — `자음 + y로 끝나는 명사는 y를 -ies로 바꿉니다` est plus précis. La consigne finale (`말하세요`) n'est pas en 합니다체. Proposer : `두 잔을 주문할 때는 “Two coffees, please.”라고 말합니다.` |
|  | `worked_examples[0..2].translations.ko` | OK — `사과 두 개`, `세 사람`, `커피 두 잔 주세요.` |

Décompte : 25 champs — 17 OK, 0 bloquant, 2 importants, 6 mineurs.

(Les lignes d'exemples OK sont regroupées ici ; le rapport d'origine les liste une par une.)

## Réponse de l'auteur

Les 8 corrections sont appliquées.

- **Important, négation** : l'erreur venait des textes source. L'anglais (« drop the final -s from the main verb ») et le français (« retire le -s final du verbe principal ») avaient le même défaut ; ils sont corrigés dans le même lot (« keep the main verb in its base form », « garde le verbe principal à sa forme de base »).
- **Titre du présent** : `단순 현재` retenu, avec espace, forme la plus courante dans les manuels.
- **Registre** : Codex qualifie « 말하세요 » de 하십시오체 ; c'est du 해요체 honorifique. La correction vers 합니다체 reste juste.
- **Limite connue** : la règle « -o → -es » vaut pour tomato/potato, pas pour photo/piano. Elle figure telle quelle dans les textes anglais et français ; la nuance relève des leçons (lot 6/7), pas de ce lot.
