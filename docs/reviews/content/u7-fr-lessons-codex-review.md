> Historical record, kept in French.

# Relecture Codex — u7-fr-lessons (lot 7b)

- Unité : `lesson_pages` et quick-checks fixes de `fr-present-er`, `fr-negation-ne-pas` et `fr-plural-s` (base en, ko).
- Auteur : Claude. Relecteur : Codex (codex-cli 0.172.0, lecture seule), le 4 décembre 2026, sur le commit b403f09.
- Référence : CECRL A1 (français).

## Rapport brut

Verdict : aucune réponse de check n'a un `answer` erroné.

Problème global bloquant : les 17 pages n'ont pas les champs français (`text.fr`, `example.translations.fr`, `detail.fr`, `feedback.fr`). Le guide impose `fr`, `en` et `ko` sur toute page affichée.

### `fr-present-er`

1–3. OK (2 : `너 영어 할 줄 알아?` est un 반말 naturel pour `tu` ; 3 : `j'achète` et `je me lève` corrects).
4. Mineur : les formes de `faire`, `venir`, etc. sont données sans sujets (`fais, fais, fait`). Expliciter chaque paradigme : `je fais, tu fais, il/elle fait`.
5–6. Check — OK (index 0 et 0).

### `fr-negation-ne-pas`

1–4. OK. 5–6. Check — OK (index 0 et 0) ; aucun distracteur acceptable.

### `fr-plural-s`

1. Mineur : traduction coréenne à ponctuer : `커피 두 잔 주세요.`
2. OK.
3. Important : deux points enseignés (`-eau → -x`, `-al → -aux`), un seul exemple. Scinder en deux pages, avec par exemple `Je lis les journaux le matin.` / `I read newspapers in the morning.` / `저는 아침에 신문을 읽어요.` Dire « Most nouns in -eau » plutôt qu'un énoncé absolu.
4. Important : le prompt anglais donne l'orthographe de la réponse (« three croissants »). Remplacer par “At a bakery, you order three pastries. Which sentence is correct?” / `빵집에서 빵 세 개를 주문합니다. 어느 문장이 맞습니까?`
5. Check — OK.

Décompte : 17 pages, 13 OK, 2 importants, 2 mineurs, 1 bloquant transversal.

## Réponse de l'auteur

- **Bloquant transversal, non retenu** : la phrase invoquée est la règle V0. Le gabarit V1, dans le même guide, demande les deux langues de départ des directions de la règle (règles fr : en, ko), comme pour la leçon pilote `fr-articles-le-la` déjà relue. Le guide est clarifié pour que la règle V0 ne soit plus lue comme active.
- **Importants** : appliqués. La page -eau/-al devient deux pages (« la plupart des noms en -eau », puis -al → -aux avec `Je lis les journaux le matin.`) ; le check ne donne plus l'orthographe.
- **Mineur, paradigmes** : appliqué, chaque irrégulier est donné avec je, tu, il/elle.
- **Mineur, ponctuation** : déjà présente dans le fichier (`커피 두 잔 주세요.`), rien à changer.
