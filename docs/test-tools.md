# Outils de test (écran admin caché)

Écran réservé aux builds de test, pour préparer un compte à la main pendant la
recette ou le debug. Plan validé par Thomas le 2026-12-05, livré par lots,
une PR à la fois.

## Où il existe

| Build | Écran |
| --- | --- |
| Debug (`flutter run`) | présent |
| Recette : release construite avec `.env.recette.json` ([runbook](runbooks/recette-staging.md)) | présent, seulement si `SUPABASE_URL` est le relais staging |
| Production (release sans `TEST_TOOLS`) | absent : le code est retiré à la compilation |

- `tool/recette_env.py` écrit `TEST_TOOLS=true` et `GIT_SHA` (commit court)
  dans `.env.recette.json`. Le `.env.json` de production ne les contient pas.
- La porte est `lib/core/config/test_tools.dart` : `testToolsCompiled` est une
  constante (debug ou `TEST_TOOLS`), donc une build de production ne contient
  ni la route ni le geste. `testToolsEnabled` ajoute, en release, la même règle
  d'adresse que `recette_env.py` (https, premier segment `staging`, `test` ou
  `recette`, seul ou en suffixe).
- Preuve : la CI compile `test/helpers/check_release_test_tools.dart` en mode
  produit trois fois (sans drapeau, drapeau + autre serveur, drapeau + relais)
  et vérifie que l'écran n'est actif que dans le dernier cas.

## Ouvrir l'écran

Appui long à deux doigts n'importe où dans l'appli : deux doigts posés
1,5 s sans bouger de plus de 20 px (`TwoFingerLongPress`, posé à la racine par
`MaterialApp.router.builder`). Il écoute les événements bruts sans entrer
dans l'arène des gestes : boutons, scroll et swipe ne changent pas. Un
pincement, un scroll à deux doigts, un troisième doigt ou un doigt levé
annulent. Si l'écran est déjà ouvert, le geste ne fait rien. La route est
`/test-tools`, hors coquille, et demande un compte connecté comme le reste de
l'appli.

## Contenu

Textes volontairement non traduits (outil de test).

| Lot | Contenu | État |
| --- | --- | --- |
| 1 | Environnement : serveur, commit, type de build, compte connecté (e-mail et id). Interrupteur « Grammaire : tout débloquer », déplacé depuis Paramètres et actif aussi en recette. | livré |
| 2 | « Marquer cette liste comme connue » : progression en révision, 21 jours, 3 répétitions, avec la logique partagée par Patrol (`theStarterListIsKnown`). | à faire |
| 3 | Remise à zéro de la progression du compte connecté, avec confirmation. | à faire, inclusion en V1 à confirmer par Thomas |

## Règles

- Tout passe par la session du compte connecté et les RLS. L'appli ne contient
  aucune clé admin ni `service_role`.
- Aucune action ne touche un autre compte que celui connecté.
