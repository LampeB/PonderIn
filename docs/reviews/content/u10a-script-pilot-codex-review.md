> Historical record, kept in French.

# Relecture Codex — u10a-script-pilot (lot 10a, Niveau 0)

- Unité : parcours hangul du Niveau 0 (code) et groupe pilote `basic-vowels` dans `assets/seed/script/ko.json`.
- Auteur : Claude. Relecteur : Codex (codex-cli 0.172.0, lecture seule), le 4 décembre 2026, sur le commit fadee84.
- Références : romanisation révisée du coréen (Institut national de la langue coréenne, 2000) ; programme de l'Institut King Sejong, niveau 1 ; tables Unicode des syllabes hangul (U+AC00–U+D7A3).

## Rapport brut

1. **Important — `lib/core/script/script_exercise_generator.dart:139`.** Le tirage aléatoire des 12 exercices ne garantit pas la présence des quatre formats promis, notamment assemblage et lecture de mots avec sens. Exemple : le pilote génère 35 exercices (20 QCM lettre/syllabe, 10 assemblages, 5 mots). Une permutation dont les 12 premiers sont parmi les 30 exercices hors mots produit une session sans aucun mot ni sens affiché. Correction proposée : réserver au moins un exercice de chaque type disponible avant de compléter aléatoirement jusqu'à 12. Ajouter un test qui l'affirme pour plusieurs seeds.

2. **Important — `lib/presentation/screens/script/script_practice_screen.dart:61`.** La liste d'exercices est régénérée à chaque reconstruction de `ScriptPracticeScreen`, alors que `_PracticeState` conserve son index, son score et sa réponse. En production, `seed` est nul, donc chaque génération peut changer l'ordre et le contenu de la session. Exemple : après avoir répondu à la première question, un changement de locale ou une reconstruction du provider de cours peut remplacer `widget.exercises` ; l'index `1` et le score existants sont alors appliqués à une nouvelle session. Correction proposée : mémoriser la session une fois dans un `StatefulWidget` parent, avec une seed de session stable ; ne la réinitialiser explicitement que lorsque `lang` ou `clusterId` change. Ajouter un test de reconstruction en milieu de session.

3. **Suggestion — `test/unit/script/hangul_syllables_test.dart:25`.** Les tests de RR ne couvrent qu'une fraction des finales ; ils ne vérifient pas les sons représentatifs des finales complexes. Le test de seed réutilise `HangulSyllables.romanize` comme oracle et ne peut donc pas détecter une table `_finalRr` erronée. Exemple : une régression de `ㄺ` vers `l` au lieu de `k`, ou de `ㅄ` vers `t` au lieu de `p`, passerait les tests actuels. Correction proposée : ajouter un tableau indépendant couvrant les 28 finales.

Points vérifiés sans problème : formule Unicode de composition et de décomposition ; table RR des syllabes isolées ; distracteurs QCM distincts de la réponse et dédoublonnés ; assemblages du pilote solubles avec les seuls jamo connus (ㅇ initial muet documenté) ; `ScriptBestScores.record` garde le maximum ; pas de débordement (`ListView`, `Wrap`) ; pilote correct (아이 enfant, 오이 concombre, 우유 lait, 여우 renard, 이유 raison) ; les 20 clés `script.*` présentes dans toutes les langues avec les mêmes paramètres.

Décompte : bloquant 0, important 2, suggestion 1.

## Réponse de l'auteur

Les trois constats sont retenus.

1. Le générateur réserve d'abord un exercice de chaque format disponible, puis complète jusqu'à 12 et mélange. Un test vérifie les quatre formats sur 100 graines.
2. `ScriptPracticeScreen` devient un widget à état : la séance est tirée une fois avec une graine stable, et n'est retirée que si la langue, le groupe ou la graine changent. Un test d'écran recharge le cours (avec d'autres lettres) en pleine séance et vérifie que l'exercice affiché ne change pas ; il échoue sur l'ancien code.
3. Un test indépendant couvre les 27 finales (아 + chaque finale, dans l'ordre Unicode), avec la lettre décomposée et le son représentatif attendu.
