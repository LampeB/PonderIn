---
status: accepted
date: 2026-12-05
owners: [Thomas]
supersedes: [2026-12-01-review-before-github.md] # en partie : compte rendu non vérifié par machine, liste des checks requis
---

# Décision — un tableau de revue vérifié par la CI sur chaque PR

> **Remplacée en partie** le 8 décembre 2026 par la
> [décision des deux passes propres](2026-12-08-two-clean-passes.md) : deux passes
> propres de suite sur la tête, huit verdicts chacune, vérifiées par le script.
> `PR / Review report` est désormais un check obligatoire de `main`.
> Depuis le 9 décembre, une PR n'a qu'un seul cycle : un second `P1` (retour
> à `P1`) est refusé par le check.

> **Remplacée en partie** le 5 décembre 2026 par la
> [décision `pull_request`](2026-12-05-review-table-pull-request.md) : le check
> tourne sur `pull_request`, une PR peut modifier le workflow qui la juge, et
> le check tourne aussi sur sa propre PR.

## Contexte

Depuis le [1er décembre](2026-12-01-review-before-github.md), la boucle des
quatre relecteurs se fait avant GitHub et GitHub ne vérifie que la CI. Rien
n'empêche donc une fusion sans revue. Le 5 décembre, une lecture des 40
dernières PR fusionnées montre que plus d'un tiers n'ont aucun verdict
consigné dans leur description, dont des PR qui changent un comportement.

## Décision

Décision de Thomas du 5 décembre 2026 : **aucune PR ne part sans un tableau
de revue renseigné qui montre qu'on peut fusionner**, et la CI le vérifie.

- Le tableau est dans la description de la PR : une ligne par relecteur (et
  par moteur), une colonne par passe, une cellule `X,Y,Z` par rapport, où X est
  le nombre de Bloquants, Y le nombre d'Importants et Z le nombre de
  commentaires non bloquants (Suggestions).
- Le check `PR / Review report` (workflow `review-report.yml`, script
  `tool/check_review_report.py`) échoue si le tableau manque ou est mal formé,
  si la dernière colonne ne porte pas le SHA de la tête de la PR, ou si elle
  contient un Bloquant ou un Important.
- Aucune exemption, petites PR comprises.

Mise en forme de la consigne « une ligne par reviewer, une colonne par
itération » : chaque moteur a ses lignes, et la colonne d'une passe `P<k>`
regroupe les itérations `2k-1` (Codex) et `2k` (Claude) de la numérotation
existante. Codex peut ne pas être lancé sur une passe (`-` sur ses quatre
lignes), comme le permet déjà « Revue Codex et Claude » ; les quatre lignes
Claude sont toujours renseignées. Thomas a confirmé cette mise en forme (une
colonne par passe) le 5 décembre 2026. Le check ne vérifie pas qu'un
nouveau cycle (retour à `P1`) a été autorisé : c'est un risque accepté, la PR
devant le dire en clair.

## Conséquences

- Tout nouveau commit, mise à jour depuis `main` comprise, fait échouer le
  check jusqu'à une nouvelle passe consignée sur la nouvelle tête.
- Le check ne prouve pas que les agents ont tourné : il vérifie que le
  compte rendu existe, qu'il est à jour et qu'il autorise la fusion.
- Le workflow tourne sur `pull_request_target` avec le code de `main` : une PR
  ne peut pas modifier le script ni le workflow qui la jugent. La PR qui
  introduit ce check n'est donc pas contrôlée par lui ; son tableau est vérifié
  en local avec le même script.
- Une PR peut en revanche ajouter un workflow dont un job porte le même nom ;
  tout ajout ou changement sous `.github/workflows/` doit donc être relu. Un
  ruleset « Require workflows to pass » sur `main` fermerait ce trou.
- Thomas ajoute `PR / Review report` aux checks obligatoires de `main` une fois
  le workflow fusionné. Tant que ce n'est pas fait, le check n'est qu'indicatif.

## Références

- [Validation des pull requests](../pr-validation.md), section « Tableau de revue ».
- [`tool/check_review_report.py`](../../tool/check_review_report.py) et ses tests
  [`tool/test_check_review_report.py`](../../tool/test_check_review_report.py).
