# Outils de test (écran admin caché)

Écran réservé aux builds de test, pour préparer un compte à la main pendant la
recette ou le debug. Livré par lots, une PR à la fois, selon la
[décision du 5 décembre](decisions/2026-12-05-test-tools-screen.md).

## Où il existe

| Build | Écran |
| --- | --- |
| Debug (`flutter run`) | présent |
| Recette : release construite avec `.env.recette.json` ([runbook](runbooks/recette-staging.md)) | présent, seulement si `SUPABASE_URL` est le relais staging |
| Production (release sans `TEST_TOOLS`) | absent : le code est retiré à la compilation |

- `tool/recette_env.py` écrit `TEST_TOOLS=true` et `GIT_SHA` (commit court,
  suffixé `-dirty` si l'arbre de travail est modifié) dans
  `.env.recette.json`. Le `.env.json` de base (le projet de dev aujourd'hui,
  la prod plus tard) ne les contient pas.
- La porte est `lib/core/config/test_tools.dart` : `testToolsCompiled` est une
  constante (debug ou `TEST_TOOLS`), donc une build de production ne contient
  ni la route ni le geste. `testToolsEnabled` ajoute, en release, la même règle
  d'adresse que `recette_env.py` (https, premier segment `staging`, `test` ou
  `recette`, seul ou en suffixe).
- Preuve : la CI compile `test/helpers/check_release_test_tools.dart` en mode
  produit trois fois (sans drapeau, drapeau + autre serveur, drapeau + relais)
  et vérifie que la porte n'est ouverte que dans le dernier cas. Le retrait du
  code lui-même repose sur l'élagage des gardes constantes : chaque garde
  garde la forme `testToolsCompiled && testToolsEnabled`.

## Ouvrir l'écran

Appui long à deux doigts sur la page Paramètres (Profil, puis Paramètres),
et seulement là (choix de Thomas du 9 décembre : ainsi aucun quiz ni aucune
leçon n'est ouvert sous l'écran) : deux doigts posés
1,5 s sans bouger de plus de 20 px (`TwoFingerLongPress`, posé à la racine par
`MaterialApp.router.builder`). Il écoute les événements bruts sans entrer
dans l'arène des gestes : boutons, scroll et swipe ne changent pas. Au
déclenchement, il annule ses deux pointeurs, donc le tapotement commencé sous
les doigts n'arrive pas. Un appui long sous les doigts (environ 0,5 s) part
quand même avant : l'écran de test s'ouvre alors par-dessus. Un pincement, un
scroll à deux doigts, un troisième doigt ou un doigt levé annulent. Ailleurs
que sur Paramètres, ou si personne n'est connecté, le geste ne fait rien.
Pendant que « Marquer connue » ou « Remettre à zéro » tourne, l'écran ne se
ferme pas. La route
est `/test-tools`, hors coquille, et demande un compte connecté comme le reste
de l'appli.

## Contenu

Textes volontairement non traduits (outil de test).

| Lot | Contenu | État |
| --- | --- | --- |
| 1 | Environnement : serveur, commit, type de build, compte connecté (e-mail et id). Interrupteur « Grammaire : tout débloquer », déplacé depuis Paramètres et actif aussi en recette. Il débloque la leçon, mais ses exercices tirent des mots connus : sur un compte neuf, utiliser d'abord le lot 2. | livré |
| 2 | Liste des listes du compte, chacune avec « Marquer connue » : chaque carte que le quiz de la liste sert (sens de la liste, sélection du quiz, variantes multiples comprises) passe en révision, 21 jours, 3 répétitions (`MarkListKnown`, `lib/services/test_tools/`). Le pas Patrol `theStarterListIsKnown` appelle le même service. Les écritures passent par le dépôt de progression et se synchronisent comme une réponse. Un échec s'affiche sans fermer l'écran, avec le nombre de cartes déjà marquées ; relancer l'action réécrit les mêmes valeurs. | livré |
| 3 | « Remettre à zéro » (section Progression), après une confirmation : supprime toute la progression des mots du compte connecté, sur le serveur puis sur l'appareil, en deux passes (`ResetProgress`, `lib/services/test_tools/`). La synchro ne propage pas les suppressions : sans l'effacement serveur, le prochain pull ramènerait tout. Pendant toute la remise à zéro, l'envoi est en pause (`PushSync.whilePaused`) : un envoi en cours finit avant, aucun ne part pendant. Aucun quiz ni aucune leçon ne tourne pendant ce temps : l'écran ne s'ouvre que depuis Paramètres, et on ne peut pas le quitter tant que l'opération tourne (retour bloqué). En filet de sécurité, les écritures locales de progression du dépôt sont fermées (`ProgressWriteGate`) : une écriture encore en cours finit avant, une nouvelle est refusée. Entre les deux passes, elle attend le pull en cours (ou en lance un) : une ligne qu'il avait déjà lue sur le serveur arrive sur l'appareil, puis la seconde passe l'efface. Une ligne que l'appareil avait déjà est de toute façon ignorée par ce pull, car l'effacement local avance l'horloge des modifications locales. Tous les mots redeviennent nouveaux et les leçons de grammaire pas encore réussies se reverrouillent (sauf si « Grammaire : tout débloquer » est actif). Les leçons déjà réussies restent réussies et ouvertes, car leur progression de grammaire n'est pas effacée. Restent intacts aussi : les listes, l'historique des révisions, la série de jours et la progression d'un autre compte sur le même appareil. Un autre appareil du même compte garde sa copie locale (la déconnexion ne l'efface pas) : y lancer aussi la remise à zéro, ou réinstaller l'appli. Le nombre affiché compte les cartes effacées sur ce téléphone. « Marquer connue » et « Remettre à zéro » ne tournent jamais en même temps : pendant l'une, les boutons de l'autre sont grisés (le verrou est gardé hors de l'écran, `testToolsBusyProvider`). « Maîtrisés » (Statistiques) garde l'ancien nombre jusqu'à la session suivante (STAT-03, [comportements](tests/behaviours.md)). Si le serveur refuse ou ne répond pas en 15 s, l'échec s'affiche ; au premier effacement, rien n'est encore effacé sur l'appareil. Après un délai dépassé, le serveur a pu effacer quand même : relancer l'action remet les deux d'accord. | livré ; dans la V1, confirmé par Thomas le 6 décembre ([suivi de la décision](decisions/2026-12-05-test-tools-screen.md#suivi)) |

## Règles

- Tout passe par la session du compte connecté et les RLS. L'appli ne contient
  aucune clé admin ni `service_role`.
- Aucune action ne touche un autre compte que celui connecté.
