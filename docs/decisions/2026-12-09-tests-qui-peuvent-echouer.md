---
status: accepted
date: 2026-12-09
owners: [Thomas]
supersedes: []
---

# Décision — un contrôle CI refuse les tests Dart qui ne peuvent pas échouer

## Contexte

Le recensement du 9 décembre 2026 a trouvé 8 tests Flutter sur 1 593 qui ne
prouvaient rien ou presque, dont un `expect(true, true)` et deux tests sans
aucune vérification. La [PR 118](https://github.com/LampeB/PonderIn/pull/118)
les a retirés ou renforcés. Rien n'empêchait d'en réintroduire. Thomas a
choisi, le 9 décembre, une règle CI dans une PR séparée.

## Décision

`tool/check_empty_tests.py` tourne à chaque PR (job `PR / Flutter quality`)
sur `test/` et `patrol_test/`. Il échoue dans deux cas :

- un test (`test`, `testWidgets`, `patrolTest`, `isolatedPatrolTest`)
  n'appelle aucune vérification (`expect`, `expectLater`, `expectAsync…`,
  `verify…`, `fail`,
  attente Patrol, ou une fonction d'aide dont le corps en contient une), ce
  qui couvre les tests vides. Un matcher seul (`throwsA` hors d'`expect`) ne
  compte pas, ni une fonction locale que le test ou la fonction d'aide
  n'appelle pas ; un corps donné par son nom (`test('x', aide)`), ou une
  fonction passée par son nom (`cas.forEach(aide)`, `run(onDone: aide)`,
  `map(aide<String>)`), est lu comme un appel
  de `aide` ;
- un fichier de ces dossiers, test ou fonction d'aide, même dans du code
  jamais lancé, contient une vérification toujours vraie : `expect(true, …)`,
  `expect(false, …)`, `expect(null, …)`, ou `expect(x, x)` quand `x`
  n'appelle rien (les parenthèses autour d'une valeur n'y changent rien).

Aucune liste d'exceptions. Un test qui ne passe pas reçoit une vraie
vérification ou disparaît.

## Conséquences

- Sur `main` au 9 décembre (après la PR 118), aucun test n'est signalé. Sur
  le commit d'avant (`183d3e1`), le contrôle trouve les trois cas sans
  vérification ou toujours vrais du recensement.
- Le script lit le Dart par motifs et appariement de crochets, pas avec
  l'analyseur Dart : une forme rare qu'il ne sait pas lire donne une fausse
  alerte (réécrire le test sous une forme courante) ou passe inaperçue
  (reste à la relecture).
- Limites assumées, pour éviter les fausses alertes : une fonction d'aide est
  reconnue par son nom seul ; un test qui ne vérifie qu'un faux objet, ou une
  valeur sans intérêt (`isNotNull` sur un champ jamais nul), n'est pas
  repéré et reste à la relecture ; une vérification dans une closure
  anonyme passée à une autre fonction compte, que celle-ci la lance ou non.
- Les tests Deno, SQL et Python ne sont pas concernés (0 cas au recensement).

## Références

- Règle : [écrire les tests §1.4](../tests/writing-tests.md#14-rules).
- Script et tests : `tool/check_empty_tests.py`, `tool/test_check_empty_tests.py`.
