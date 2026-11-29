---
status: accepted
date: 2026-11-29
owners:
  - Thomas
supersedes:
  - 2026-11-22-pr-validation-convergence.md # en partie : PR éligibles au chemin léger
---

# Décision — chemin léger pour les PR de documentation et de suppression

## Contexte

Le nettoyage du dépôt avant la V1 se découpe en petites PR : documentation
déplacée ou marquée historique, maquettes et journaux de revue retirés,
fichiers Dart morts supprimés. Le sas général de
[validation des PR](../pr-validation.md) exige quatre relecteurs et deux
passes propres consécutives sur le même commit. La PR nº 2 n'a pas convergé en
dix passes. Appliquer ce sas à chaque PR de ménage coûte beaucoup pour un
risque faible, que la CI couvre déjà (analyse, tests, liens, politique de
chemins).

## Décision

Le 29 novembre 2026, Thomas choisit un **chemin léger** pour les PR dont
chaque fichier modifié est :

- de la documentation : `README.md`, `PROJECT_STATUS.md` ou `TESTS.md` à la
  racine, ou un fichier sous `docs/`. Un ajout ou une modification sous `docs/`
  n'est éligible que pour du Markdown ou une image (`.md`, `.png`, `.jpg`,
  `.jpeg`, `.gif`, `.webp`) ; les autres formats (HTML, SVG, scripts) ne le sont
  qu'en suppression. Restent exclus, sans tenir compte de la casse :
  `docs/decisions/`, `docs/pr-validation.md`, tout fichier d'instructions
  d'agent (`AGENTS*.md`, `CLAUDE*.md`, `GEMINI*.md`) où qu'il soit, `CODEOWNERS`
  et tout chemin dont un segment commence par `_` (configuration Jekyll) ;
- ou une suppression pure sous `lib/`, `test/`, `patrol_test/` ou
  `test_data/`.

Une telle PR demande **une seule relecture indépendante propre** au lieu de
quatre profils et deux passes. Les huit checks CI obligatoires, les
conversations résolues, le statut du propriétaire et l'approbation du bot
restent exigés. Le bot vérifie lui-même la liste des fichiers ; la PR ne
déclare pas son éligibilité.

Le relecteur unique est `pr_product_contract_reviewer` pour une PR qui ne
contient que de la documentation, et `pr_correctness_tests_reviewer` dès
qu'une suppression sous `lib/`, `test/`, `patrol_test/` ou `test_data/` est
présente ; il vérifie alors aussi la vérité de la documentation modifiée. Le
profil employé est inscrit dans la preuve.

Cette décision remplace partiellement la
[décision de convergence du 22 novembre](2026-11-22-pr-validation-convergence.md) :
la règle des quatre profils et des deux passes consécutives ne s'applique plus
aux PR éligibles au chemin léger. Elle reste entière pour toutes les autres.

Tout autre changement (code modifié ou ajouté, configuration, CI, outillage,
migrations, contenus seedés, profils d'agents, gouvernance) suit le sas
général.

## Conséquences

- `tool/approve_validated_pr.py` accepte une preuve `ponderin-light-review`
  attestée par un statut `light-v1:` et refuse toute PR dont un fichier sort
  du périmètre.
- Une PR de ménage qui doit aussi modifier une ligne de code (un import, une
  route) n'est pas éligible : la séparer, ou passer par le sas général.
- Cette PR, qui change l'outillage du sas, suit elle-même le sas général.
- Risque accepté : supprimer un test sous `test/` ou `patrol_test/` ne casse
  la CI que si un workflow le cite ou si la couverture passe sous son plancher.
  Le relecteur correction et tests doit donc confirmer, pour chaque test
  supprimé, que le comportement couvert a disparu avec le code supprimé ou
  reste couvert ailleurs ; sinon il rend un constat Important.

## Références

- [Validation des pull requests](../pr-validation.md)
- [Convergence des revues](2026-11-22-pr-validation-convergence.md)
- `tool/approve_validated_pr.py`, `tool/test_approve_validated_pr.py`
