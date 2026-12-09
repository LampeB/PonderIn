---
status: accepted
date: 2026-12-08
owners: [Thomas]
supersedes: [2026-11-28-review-corrections-and-cycles.md, 2026-11-30-codex-and-claude-review.md, 2026-12-01-review-before-github.md, 2026-12-05-review-table-gate.md] # en partie : une seule passe propre, fusion sur Claude seul, dernière colonne seule, un seul cycle par PR (aucun nouveau cycle)
---

# Décision — deux passes propres de suite sur 8, vérifiées par le script

> **Remplacée en partie** le 9 décembre 2026 par la
> [décision de la revue allégée](2026-12-09-review-by-changed-files.md) : les
> huit verdicts deviennent ceux des profils exigés par les fichiers de la PR,
> chacun sur Claude et Codex ; le reste (deux passes propres de suite, un
> cycle, dix passes) ne change pas.

## Contexte

Le 8 décembre, la PR nº 112 a failli fusionner sur une seule passe propre
(P8) venue juste après une passe qui ne l'était pas (P7). Le check
`PR / Review report` ne regardait que la dernière colonne du tableau de revue,
et la règle « deux passes propres de suite » ne reposait que sur la session.
Le même jour, la revue Codex était marquée « non lancée » alors qu'elle peut
tourner depuis le PC de Thomas.

Thomas, le 8 décembre :

- « P8 est propre mais pas P7, donc on a pas les 2 passes consécutives de
  review propre, ca ne devrait pas passer. »
- « c'est une validation qui ne demande pas d'IA normalement, tu devrais
  pouvoir avoir une règle fixe en dur, qui analyse ça via un script »
- « Cette règle est un des éléments les plus important pour notre process de
  review qui skippe la review humaine, si on a pas ça on perd en fiabilité »
- « Ca devrait être 8 sur 8, 4 claude et 4 codex »
- « un autre fil a réussi a le lancer, pourquoi toi tu peux pas ? […] va
  falloir le corriger »

Le 9 décembre, Thomas a ajouté deux choix : « oui oublions les petits tests
Dart » (les relecteurs Codex lisent sans rien lancer) et « Plus de nouveau
cycle » (un seul cycle de revue par PR, P1 à P10).

## Décision

Une PR ne fusionne qu'après **deux passes propres de suite sur sa tête, avec
huit verdicts chacune** (quatre Claude, quatre Codex). Le script
`tool/check_review_report.py`, lancé par `PR / Review report`, le vérifie sans
IA. Il refuse :

- un tableau sans les quatre lignes Codex ;
- un tableau qui n'a qu'une passe ;
- des passes qui ne se suivent pas à partir de `P1`, plus de dix passes, ou un
  second `P1` : une PR n'a qu'un cycle (choix de Thomas du 9 décembre ; les
  sessions agissent sur GitHub avec son compte, donc rien dans la PR ne
  prouverait qu'il a ouvert un cycle). Après dix passes sans deux propres de
  suite, la PR est fermée et Thomas décide ;
- une avant-dernière ou une dernière colonne qui ne porte pas le SHA de la
  tête ;
- un `-` (Codex non lancé) dans l'une des deux dernières colonnes ;
- un Bloquant ou un Important dans l'une des deux dernières colonnes ;
- un Bloquant ou un Important sur le commit de tête dans une passe plus
  ancienne : un constat sur le commit final se corrige par un
  nouveau commit, pas en relançant les relecteurs jusqu'à deux passes propres ;
- un tableau qui n'ouvre pas la description (seuls des lignes vides et des
  commentaires seuls sur leur ligne peuvent le précéder : le script
  n'interprète pas le Markdown, il échoue par défaut), qui contient du HTML
  ou qui est collé à la ligne suivante ; une autre ligne contenant
  « Relecteur » et `|`, où qu'elle soit.

`-` reste permis sur les passes plus anciennes : avant le 8 décembre, ou
depuis, une passe intermédiaire où le lanceur Codex a échoué ou n'a pas pu
démarrer. La PR en donne alors la raison, et cite en texte les Bloquants et
Importants des rapports Codex rendus, qui restent acquis.

Codex se lance depuis le PC de Thomas, par une session Remote Control
approuvée une fois par Thomas, sans son accord à chaque passe
([procédure](../pr-validation.md#codex-depuis-le-pc-de-thomas)). Le script de
lancement est versionné (`tool/codex-review.sh`) et lit les profils sur la
pointe de `origin/main` (jamais la branche relue). Chaque relecteur Codex lit
sa propre copie du commit, contrôlée séparément avant et après la passe :
si le bac à sable faiblit, un relecteur ne peut pas changer le dossier
d'un autre sans que la passe échoue.
Une session ne marque pas « Codex non lancé » sans avoir essayé. Si Codex
ne peut vraiment pas tourner, la PR attend : Thomas décide.

### Limites du script

Une exécution Codex en échec n'a pas de colonne propre : ses Bloquants et
Importants restent acquis (ils se corrigent par un nouveau commit, et la PR
les cite en texte), mais seule la session peut le respecter.

Le script lit le tableau ; il ne vérifie pas que les comptes et les SHA
écrits sont vrais : une description réécrite sans ses anciennes colonnes
échappe au script, comme des comptes faux. Il ne vérifie pas non plus qu'un nouveau commit corrige
les constats : un commit vide ou une simple mise à jour depuis `main` ne remet
pas le compte à zéro, et la PR donne pour chaque Bloquant et Important le
commit qui le corrige. Enfin, il refuse une autre ligne contenant
« Relecteur » et `|` telle qu'elle est écrite : un mot masqué par une entité
HTML ou un caractère invisible lui échappe. Le tableau qui ouvre la
description reste le seul qu'il juge. Il ne connaît pas les dates : il accepte `-` sur toute
passe sauf les deux dernières, et les huit verdicts des passes intermédiaires
restent de la responsabilité de la session.

Le check lui-même a deux limites, connues et hors de portée du script. Ses
étapes viennent de la PR (déclencheur `pull_request`, voir la
[décision du 5 décembre](2026-12-05-review-table-pull-request.md)) : une PR
qui modifie `review-report.yml` pourrait le rendre toujours vert, d'où la
relecture de tout changement sous `.github/workflows/`. Et les sessions
agissent sur GitHub avec le compte de Thomas : rien de ce qu'une PR montre
ne prouve qu'il l'a fait lui-même, d'où un seul cycle par PR. Imposer le
workflow de `main` demande un réglage du dépôt que Thomas pose ; c'est un lot
à part, qu'il décide.

Le lanceur Codex (`tool/codex-review.sh`) sort en erreur si une passe Codex
est incomplète, n'a pas lu le commit annoncé ou a changé le dossier relu :
une telle passe ne compte pas. Depuis le 9 décembre (choix de Thomas), les
relecteurs Codex lisent sans rien lancer, dans un bac à sable en lecture
seule et sans réseau, et la CI lance les tests. L'invite leur interdit de
lancer le code de la PR ; le bac à sable borne l'effet d'un manquement
(pas d'écriture, pas de réseau) sans l'empêcher.

## Conséquences

- Une PR propre au premier coup demande quand même deux passes sur le même
  commit. Une correction entre les deux remet le compte à zéro.
- La règle s'applique dès la fusion de cette décision : le script vient de
  `main`, donc toute PR ouverte est jugée avec lui.
- La session ne peut plus fusionner sur les quatre verdicts Claude seuls.
- Amorçage : avant la fusion de cette décision, `main` n'a ni le lanceur
  Codex ni le nouveau script. Pour la PR qui les apporte (et elle seule), le
  lanceur est pris au commit relu
  (`MSYS_NO_PATHCONV=1 git show <SHA>:tool/codex-review.sh`), et
  le tableau est vérifié aussi avec le script de la PR ; la sortie de ce
  contrôle est écrite dans la description de la PR, en plus du check
  `PR / Review report` qui tourne encore avec le script de `main`.

## Références

- [Processus de validation](../pr-validation.md), « Boucle de revue »,
  « Revue Codex et Claude » et « Tableau de revue ».
- `tool/check_review_report.py` et `tool/test_check_review_report.py` ; `tool/codex-review.sh` et `tool/test_codex_review.py` (lancé par la validation de PR).
- PR nº 112 : cycle 2, passes 4 et 5, première PR fusionnée après deux passes propres de suite sur 8 (avant la règle de placement du tableau, que sa description ne respecte pas).
