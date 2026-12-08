---
status: accepted
date: 2026-12-05
owners: [Thomas]
supersedes: [2026-12-05-review-table-gate.md] # en partie : déclencheur pull_request_target et ses conséquences
---

# Décision — le check du tableau de revue tourne sur `pull_request`

> **Note du 8 décembre 2026** : `PR / Review report` est désormais un check
> obligatoire de `main` ; ce qu'il vérifie est fixé par la
> [décision des deux passes propres](2026-12-08-two-clean-passes.md).

## Contexte

Le check `PR / Review report` de la
[décision du tableau de revue](2026-12-05-review-table-gate.md) tournait sur
`pull_request_target`. Depuis le 2 décembre 2026, GitHub bloque ce déclencheur
par défaut sur les dépôts publics
([annonce](https://github.blog/changelog/2026-11-02-pull_request_target-blocked-by-default-december-2)).
Sa première exécution, sur la PR #93, s'est terminée en `startup_failure` sans
aucun job. Deux voies : créer une règle Actions qui autorise
`pull_request_target` pour ce workflow, ou passer sur `pull_request`, que
GitHub recommande quand le workflow n'a pas besoin de secret
([doc](https://docs.github.com/en/actions/reference/security/securely-using-pull_request_target)).

## Décision

Décision de Thomas du 5 décembre 2026 : le workflow `review-report.yml` tourne
sur `pull_request` (ouverture, push, modification de la description, réouverture).
Le job extrait la tête actuelle de la branche de base
(`github.event.pull_request.base.ref`, donc `main`) : le script et ses tests
viennent de `main`, aucun secret n'est utilisé, et le jeton reste en lecture
seule. Seules les étapes du fichier de workflow viennent de la PR.

## Conséquences

- Une PR peut modifier le fichier du workflow qui la juge, comme elle pouvait
  déjà ajouter un job du même nom. La parade reste la même : tout ajout ou
  changement sous `.github/workflows/` est relu, et un ruleset « Require
  workflows to pass » sur `main` fermerait ce trou.
- Une PR qui modifie le script est jugée par le script de `main` ; la version de
  la PR est testée par `pr-validation.yml`.
- Le check tourne aussi sur la PR qui l'a corrigé : il n'y a plus d'amorçage
  vérifié seulement en local.
- GitHub ne lance pas un workflow `pull_request` sur une PR en conflit avec
  `main` : le check ne tourne qu'une fois le conflit résolu.
- Un « Re-run » extrait la tête de `main` du moment, qui peut différer de celle
  de la première exécution.
- Aucun réglage Actions n'est nécessaire.
- Le reste de la décision du tableau de revue est inchangé. À cette date, le
  check était indicatif ; il est obligatoire sur `main` depuis le 8 décembre
  (voir la note en tête).

## Références

- [Validation des pull requests](../pr-validation.md), section « Tableau de revue ».
- [Décision du tableau de revue](2026-12-05-review-table-gate.md).
