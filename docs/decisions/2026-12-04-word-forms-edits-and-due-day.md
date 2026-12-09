---
status: accepted
date: 2026-12-04
owners: [Thomas]
supersedes: []
---

# Décision — Forme des mots, mot modifié et échéance à la journée

## Contexte

Les tests par comportement du lot B
([plan](../plans/2026-12-02-tests-by-behaviour.md)) ont posé trois questions
que le code ne tranchait pas :

- un mot collé en forme décomposée (é écrit e + accent) est enregistré tel
  quel, puis le même mot tapé normalement est refusé au quiz (WORD-04) ;
- quand un mot est modifié, sa progression n'a pas de règle écrite
  (WORD-08) ; aujourd'hui la variante garde son identifiant, donc sa
  progression ;
- une carte est due à l'heure exacte prévue, pas dès le début de sa journée
  (SRS-02).

Thomas y a répondu le 4 décembre 2026 :

> oui de manière générale il faut normaliser pour eviter au maximum les
> soucis lié a des standard différents, et si pas exemple on oublie un "="
> c'est ok, pareil pour "'"
>
> si on edit un mot on edit sa progression et on retire celle du mot aavnt
> edit pour ne pas polluer les datas
>
> les due date sont sur la journée, ce qui fait que techniquement un mec
> pourrait faire un a 23h30, et un a 00h01 et enchaine deux jours mais c'est
> ok, on accepte

## Décision

1. **Forme des mots.** Les mots sont normalisés pour éviter les écarts de
   standard : forme Unicode (NFC) et variantes d'apostrophe (’ et '). Dans
   une réponse, un « = » ou un « ' » oublié est toléré. Le reste de la
   ponctuation est à confirmer avec Thomas dans la PR de correction.
   **Remplacé le 7 décembre 2026** (décision de Thomas : « on accepte que
   les réponses exactes telles qu'on les verrait dans le dico ») : à
   l'écrit, apostrophes, tirets et espaces sont exigés comme dans la forme
   du dictionnaire, et « = » n'est plus un séparateur ; la forme Unicode,
   les variantes d'apostrophe et de tiret, la casse, les accents et la
   ponctuation restent normalisés.
2. **Mot modifié.** Modifier un mot modifie sa progression, et la
   progression de l'ancienne forme est retirée pour ne pas polluer les
   données. Deux lectures restent à départager avec Thomas avant la
   correction : la progression suit le mot modifié, ou la nouvelle forme
   repart de zéro.
3. **Échéance.** Une carte est due dès le début de sa journée. Qu'un
   apprenant révise à 23 h 30 puis à 0 h 01 et enchaîne deux jours est
   accepté.

## Précision de Thomas du 4 décembre 2026

Thomas a tranché le même jour les deux lectures du point 2 :

> un mot modifié faut le considéré comme un mot supprimé puis l'ajout d'un
> nouveau mot, donc on oublie l'ancien et on repart de zéro sur le nouveau

Un mot modifié compte donc comme un mot supprimé puis un nouveau mot
ajouté : la progression de l'ancienne forme est retirée et la nouvelle forme
repart de zéro. La correction de WORD-08 suit cette lecture.

## Conséquences

- V1-09 garde la normalisation Unicode et des apostrophes parmi les
  tolérances documentées ; la tolérance du « = » et du « ' » oubliés est
  retirée le 7 décembre 2026 (voir le point 1).
- WORD-04 (défaut connu) et SRS-02 (partiel) se corrigent dans des PR qui
  touchent `lib/`, présentées à Thomas avant ; leurs tests passent alors à
  la règle cible. WORD-08 reçoit son test avec la correction.

## Suivi du 5 décembre 2026

Avec l'accord de Thomas de poursuivre vers les seuils de tests, le test de
WORD-08 est écrit avant la correction : il enregistre le comportement actuel
en défaut connu (la paire modifiée garde la progression de son ancienne
forme) et s'inversera avec la correction. Le même jour, Thomas a laissé
choisir le lot : la correction de WORD-08 va au lot V1-08, celle de
WORD-04 (normalisation à l'enregistrement) est une suite de V1-09.

## Suivi du 6 décembre 2026

Thomas a choisi de corriger SRS-02 dans la PR 3 du
[plan des 90 %](../plans/2026-12-06-behaviour-coverage-90.md) : les cartes
dues, leurs compteurs et les statistiques de liste comptent toute carte
prévue avant le début du lendemain (`lib/core/utils/due_day.dart`).

## Suivi du 9 décembre 2026

Le début du lendemain est calculé en Dart puis passé à SQLite comme une
valeur, pour toutes les cartes dues et leurs compteurs. Avant, les compteurs
le demandaient à SQLite avec `'localtime'`, que le SQLite livré avec Windows
renvoie vide : sur un PC Windows, `flutter test` ne trouvait alors aucune
carte due (8 flows en échec). Un compteur ouvert passe au nouveau jour à sa
prochaine lecture périodique. Thomas a choisi cette correction le 9 décembre.
Test : `test/integration/smart_lists_test.dart` (aucune requête ne demande
l'heure locale à SQLite).

## Références

- [Catalogue des comportements](../tests/behaviours.md) : WORD-04, WORD-08,
  SRS-02.
- [Plan V1 hors ligne](../plans/2026-11-29-offline-v1.md) : V1-08, V1-09.
- Tests : `test/flows/word_change_flow_test.dart`,
  `test/integration/progress_repository_test.dart`.
