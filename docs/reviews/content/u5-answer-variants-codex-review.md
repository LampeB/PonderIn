> Historical record, kept in French.

# Relecture Codex — u5-answer-variants (lot 5, V1-09)

- Unité : saisie stricte des réponses écrites et variantes déclarées (`accept`) dans `assets/seed/vocab/lang/{fr,en,ko}.json`.
- Auteur : Claude. Relecteur : Codex (codex-cli 0.172.0, lecture seule), le 4 décembre 2026, sur le commit 09f319d.
- Références : programme de l'Institut King Sejong, niveau 1 (ko) ; CECRL A1, lexique (fr, en) ; [ADR du 4 décembre](../../decisions/2026-12-04-word-forms-edits-and-due-day.md).

## Rapport brut

1. **Important — `lib/presentation/providers/quiz/quiz_provider.dart:572`.** Les variantes `accept` sont ajoutées à `answerWords`, liste aussi affichée au verso et dans les corrigés, contrairement au contrat « leave the displayed answer unchanged ». Exemple : carte `bonjour → hello`, réponse `hola` → corrigé obtenu `hello / hi` → corrigé attendu `hello`. Séparer les formes affichées des formes acceptées par le validateur et ajouter un test de session seedée couvrant affichage et validation.

2. **Important — `lib/core/utils/answer_validator.dart:249, 346`.** La suppression d’article est aveugle à la nature grammaticale. Exemple : carte `하다 → faire`, saisie `le faire` → acceptée → refusée attendue (`le` est ici un pronom objet, pas un article). Même risque avec `a drink` pour `to drink`. Restreindre cette tolérance aux noms et articles compatibles, à partir de métadonnées ou de formes explicitement déclarées ; ajouter ces cas négatifs aux tests.

3. **Important — `lib/core/utils/answer_validator.dart:282, 285`.** La clé supprime indistinctement espaces et tirets, ce qui recrée des faux positifs sémantiques. Exemple : `잘 못했어요` → acceptée pour `잘못했어요` → refusée attendue ; les deux formes opposent « ne pas avoir bien réussi » à « avoir mal fait ». Autres collisions : `now here`/`nowhere`, `re-sign`/`resign`. Préserver les frontières lexicales porteuses de sens et ne tolérer les séparateurs omis que dans les formes explicitement autorisées ; les tests actuels ne couvrent pas ces paires minimales.

4. **Important — `lib/core/utils/answer_validator.dart:346`.** L’article est détecté avant la normalisation des apostrophes et des espaces. Exemple : `leau` pour `eau` → refusée → acceptée attendue : `l’eau` est déjà une forme article tolérée et l’ADR tolère l’apostrophe oubliée. `de  la viande` pour `viande` échoue de même. Normaliser les séparateurs pertinents avant de reconnaître l’article, sans réintroduire la suppression aveugle du constat 2 ; ajouter des tests combinant article, apostrophe omise et espaces.

5. **Important — `lib/core/utils/answer_validator.dart:313-321`; `assets/seed/vocab/lang/en.json:1139`.** Le traitement de `to` est syntaxique plutôt que grammatical. Exemple : `to watch` pour `to see / watch` → refusée → acceptée attendue ; le `to` commun du premier membre n’est pas propagé au second. Inversement, `school` pour une réponse personnelle `to school` → acceptée → refusée attendue, bien que `to` soit une préposition. Porter explicitement le statut d’infinitif ou déclarer `to see / to watch`, et tester les deux sens.

6. **Suggestion — `assets/seed/vocab/lang/fr.json:50,126,605`; `assets/seed/vocab/lang/en.json:203`.** Des variantes A1 très usuelles restent absentes. Exemples : `je t’en prie` → refusée pour `de rien` → acceptée attendue ; `j’ai compris` / `I understand` → refusées pour `d’accord / compris` / `okay / got it` → acceptées attendues ; `mauvaise` → refusée pour `mauvais (au goût)` → acceptée attendue. Les déclarer et étendre le test de matrice.

7. **Suggestion — `assets/seed/vocab/lang/ko.json:57,88,151`.** Des formes polies usuelles sont omises sans qu’un registre formel soit imposé. Exemples : `고마워요` pour `감사합니다`, `죄송해요` pour `죄송합니다`, `만나서 반가워요` pour `반갑습니다` → refusées → acceptées attendues. Les déclarer, de façon cohérente avec `알겠어요` déjà accepté.

Décompte : **0 Bloquant, 5 Important, 2 Suggestion.**

Note du relais : Codex n'a pas pu lancer git (bac à sable sous un autre utilisateur Windows) et a travaillé sur le diff et les fichiers complets fournis ; les lignes correspondent à 09f319d.

## Réponse de l'auteur

Les sept constats sont retenus.

1. `QuizCard` sépare `answerWords` (affichés au verso et dans les corrigés) de `declaredAnswers` (acceptés seulement) ; `acceptedAnswers` réunit les deux pour l'écrit, la voix et les indices de reconnaissance. Deux tests d'écran sur un mot de départ : `예` est accepté pour `네`, et un corrigé ne montre jamais `예`.
2. La catégorie du concept (`category` du registre) passe au validateur : l'article en tête n'est toléré que pour `nom`, `lieu` et les mots de l'apprenant (sans catégorie). `le faire` et `a drink` sont refusés (tests).
3. Les séparateurs (espace, apostrophe, tiret, « = ») de la réponse peuvent être omis mais jamais ajoutés : `안녕히가세요` passe, `잘 못했어요`, `now here` et `re-sign` sont refusés (tests). La tolérance de l'ADR (« = » et « ' » oubliés) est conservée.
4. L'article est reconnu après normalisation des apostrophes et des espaces, sur le texte avant retrait des accents (« là-bas » garde son « là ») ; un « l » collé devant voyelle ou h (`leau`) compte comme article à l'apostrophe oubliée, côté saisie seulement. `leau` et `de  la viande` passent ; `bas` pour `là-bas` et `ait` pour `lait` sont refusés (tests).
5. « to » n'est retiré, de la saisie comme de la réponse, que pour un `verbe` anglais : `to watch` passe pour `to see / watch`, `school` est refusé pour `to school` sans catégorie (tests).
6. Ajoutés : `je t'en prie`, `j'ai compris`, `mauvaise`, `I understand`.
7. Ajoutés : `고마워요`, `죄송해요`, `미안해요`, `만나서 반가워요`, `반가워요`.

La matrice V1 vérifie toujours que chaque forme est nouvelle, déclarée une fois et ne répond à aucun autre concept de sa liste.
