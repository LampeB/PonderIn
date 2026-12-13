> Historical record, kept in French.

# Relecture Codex — u7-pilot-lessons (lot 6)

- Unité : `lesson_pages` et quick-checks fixes de `particule-theme-eun-neun` (base fr, en), `fr-articles-le-la` (base en, ko) et `en-articles-a-an` (base fr, ko).
- Auteur : Claude. Relecteur : Codex (codex-cli 0.172.0, lecture seule), le 4 décembre 2026, sur le commit 78e6119.
- Références : Institut Sejong, Sejong Korean 1 (은/는 introduit avec l'auto-présentation et 이에요/예요) ; CECRL A1 pour les articles fr et en.

## Rapport brut

### `ko/particule-theme-eun-neun`

- P1 — Mineur : `저` est une forme humble de « je », pas seulement une « forme polie ». Corriger les détails FR/EN en « forme humble (polie) » / “humble (polite) form”. La traduction française peut aussi neutraliser le genre : « Je suis étudiant·e. »
- P2 — Mineur : « dernière lettre » est imprécis ; le choix dépend de la présence d'un 받침 dans la dernière syllabe.
- P3 — OK : une seule réponse correcte (`친구는`), index et feedback justes ; distracteur plausible.
- P4 — OK : emploi thématique et valeur contrastive correctement introduits ; exemple naturel.
- P5 — Mineur : pas d'espace avant `?` dans la phrase coréenne intégrée au texte et au feedback FR. Employer `화장실___ 어디예요?` et `화장실은 어디예요?`.

### `fr/fr-articles-le-la`

- P1 — OK.
- P2 — OK.
- P3 — Bloquant : le premier check arrive avant l'enseignement de `l'` ; le paradigme n'est donc pas complet. Déplacer l'actuelle P4 avant cette page. Le prompt donne aussi directement le genre de `pomme`, donc la réponse est immédiate. Remplacer par un nom déjà enseigné sans révéler son genre, par exemple `gare` : `Which phrase is correct?` / `어느 표현이 맞습니까?`, avec `le gare` et `la gare`.
- P4 — OK sur le fond ; à placer avant le premier check.
- P5 — Important : le prompt révèle à la fois le genre et le h muet, ce qui donne mécaniquement `l'hôtel`. Retirer ces indices, par exemple : `Complete the sentence: ___ hôtel est près de la gare.` / `빈칸에 알맞은 것을 고르십시오: ___ hôtel est près de la gare.` Corriger aussi `어느 것이 맞을까요?` en `어느 것이 맞습니까?` (합니다체 des consignes).

### `en/en-articles-a-an`

- P1 — Important : « a sert pour tout » et `같은 관사를 씁니다` sont faux ou ambigus : le choix entre `a` et `an` ne dépend pas du genre, mais dépend du son initial. Corriger en « Il n'y a pas de genre grammatical : le choix entre a et an ne dépend pas du genre. » / « 영어 명사는 문법적 성이 없으므로 관사 선택은 성에 따라 달라지지 않습니다. »
- P2 — OK : `an orange juice` est recevable comme portion commandée.
- P3 — Mineur : consigne coréenne en 해요체 (`맞을까요?`). Employer `어느 문장이 맞습니까?`.
- P4 — OK : opposition `an hour` / `a university` exacte.
- P5 — OK : dénombrable / indénombrable, exemple et traductions naturels.
- P6 — Mineur : même écart de registre ; `어느 질문이 맞습니까?`.

Décompte : 16 pages relues — 8 OK, 8 avec problème : 1 bloquant, 2 importants, 5 mineurs.

## Réponse de l'auteur

Toutes les corrections sont appliquées, sauf une :

- **Bloquant, le/la** : la page sur `l'` passe avant les checks. Le premier check porte sur `gare` sans donner son genre (vu à la page précédente avec son article), le second sur une phrase entière (`___ hôtel est près de la gare.`) sans indice de genre ni de h muet.
- **Importants** : appliqués tels que proposés.
- **Mineurs** : `저` présenté comme forme humble et polie ; « dernière syllabe » au lieu de « dernière lettre » ; aucune espace avant le `?` des phrases coréennes citées dans le texte français ; consignes coréennes en 합니다체.
- **Non retenu** : « étudiant·e ». La traduction reprend celle de l'exemple travaillé de la règle (« Moi, je suis étudiant. ») et l'écriture inclusive n'est pas employée dans le contenu.
