---
status: accepted
date: 2026-12-05
owners: [Thomas]
supersedes: []
---

# Décision : un écran admin caché dans les builds de test

## Contexte

Pour tester à la main les exercices de grammaire, un compte doit d'abord
connaître les listes de départ. Aujourd'hui, seuls les tests Patrol savent le
préparer (`theStarterListIsKnown`). L'interrupteur « Grammaire : tout
débloquer » ne marche qu'en debug (`kDebugMode`). Or la recette tourne en
release sur le relais staging ([runbook](../runbooks/recette-staging.md)).

## Décision

Plan présenté puis validé par Thomas le 5 décembre 2026, dans le fil du projet
qui prépare cet écran :

- Un écran admin caché existe dans les builds debug, et dans la build de
  recette quand deux conditions sont réunies : drapeau de compilation
  `TEST_TOOLS=true`, écrit par `tool/recette_env.py`, et `SUPABASE_URL` égale
  au relais staging. Il est absent des builds de production, ce que la CI
  vérifie.
- Le geste qui l'ouvre est un appui long à deux doigts n'importe où dans
  l'appli (restreint à Paramètres le 9 décembre, voir Suivi). Thomas a choisi ce geste plutôt que des tapotements sur un titre ou
  un appui sur l'avatar.
- L'interrupteur « Grammaire : tout débloquer » quitte Paramètres pour cet
  écran. Il agit donc aussi dans la build de recette, jamais en production.
- Tout passe par la session du compte connecté et les RLS, sans clé admin dans
  l'appli.
- Livraison en trois lots, une PR à la fois : 1) le socle (geste,
  environnement, interrupteur de grammaire) ; 2) marquer une liste comme
  connue, avec la logique partagée par Patrol ; 3) remise à zéro de la
  progression du compte connecté, avec confirmation. L'inclusion du lot 3 en
  V1 reste à confirmer par Thomas.

## Conséquences

- En recette, une leçon débloquée par l'interrupteur ne reflète plus le vrai
  verrouillage. C'est voulu : le testeur l'active lui-même.
- Toute nouvelle garde des outils de test garde la forme
  `testToolsCompiled && testToolsEnabled`. Le préfixe constant fait retirer le
  code des builds de production.
- Les gestes à deux doigts restent libres dans l'appli de production.

## Suivi

- 6 décembre 2026 : Thomas confirme le lot 3 (remise à zéro de la
  progression) dans la V1, dans le fil du projet qui prépare cet écran.
- Lot 2 : le geste ne fait rien tant que personne n'est connecté, et
  « Marquer connue » passe par le service `MarkListKnown`, partagé avec Patrol.
- Lot 3 : la remise à zéro efface la progression des mots sur le serveur
  (session du compte, RLS `progress_own`) et sur l'appareil, en deux passes séparées par l'attente du pull en cours, car la synchro ne
  propage pas les suppressions, avec l'envoi de la synchro en pause pendant
  l'effacement. Elle garde l'historique, la série et les leçons de grammaire
  réussies (portée choisie par Thomas le 9 décembre).
- 9 décembre 2026 : Thomas restreint le geste à la page Paramètres, pour
  qu'aucun quiz ni aucune leçon ne soit ouvert sous l'écran pendant une
  remise à zéro. L'écran ne se ferme pas tant qu'une action qui écrit la
  progression tourne.

## Références

- Spécification : [outils de test](../test-tools.md)
- Code : `lib/core/config/test_tools.dart`,
  `lib/presentation/widgets/two_finger_long_press.dart`,
  `lib/presentation/screens/test_tools/test_tools_screen.dart`,
  `lib/services/test_tools/mark_list_known.dart` (partagé avec le pas Patrol
  `theStarterListIsKnown`), `lib/services/test_tools/reset_progress.dart`,
  `lib/data/datasources/remote/test_tools_remote.dart`,
  `lib/presentation/providers/test_tools/test_tools_providers.dart`
- Sonde CI : `test/helpers/check_release_test_tools.dart`
