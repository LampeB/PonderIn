---
status: accepted
date: 2026-12-04
owners: [Thomas]
supersedes: []
---

# Décision — La série se calcule sur l'appareil, puis se synchronise

## Contexte

La série de jours d'étude affichée (accueil, profil, statistiques) venait
seulement du profil serveur, mis à jour par la RPC `record_study_day`. L'app
enregistrait déjà chaque jour d'étude dans sa base locale, hors ligne aussi
(`quiz_study_days`), et les rejouait au serveur au retour du réseau
(`StudyDaySync`), mais n'en tenait pas compte pour le chiffre affiché. Hors
ligne, la série ne bougeait donc pas avant la reconnexion, alors que la V1
doit marcher sans réseau. Le calcul `computeStreak` existait, testé, mais
n'était appelé nulle part.

Alternative écartée : laisser le serveur seul juge et accepter une série figée
hors ligne.

## Décision

L'app calcule la série affichée sur l'appareil : la chaîne du profil telle
que le serveur l'a confirmée en dernier, prolongée par les jours d'étude
enregistrés localement, envoyés ou non. Une chaîne reste affichée tant que le
dernier jour d'étude est aujourd'hui ou hier ; après un jour manqué, elle
affiche 0, puis 1 à la session suivante. Le serveur reste l'enregistrement
partagé : les jours locaux lui sont rejoués ensuite, et sa fonction ne change
pas.

Principe général donné par Thomas : calculer en local, puis synchroniser
avec le serveur.

## Conséquences

- `displayedStreakProvider` (`lib/presentation/providers/quiz/streak_provider.dart`)
  donne le chiffre de l'accueil, du profil et des statistiques. La meilleure
  série du profil ne peut pas être plus petite que la série en cours.
- Le calcul partagé est `latestStudyChain` (`lib/core/utils/streak.dart`),
  utilisé aussi par le rappel de série (`streakToProtect`).
- Le jour courant est relu à minuit et au retour au premier plan : un écran
  resté ouvert passe au nouveau jour. Un profil daté d'après aujourd'hui
  (voyage vers l'ouest, horloge en retard) garde la longueur confirmée ;
  les jours locaux comptent jusqu'à aujourd'hui, un jour local daté
  d'après aujourd'hui ne les cache pas.
- Écart connu : l'écran social montre la série des amis telle que le
  serveur la garde, sans la remettre à 0 après un jour manqué ; il est hors
  V1.
- Limite restante : le profil serveur n'est pas gardé sur l'appareil. Après
  une relance sans réseau, seule la partie locale de la chaîne compte, jusqu'à
  l'identité locale (V1-03, V1-04).

## Références

- Tests : `test/flows/streak_flow_test.dart`, `test/unit/social/streak_test.dart`,
  `test/unit/providers/displayed_streak_provider_test.dart`.
- Spécifications : [synchronisation](../synchronization.md),
  [V3 sentier de cartes](../design/v3-sentier-de-cartes.md).
- Catalogue : STRK-01 à STRK-04, QUIZ-14, LIFE-05 dans
  [`docs/tests/behaviours.md`](../tests/behaviours.md).
- Plan : étape 13 de [`docs/plans/2026-12-02-tests-by-behaviour.md`](../plans/2026-12-02-tests-by-behaviour.md).
