---
status: accepted
date: 2026-11-29
owners:
  - Thomas
supersedes: []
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

- de la documentation : un fichier sous `docs/` ou un fichier `*.md` à la
  racine, sauf les documents de gouvernance (`docs/decisions/`,
  `docs/pr-validation.md`, `AGENTS.md`) ;
- ou une suppression pure sous `lib/`, `test/`, `patrol_test/` ou
  `test_data/`.

Une telle PR demande **une seule relecture indépendante propre** au lieu de
quatre profils et deux passes. Les huit checks CI obligatoires, les
conversations résolues, le statut du propriétaire et l'approbation du bot
restent exigés. Le bot vérifie lui-même la liste des fichiers ; la PR ne
déclare pas son éligibilité.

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

## Références

- [Validation des pull requests](../pr-validation.md)
- [Convergence des revues](2026-11-22-pr-validation-convergence.md)
- `tool/approve_validated_pr.py`, `tool/test_approve_validated_pr.py`
