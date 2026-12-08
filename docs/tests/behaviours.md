# Comportements V1 et leurs tests

Ce catalogue est la mesure principale des tests de la V1 : chaque ligne est un
comportement qu'un utilisateur peut observer, avec son risque, son statut et les
tests qui le prouvent. Il remplace la couverture fonctionnelle d'avant la V1
(archivée dans [docs/archive/tests/feature-coverage.md](../archive/tests/feature-coverage.md)).
Le plan qui l'a introduit : [tests par comportement](../plans/2026-12-02-tests-by-behaviour.md).

Règle : **un comportement = une action + un résultat observable = au moins un
test.** Chaque ligne se lit « étant donné … quand … alors … ». Quand une phrase
contient « et » entre deux résultats, ce sont deux comportements.

Hors V1, donc absents : comptes et connexion, social, abonnements, IA,
synchronisation, partage par lien, laboratoire STT.

## Lire une ligne

**R** = risque :
- **E** élevé : perte de données, fonction clé (mains libres, révision espacée) ou promesse de sortie V1 ;
- **M** moyen : gênant si ça casse, mais contournable ;
- **F** faible : confort.

**Statut** (le premier symbole de la colonne compte, la parenthèse est une note) :
- ✅ vérifié : les tests cités contrôlent tout le résultat écrit dans la ligne, là où la ligne le place (un écran, une note enregistrée, une relance). Une chaîne de tests compte si chaque maillon est prouvé ; un test sur une règle pure ne suffit pas pour un résultat affiché ou enregistré ;
- 🟡 partiel : une partie seulement est vérifiée, la note dit ce qui manque ;
- 🐞 défaut connu : un test enregistre le comportement actuel, qui est faux, et renvoie au lot V1 qui le corrigera ;
- ❌ non testé (cherché, rien trouvé). Un défaut probable sans test qui l'enregistre reste ❌, avec une note ;
- 📵 appareil seulement : impossible à prouver sur l'hôte ; la note dit où il sera prouvé (E2E du lot E ou recette physique V1-20) ;
- ⏳ pas encore livré : le test arrive avec la fonction ; la note dit laquelle.

**Preuve** : une ou plusieurs références `dossier/fichier#fragment`.
`dossier/fichier` est le chemin sous `test/`, sans `_test.dart`. Le fragment est
un morceau littéral du titre d'un appel `test`, `testWidgets` ou `group` (un
titre coupé sur deux lignes se lit d'un seul tenant ; une interpolation
`$x` reste telle quelle, donc on cite un morceau sans elle). Un test peut prouver plusieurs
comportements ; on ne renomme pas les tests.

**Étage** (règles de Thomas du 6 et du 8 décembre) : un comportement se
prouve à l'étage le plus bas qui peut le prouver (Unit, puis Widget, Data,
Flow ; Golden au-dessus de Flow, comme sur la page des tests). Cette preuve
ne porte pas de note. Une preuve plus haute dit juste après sa référence ce
qu'elle ajoute (plan [revalidations](../plans/2026-12-07-revalidations.md)) :
- `` `widget/x#fragment` (partie : ce qu'elle prouve de plus) `` quand elle
  prouve une autre partie du « alors » (par exemple la règle en Unit, l'écran
  en Widget, ou l'écran en Widget, la vraie requête en Data) : elle compte ;
- `` `flows/x#fragment` (revalidation : la même vérification, refaite dans le contexte de cet étage) ``
  quand elle refait la même vérification plus haut : elle ne compte pas dans
  les mesures.

Une preuve au-dessus de l'étage le plus bas sans l'une de ces notes est
refusée en CI, comme une note sur l'étage le plus bas, une note mal écrite
ou qui ne suit pas directement sa preuve, ou une ligne dont toutes les
preuves ont une note. Une raison contient au moins une lettre ou un chiffre hors entités HTML (pas seulement des espaces, des entités comme `&nbsp;`, de la ponctuation ou des caractères invisibles) et ne contient ni parenthèse ni `<br>`. Un doublon, qui ne vérifie
rien de plus, et un test hors sujet ne sont pas cités. Sur une ligne 🐞, le
test qui fige le défaut compte : un test qui passe, plus bas ou hors sujet,
n'est pas cité.

## Le contrôle en CI

`tool/check-behaviours.ps1` lit ce fichier à chaque PR et à chaque push sur
`main`. Il échoue si :
- une référence de preuve ne trouve pas son fichier, son fragment fait moins de 12 caractères, ou aucun titre de test actif ne le contient (les commentaires, les chaînes, les tests marqués `skip:`, ceux d'un groupe marqué `skip:` et ceux d'un fichier `@Skip` ou `@TestOn` ne comptent pas) ; le chemin doit être un chemin simple sous `test/` (minuscules, sans `..` ni chemin absolu) ;
- une ligne ✅, 🟡 ou 🐞 n'a aucune preuve, ou une ligne ❌ ou ⏳ en a une ;
- une ligne 🟡, 📵 ou ⏳ n'a pas de note entre parenthèses (ce qui manque, ou où ce sera prouvé) ;
- une ligne de tableau ne commence pas par `|` en première colonne (indentée, citée avec `>`, ou sans barre initiale), n'a pas d'identifiant valide, a un identifiant en double ou un statut inconnu ;
- une preuve au-dessus de l'étage le plus bas du comportement n'a pas de note « (partie : <raison>) » ou « (revalidation : <raison>) », une note est vide (sans lettre ni chiffre), mal écrite (toute parenthèse juste après une preuve doit être une note exacte), posée sur l'étage le plus bas ou ne suit pas directement sa preuve (après un `<br>` ou une virgule), ou toutes les preuves d'une ligne ont une note, ou une preuve est hors des dossiers de la pyramide (racine de `test/`, unit, seed, widget, integration, flows, golden ; par exemple `helpers/`) (voir « Étage ») ;
- le nombre de comportements **E** ❌ dépasse le plafond du script.

Il calcule aussi la **couverture des comportements**, la mesure principale :
un comportement est couvert s'il est ✅ ou 🐞 (un test le prouve, ou
enregistre son défaut avec son ticket) ; les ⏳ sont retirés du calcul, les 🟡,
❌ et 📵 ne sont pas couverts. Objectif : 90 %
([plan du 6 décembre](../plans/2026-12-06-behaviour-coverage-90.md)).

Sur une PR, il compare aussi à la base (et échoue si elle est introuvable) :
une ligne couverte (✅ ou 🐞) dans la base reste dans le catalogue et reste
couverte, sauf si sa note donne un nouveau « rétrogradé : <raison> » (la raison
déjà écrite dans la base pour cette ligne ne compte pas ; un gain ailleurs
n'excuse pas une perte ; retirer une ligne couverte demande donc une décision
de Thomas et une modification du contrôle ; passer en ⏳ demande un nouveau
« reclassé : <raison> »). Une ligne comptée mais non couverte
(🟡, ❌, 📵) ne peut pas disparaître ; elle ne sort du compte qu'en passant en ⏳
avec un nouveau « reclassé : <raison> » : le taux ne monte pas en raccourcissant
la liste. Le plafond ne peut pas monter, il doit égaler le nombre réel de E ❌,
et un comportement E ❌ de la base ne peut ni disparaître, ni passer en M, F, 📵
ou ⏳ sans preuve, sauf avec un nouveau « reclassé : <raison> » (décision de
Thomas, visible dans la revue). Une note niée (« non rétrogradé », « pas
reclassé ») ou sans raison ne compte pas. Un nouveau comportement E découvert plus tard peut entrer
en ❌ et monter le plafond d'un cran, seulement si sa note dit « ajouté : » et
pourquoi. De même, une ligne existante dont la preuve s'avère ne rien prouver
peut passer en ❌ et monter le plafond d'un cran si sa note donne un nouveau « rétrogradé : <raison> ».
Ainsi, chaque test qui fait sortir un E de ❌ baisse le
plafond dans la même PR. Il passe à zéro à la fin du lot B du plan. Le script
écrit le tableau par risque dans le résumé de la CI : c'est là qu'on lit les
chiffres à jour.

`tool/test-check-behaviours.ps1` rejoue en CI, avant le contrôle, chacun des
contournements trouvés en revue : il doit être refusé.

Ce que le script ne voit pas : qu'un test cité vérifie vraiment tout le
résultat écrit, ni qu'une ligne passe de ✅ à 🐞 (les deux restent couvertes).
C'est la revue qui le contrôle (ouvrir le test cité pour chaque ligne qui
change), et les tests de mutation (lot D) le mesureront sur la logique cœur.
Qu'une ligne couverte cesse de l'être, il le voit (voir plus haut).

## 1. Données : mise à jour de l'app

| ID | Étant donné → quand → alors | R | Statut | Preuve |
|---|---|---|---|---|
| UPG-01 | Base de chaque version diffusée (1, 2, 10 à 15) → l'app à jour s'ouvre → aucune erreur, base en version 16 | E | ✅ (3 à 9 n'ont existé que sur la branche multi-langue écrasée dans 931913d, jamais diffusée : décision de Thomas du 3 décembre) | `integration/database_upgrade#an old database opens at the current schema` |
| UPG-02 | Base ancienne avec des listes → mise à jour → mêmes listes, mêmes noms, même paire | E | ✅ | `integration/database_upgrade#an upgraded database keeps its lists, names and pair` |
| UPG-03 | Base ancienne avec des mots et variantes → mise à jour → mêmes mots, mêmes variantes | E | ✅ | `integration/database_upgrade#an upgraded database keeps its words and variants` |
| UPG-04 | Base ancienne avec progrès FSRS → mise à jour → mêmes dates de révision et mêmes états | E | ✅ | `integration/database_upgrade#an upgraded database keeps review dates and FSRS states` |
| UPG-05 | Base ancienne avec historique → mise à jour → mêmes sessions passées | E | ✅ | `integration/database_upgrade#an upgraded database keeps past study sessions` |
| UPG-06 | Base ancienne avec progrès de grammaire → mise à jour → même maîtrise des règles | E | ✅ | `integration/database_upgrade#an upgraded database keeps grammar rule mastery` |
| UPG-07 | Base ancienne → mise à jour → aucune liste de départ en double | E | ✅ | `integration/database_upgrade#starter lists seeded before an upgrade are not seeded twice` |
| UPG-08 | Migration qui échoue au milieu → relance → la base d'origine est intacte | E | ✅ | `integration/database_upgrade#an upgrade that fails midway leaves the old database intact`<br>`integration/database_upgrade#an app killed right after the upgrade commits still opens` |
| UPG-09 | Réglages enregistrés par une ancienne version → mise à jour → mêmes réglages | M | ❌ |  |

## 2. Données : relance et interruption

| ID | Étant donné → quand → alors | R | Statut | Preuve |
|---|---|---|---|---|
| LIFE-01 | Une liste créée → fermer et rouvrir l'app → la liste est là | E | ✅ | `flows/relaunch_flow#a new list, its words, a finished session and its review` |
| LIFE-02 | Des mots ajoutés → rouvrir → les mots sont là | E | ✅ | `flows/relaunch_flow#a new list, its words, a finished session and its review` |
| LIFE-03 | Une session terminée → rouvrir → elle est dans l'historique | E | ✅ | `flows/relaunch_flow#a new list, its words, a finished session and its review` |
| LIFE-04 | Des cartes notées → rouvrir → mêmes dates de révision | E | ✅ | `flows/relaunch_flow#a new list, its words, a finished session and its review` |
| LIFE-05 | Une série de N jours → rouvrir le même jour → série de N | E | 🐞 (après une relance sans réseau, la partie de la série confirmée par le serveur est perdue, car le profil n’est pas gardé sur l’appareil : seuls les jours d’étude locaux comptent ; V1-03 et V1-04) | `flows/relaunch_flow#a 4-day streak shows 0 after a relaunch without network` |
| LIFE-06 | Thème, langue, audio, rappels, direction choisis → rouvrir → mêmes choix | M | ✅ (l'audio est vérifié par la vitesse de la voix) | `unit/settings/settings_provider#loads the saved theme on build`<br>`unit/settings/settings_provider#loads saved values on build`<br>`unit/providers/default_pair_provider#migrates a complete legacy`<br>`flows/relaunch_flow#the theme, language, voice speed, reminder and direction` (partie : la langue et le rappel relus avec les autres choix après la relance) |
| LIFE-07 | Premier lancement fait → rouvrir → les listes de départ ne sont pas recréées | E | ✅ | `flows/relaunch_flow#starter lists are not seeded again` |
| LIFE-08 | Un mot de départ modifié par l'apprenant → rouvrir → la modification reste | E | ✅ | `flows/relaunch_flow#starter lists are not seeded again` |
| LIFE-09 | Une liste de départ supprimée → rouvrir → elle ne revient pas | E | ✅ | `flows/relaunch_flow#starter lists are not seeded again` |
| LIFE-10 | 3 cartes notées sur 10 → l'app est tuée → les 3 notes sont gardées (V1-08) | E | ✅ | `flows/killed_app_flow#three cards graded then the app killed` (partie : l'écran de session écrit chaque note avant l'arrêt brutal de l'app)<br>`integration/progress_repository#three Good ratings keep the learned interval on SQLite readback` |
| LIFE-11 | Session interrompue → rouvrir → elle n'apparaît pas comme une session terminée | M | ✅ | `flows/killed_app_flow#three cards graded then the app killed` |
| LIFE-12 | Import en cours → l'app est tuée → aucune liste à moitié créée | E | ✅ | `flows/killed_app_flow#an import killed midway leaves no half-created list` |
| LIFE-13 | Suppression de liste en cours → l'app est tuée → la liste est entière ou supprimée, jamais à moitié | E | ✅ | `flows/killed_app_flow#a list deletion killed midway leaves the list whole or` |
| LIFE-14 | Nouvelle version du contenu embarqué → lancement → les listes de départ sont complétées | M | 🐞 (une nouvelle version n’atteint pas une installation déjà servie : le contenu de départ n’est appliqué qu’une fois par paire, de nouveau seulement si une version change à la main la clé du drapeau, et la version du contenu n’est lue nulle part ; à corriger après la V1, décision de Thomas du 4 décembre) | `flows/content_update_flow#a new content version does not reach an install already`<br>`flows/content_update_flow#new starter content run again adds its new word` |
| LIFE-15 | Nouvelle version du contenu → lancement → les mots modifiés par l'apprenant ne sont pas écrasés | E | ✅ | `flows/content_update_flow#a new content version does not reach an install already`<br>`flows/content_update_flow#keeps the words the learner rewrote or deleted` |
| LIFE-16 | Stockage plein → une écriture échoue → message, et rien de déjà enregistré n'est perdu | M | ❌ |  |

## 3. Démarrage et hors ligne

| ID | Étant donné → quand → alors | R | Statut | Preuve |
|---|---|---|---|---|
| OFF-01 | Aucun réseau, premier lancement → ouvrir → l'accueil apparaît | E | 🟡 (compte simulé jusqu’à V1-04) | `flows/first_launch_flow#first launch lands on the French to Korean path` |
| OFF-02 | Premier lancement → ouvrir → aucun compte à créer ni écran de connexion (V1-04) | E | 🐞 (sans compte, l'app s'ouvre sur l'écran d'accueil de connexion et non sur l'accueil ; à inverser avec V1-04) | `flows/v1_scope_flow#a first launch without an account opens on the Welcome sign-in` |
| OFF-03 | Premier lancement → ouvrir → les listes FR→KO sont prêtes | E | ✅ | `flows/first_launch_flow#first launch lands on the French to Korean path`<br>`flows/first_launch_flow#seeds its lists and runs a first ` |
| OFF-04 | Pour chacune des 6 directions → la choisir → ses listes de départ sont prêtes | E | ✅ | `flows/first_launch_flow#seeds its lists and runs a first ` |
| OFF-05 | Parcours V1 complet → à tout moment → aucune requête réseau | E | 🐞 (sans réseau, l’app tente encore le serveur du compte au démarrage et après une session (profil, `record_study_day`) et télécharge ses polices ; V1-04 et V1-07 ; parcours : accueil, liste et mots, session de cartes, bilan ; seuls les clients HTTP Dart sont vus (Supabase, polices, `dart:io`) : les SDK natifs comme RevenueCat, configuré par `main()` que l’outil Flow ne lance pas, restent à prouver sur appareil) | `flows/offline_flow#a V1 journey without network still sends requests to the` |
| OFF-06 | Aucun réseau → afficher l'interface → polices embarquées, aucun téléchargement (V1-07) | E | 🐞 (aucune police de l’interface n’est livrée avec l’app, seule la police d’icônes ; `google_fonts` les télécharge au premier affichage ; V1-07) | `flows/offline_flow#the interface fonts do not ship with the app and are` |
| OFF-07 | Aucun réseau → afficher du hangul → glyphes corrects, pas de carrés | E | 🐞 (la police du hangul n’est pas livrée avec l’app : un téléphone sans police coréenne montre des carrés tant qu’elle n’est pas téléchargée ; V1-07 ; les glyphes eux-mêmes seront vérifiés par les captures du lot F) | `flows/offline_flow#the Hangul font does not ship with the app` |
| OFF-08 | Préparation lente → attendre → « On prépare tes cartes » puis l'accueil, sans blocage | E | ✅ | `widget/screens/splash_screen#waits for auth and starter content`<br>`widget/screens/splash_screen#a preparation that never ends still opens home` |
| OFF-09 | Préparation en échec → afficher → message et « Réessayer » | M | 🐞 (une préparation en échec ouvre l'accueil aussitôt, sans message ni « Réessayer » ; V1-24. Le test d'intégration « an import failure does not mark the pair complete », qui passe, montre que l'échec reste rattrapable : la paire n'est pas marquée prête) | `widget/screens/splash_screen#a failed preparation opens home without a retry` |
| OFF-10 | Aucun réseau → toute l'app → aucune bannière « pas de connexion » (V1-06) | M | 🐞 (le test fige le comportement hors V1 (V1-06)) | `widget/screens/app_shell#offline: shows the banner above the content` |
| OFF-11 | Aucun réseau → toute l'app → aucun texte « Synchronisation » (V1-06) | M | 🐞 (sans réseau, le bandeau « les changements se synchroniseront en ligne » reste affiché sur l'accueil et les listes, pas pendant la session ni sur le bilan ; V1-06) | `flows/offline_flow#without network the banner still speaks of synchronisation` |
| OFF-12 | V1 → naviguer partout → aucun écran compte, social, abonnement, IA, lien de partage (V1-05, V1-06) | E | 🐞 (le profil montre la déconnexion et « Passer Premium », le dialogue d'ajout d'un mot propose la traduction par IA, le menu d'une liste « Suggestions IA » et la liste des listes un « Lien de partage » ; le social n'a plus d'onglet mais sa route ouvre encore l'écran ; parcours : profil, une liste créée et son dialogue d'ajout, liste des listes ; la 4e liste créée est refusée et ouvre l'offre d'abonnement ; non parcourus : le plafond de 50 mots, le quota IA et les liens `vocabkr://import` et `vocabkr://auth` ; à inverser avec V1-05 et V1-06) | `flows/v1_scope_flow#a V1 learner still reaches sign-out, subscription, AI and`, `flows/v1_scope_flow#a fourth own list opens the subscription offer instead` |

## 4. Accueil et parcours du jour

| ID | Étant donné → quand → alors | R | Statut | Preuve |
|---|---|---|---|---|
| HOME-01 | N cartes dues → ouvrir l'accueil → « N cartes à revoir » | E | ✅ | `flows/two_directions_flow#two studied directions each keep their own path` (partie : le compteur affiché sur l'accueil après de vraies sessions)<br>`integration/smart_lists#the path counter follows the active answer variant` |
| HOME-02 | Aucune carte due → ouvrir → « Rien à revoir » | M | ✅ | `widget/screens/v3_home_screen#no card due says there is nothing to review` |
| HOME-03 | M mots jamais vus → ouvrir → « M mots à découvrir » | M | ⏳ (reclassé : le libellé « M mots à découvrir » a été retiré le 27 novembre car son nombre était inventé ; aucun compte des mots jamais vus n’est livré) |  |
| HOME-04 | Cartes dues → la révision du jour (« Choisir le mode ») → la session contient ces cartes dues | E | ✅ | `flows/spaced_review_flow#comes back on the home screen and in the review on its date` (partie : la carte revient dans la révision le jour de sa date)<br>`widget/screens/daily_path_screen#passes the active pair into an all-due review session` |
| HOME-05 | « Choisir le mode » → choisir Mains libres → la session démarre en mains libres | E | ✅ | `flows/hands_free_flow#a hands-free review chosen on the daily path runs to its` |
| HOME-06 | Idem pour Voix, Écrire, Cartes → la session démarre dans ce mode | E | ✅ | `flows/hands_free_flow#on the daily path starts the review in` |
| HOME-07 | Une liste étudiée en dernier → ouvrir → « Reprendre » montre cette liste | M | ✅ | `integration/quiz_session_history#completed quiz survives` (partie : la session relue après réouverture de la vraie base)<br>`integration/quiz_session_dao#lists are ranked by their latest session` (partie : le classement par la vraie requête SQL)<br>`unit/providers/order_by_recent_study#studied lists come first`<br>`widget/screens/v3_home_screen#resumes the list studied ` (partie : l'accueil montre la liste à reprendre) |
| HOME-08 | « Reprendre … » → toucher → ouvre la liste affichée, pas une autre | M | ✅ | `widget/screens/v3_home_screen#Resume opens the list it names` |
| HOME-09 | Changer de direction → ouvrir l'accueil → compteurs et listes de cette direction seulement | E | ✅ | `flows/two_directions_flow#two studied directions each keep their own path` (partie : l'accueil n'affiche que les compteurs de la direction choisie)<br>`widget/screens/v3_home_screen#header switch keeps shared bootstrap subscribed to the new pair`<br>`integration/smart_lists#opposite ordered language pairs do not share` (partie : la base sépare les deux directions) |
| HOME-10 | Deux directions étudiées → passer de l'une à l'autre → chacune garde son parcours | E | ✅ | `flows/two_directions_flow#two studied directions each keep their own path` |
| HOME-11 | Série de N jours → ouvrir → « N JOURS » | M | ✅ (série calculée sur l’appareil) | `flows/streak_flow#a streak confirmed yesterday grows by one with a session` |
| HOME-12 | Chemin du jour préparé → étudier en journée → le chemin ne change pas avant le lendemain | M | ⏳ (reclassé : le chemin du jour est encore une recommandation en direct ; le plan figé au premier lancement reste à construire, voir docs/design/map/app-map.md et daily-chain.md) |  |
| HOME-13 | Lecture des cartes dues en échec → ouvrir → message d'erreur, le reste reste utilisable | M | ✅ | `widget/screens/v3_home_screen#review counts fail and recover`<br>`widget/screens/home_lesson_availability#Home lesson reads fail and recover` |
| HOME-14 | Lecture des listes en échec → ouvrir → message d'erreur | M | ✅ | `widget/screens/home_list_availability#list failure is not empty in` |
| HOME-15 | Aucune liste → ouvrir → « Créer une première liste » | M | ✅ | `widget/screens/v3_home_screen#no list offers to create a first list` |
| HOME-16 | Parcours du jour → « Réviser » → choix du mode de révision | M | ✅ | `widget/screens/daily_path_screen#passes the active pair into an all-due review session` |
| HOME-17 | Parcours du jour → « Pratique libre » → mon vocabulaire | M | ✅ | `flows/first_launch_flow#seeds its lists and runs a first ` |
| HOME-18 | Parcours du jour → « Leçons » → la liste des leçons | M | ✅ | `widget/screens/home_list_availability#list failure is not empty in` |

## 5. Listes

| ID | Étant donné → quand → alors | R | Statut | Preuve |
|---|---|---|---|---|
| LIST-01 | Bouton « Nouvelle liste » → saisir un nom et créer → la liste apparaît, 0 mot | E | ✅ | `widget/screens/lists_screen#FAB dialog creates a list`<br>`flows/own_list_flow#a new list gets two typed words` (partie : seul test qui lit « 0 mots » sous la liste créée) |
| LIST-02 | Création → choisir « Je parle » et « J'apprends » → la liste a cette paire | E | ✅ | `widget/screens/lists_screen#free-list pair is remembered` |
| LIST-03 | Nom vide → créer → refusé, rien créé | M | ✅ | `widget/screens/lists_screen#an empty or blank name creates nothing` |
| LIST-04 | Nom avec emoji, accents ou hangul → créer → affiché à l'identique | M | ✅ | `widget/screens/lists_screen#a name with emoji, accents and Hangul` |
| LIST-05 | Nom déjà utilisé → créer → deux listes distinctes | F | ✅ | `widget/screens/lists_screen#a name already used creates a second` |
| LIST-06 | Création en échec → créer → message traduit, rien créé | M | ✅ | `widget/screens/lists_screen#a failed creation keeps the dialog open` |
| LIST-07 | Une liste → Renommer → nouveau nom partout | M | ✅ | `widget/screens/lists_screen#renaming a list through the tile menu` |
| LIST-08 | Une liste → Supprimer puis Annuler → rien supprimé | E | ✅ | `flows/list_delete_flow#cancelling a list deletion keeps everything` |
| LIST-09 | Une liste → Supprimer et confirmer → elle disparaît | E | ✅ | `widget/screens/lists_screen#deleting a list confirms first` |
| LIST-10 | Liste supprimée → ouvrir les autres listes → elles sont intactes | E | ✅ | `flows/list_delete_flow#leaves the other lists and their progress intact` |
| LIST-11 | Liste supprimée → ouvrir l'historique → ses sessions passées restent | M | ✅ | `integration/list_stats#keeps its past sessions in the history` (partie : la suppression réelle en base garde les sessions)<br>`widget/screens/profile_stats_screen#a history row shows the list, the mode, the direction` |
| LIST-12 | Liste supprimée → ouvrir l'accueil → ses cartes ne sont plus dues | E | ✅ | `integration/list_stats#no longer counts its cards on the home screen` |
| LIST-13 | Listes de plusieurs paires → ouvrir Mes listes → toutes visibles, chacune avec sa paire | E | ✅ (énoncé réécrit sur décision de Thomas du 6 décembre) | `widget/screens/lists_screen#lists of several pairs are all shown` |
| LIST-14 | Ajouter ou supprimer un mot → revenir → le nombre de mots est juste | M | ✅ | `integration/vocabulary_repository#deleting 1 of 3 words` |
| LIST-15 | Aucune liste → ouvrir Mes listes → « Pas encore de listes » et bouton | F | ✅ | `widget/screens/lists_screen#no list shows the empty state` |
| LIST-16 | Lecture en échec → ouvrir → message traduit | M | ✅ | `widget/screens/lists_screen#a failed read shows a translated message` |

## 6. Mots

| ID | Étant donné → quand → alors | R | Statut | Preuve |
|---|---|---|---|---|
| WORD-01 | Une liste → Ajouter un mot avec les deux champs → le mot apparaît | E | ✅ | `widget/screens/list_detail_screen#adding a word through the dialog` |
| WORD-02 | Un champ vide → Ajouter → refusé | M | ✅ | `widget/screens/list_detail_screen#both empty field errors use` |
| WORD-03 | Liste EN→KO → ouvrir l'ajout → les champs s'appellent Anglais et Coréen | M | ✅ | `widget/screens/list_detail_screen#displays and edits ordered` |
| WORD-04 | Hangul, accents, apostrophes → enregistrer → texte identique (NFC) | E | 🐞 (un texte tapé déjà composé est gardé à l'identique ; un texte collé en forme décomposée est enregistré tel quel, sans NFC, et le même mot tapé normalement est accepté au quiz depuis V1-09 ; reste l'enregistrement sans NFC ; Thomas a choisi de normaliser, [ADR du 4 décembre](../decisions/2026-12-04-word-forms-edits-and-due-day.md) ; la normalisation à l'enregistrement est une suite de V1-09, choix du 5 décembre) | `flows/word_change_flow#words typed with Hangul, accents and apostrophes`, `flows/word_change_flow#a word pasted in decomposed form is kept so` |
| WORD-05 | Un mot → Modifier et enregistrer → la nouvelle forme s'affiche | E | ✅ | `widget/screens/list_detail_screen#editing a word updates the tile` |
| WORD-06 | Mot modifié → session suivante → la carte montre la nouvelle forme | E | ✅ | `flows/word_change_flow#a rewritten word shows its new form in the next session` |
| WORD-07 | Mot modifié → répondre avec l'ancienne forme → refusé | E | ✅ | `flows/word_change_flow#its old form is no longer accepted` |
| WORD-08 | Mot modifié → sa progression suit la règle écrite (la progression de l'ancienne forme est retirée) | E | 🐞 (règle de Thomas, [ADR du 4 décembre](../decisions/2026-12-04-word-forms-edits-and-due-day.md) : un mot modifié compte comme supprimé puis ajouté et repart de zéro ; aujourd'hui la variante garde son identifiant, donc la paire modifiée garde la progression de l'ancienne forme ; à corriger dans une PR qui touche `lib/`, présentée à Thomas ; rattachée au lot V1-08 par le choix du 5 décembre) | `flows/word_change_flow#a rewritten word keeps the progress of its old form` |
| WORD-09 | Un mot → Supprimer puis Annuler → il reste | M | ✅ | `widget/screens/list_detail_screen#deleting a word then cancelling keeps the word` |
| WORD-10 | Un mot → Supprimer et confirmer → il disparaît de la liste | E | ✅ | `widget/screens/list_detail_screen#deleting a word removes its tile` |
| WORD-11 | Mot supprimé → session suivante → il n'apparaît plus | E | ✅ | `flows/word_change_flow#a deleted word leaves the next session` (partie : la session suivante, après une suppression faite à l'écran), `integration/smart_lists#repository concept deletion removes due and in-progress cards` |
| WORD-12 | Mot supprimé → accueil → il n'est plus compté dans les cartes dues | E | ✅ | `flows/word_change_flow#and the home count of cards to review` (partie : le compteur de l'accueil, après une suppression faite à l'écran), `integration/smart_lists#repository concept deletion removes due and in-progress cards` |
| WORD-13 | Un mot avec variantes → session → chaque variante est acceptée | E | ✅ | `integration/quiz_load_cards#each synonym of a word is accepted` |
| WORD-14 | Un mot déjà présent → l'ajouter → signalé ou fusionné, pas de doublon silencieux | M | ✅ (refusé avec un message à l’ajout, casse et espaces ignorés ; une suggestion déjà présente est ignorée sans arrêter le lot, et la feuille la marque « Ajouté » ; la modification d’un mot ne vérifie pas, et un texte décomposé n’est pas reconnu, voir WORD-04) | `integration/vocabulary_repository#is refused as a duplicate, even with other case` (partie : le dépôt ignore la casse et les espaces des deux mots, que l'écran ne coupe pas pour les suggestions)<br>`integration/vocabulary_repository#with another translation is a new word` (partie : la base garde un mot d'une autre traduction)<br>`widget/screens/list_detail_screen#adding a word already in the list says so`<br>`widget/screens/list_detail_screen#a suggestion already in the list is skipped` |
| WORD-15 | La liste change pendant l'édition → enregistrer → « La liste a changé » | F | ✅ | `widget/screens/list_detail_screen#a changed pair rejects an already open` |
| WORD-16 | Liste vide → ouvrir → « Aucun mot pour l'instant » et bouton | F | ✅ | `widget/screens/list_detail_screen#empty preview asks for words` |

## 7. Import et export

| ID | Étant donné → quand → alors | R | Statut | Preuve |
|---|---|---|---|---|
| IO-01 | Un fichier exporté par l'app → Importer → la liste apparaît | E | ✅ | `flows/export_import_flow#imports back with the same pair and words`<br>`flows/import_list_flow#an exported list file is imported` |
| IO-02 | Import réussi → afficher → « « Nom » importée — N mots ajoutés » | M | ✅ | `flows/import_list_flow#an exported list file is imported` |
| IO-03 | Import réussi → ouvrir la liste → les mots et leurs paires sont là | E | ✅ | `integration/vocabulary_repository#opens as a list with its words and their pairs` (partie : l'import réel écrit la liste, ses mots et ses paires en base)<br>`widget/screens/list_detail_screen#renders the list name and its word tiles` |
| IO-04 | Une liste → Exporter (liste ou menu) → un fichier est proposé au partage | E | ✅ | `flows/export_import_flow#a list exported from its page reaches the share sheet` (partie : le vrai fichier arrive à la feuille de partage)<br>`widget/screens/lists_screen#anchors to the list menu` |
| IO-05 | Exporter puis réimporter → même paire de langues | E | ✅ | `flows/export_import_flow#imports back with the same pair and words` (partie : la paire gardée par le vrai fichier exporté puis réimporté par les écrans)<br>`integration/vocabulary_repository#round-trip preserves the list language pair` |
| IO-06 | Exporter puis réimporter → mêmes mots et variantes | E | ✅ | `flows/export_import_flow#imports back with the same pair and words` (partie : les mêmes mots, concept par concept ; plus bas, seuls les nombres de concepts et de variantes sont comparés)<br>`integration/vocabulary_repository#round-trip: export then re-import preserves concepts and variants` |
| IO-07 | Exporter puis réimporter → mêmes tags, notes, exemples | M | ✅ | `integration/vocabulary_repository#round-trip preserves a variant’s context tags and example` |
| IO-08 | Fichier abîmé → Importer → message traduit, rien créé | E | 🐞 (message anglais brut, V1-10) | `flows/import_list_flow#damaged one is refused` |
| IO-09 | Fichier vide → Importer → message traduit, rien créé | E | 🐞 (refusé sans rien créer, mais l’écran affiche l’anglais brut « Invalid JSON file » ; V1-10) | `flows/export_import_flow#an empty file and another app` |
| IO-10 | Fichier d'une autre app → Importer → message traduit, rien créé | E | 🐞 (refusé sans rien créer, mais l’écran affiche l’anglais brut « Invalid export format » ; V1-10) | `flows/export_import_flow#an empty file and another app` |
| IO-11 | Fichier très gros → Importer → borne technique respectée, message | M | ✅ | `widget/screens/lists_screen#a file over 5 MB is refused` |
| IO-12 | Échec en cours d'écriture → Importer → aucune liste à moitié créée (V1-10) | E | ✅ (prouvé au niveau du dépôt, que le bouton Importer appelle ; les listes déjà là restent intactes ; à part : l'écran affiche alors le message technique brut de l'exception, comme IO-09 et IO-10, V1-10) | `integration/vocabulary_repository#a write failing midway leaves no half-created list` |
| IO-13 | Sélecteur annulé → Importer → rien ne se passe, pas de message d'erreur | M | ✅ | `widget/screens/lists_screen#a cancelled picker does nothing` |
| IO-14 | Sélecteur déjà ouvert ou sans application → Importer → message traduit (V1-10) | M | ✅ | `widget/screens/lists_screen#a picker that cannot open shows a translated` |
| IO-15 | Le même fichier deux fois → Importer → deux listes, progrès séparés | M | ✅ | `integration/vocabulary_repository#two imports of the same JSON create two separate lists` |
| IO-16 | Fichier d'une autre paire → Importer → liste de cette paire, visible dans cette direction | M | ✅ | `integration/vocabulary_repository#from another language pair keeps that pair` |

## 8. Préparer une session

| ID | Étant donné → quand → alors | R | Statut | Preuve |
|---|---|---|---|---|
| SET-01 | Choisir une liste → démarrer → les cartes viennent de cette liste | E | ✅ | `integration/quiz_load_cards#a list session only loads cards from the chosen list` (partie : le filtre de la vraie requête)<br>`widget/screens/start_session_screen#full journey` |
| SET-02 | « À réviser maintenant » → démarrer → seulement les cartes dues, toutes listes | E | ✅ | `widget/screens/start_session_screen#smart list: picking`<br>`integration/quiz_load_cards#a due-only session loads the due cards of every list` (partie : la vraie requête : les cartes dues de toutes les listes) |
| SET-03 | « En cours d'apprentissage » → démarrer → seulement les mots déjà commencés | M | ✅ | `widget/screens/start_session_screen#starts an in-progress session` |
| SET-04 | Sens de la liste → démarrer → les cartes montrent la langue source | E | ✅ | `integration/quiz_load_cards#the list direction asks in French and expects Korean` (partie : la vraie requête renvoie le sens de la liste)<br>`widget/screens/quiz_screen#flashcard: flip reveals the answer`<br>`widget/screens/start_session_screen#each direction starts the session in that direction` |
| SET-05 | Sens inverse → démarrer → les cartes montrent la langue cible | E | ✅ | `integration/quiz_load_cards#the reverse direction asks in Korean and expects French` (partie : la vraie requête renvoie le sens inverse)<br>`widget/screens/quiz_screen#a finished session is recorded with its mode and direction`<br>`widget/screens/start_session_screen#each direction starts the session in that direction` |
| SET-06 | Les deux sens → démarrer → les deux directions alternent | M | ✅ | `integration/quiz_load_cards#both directions: cards mix` |
| SET-07 | N cartes choisies → démarrer → la session a au plus N cartes | M | ✅ | `integration/progress_repository#respects the limit parameter` (partie : la limite appliquée par la vraie requête)<br>`widget/screens/start_session_screen#the CTA label shows the selected card count` |
| SET-08 | Chaque mode → démarrer → la session est dans ce mode | E | ✅ | `widget/screens/start_session_screen#each quiz type starts the session in that mode`<br>`widget/screens/quiz_screen#flashcard: Je savais is stored as good`<br>`widget/screens/quiz_screen#typing: a right answer shows Correct and is stored as good`<br>`widget/screens/quiz_screen#Voir la réponse shows the answer and stores a miss`<br>`widget/screens/quiz_screen#a right spoken answer shows JUSTE and is not read back` |
| SET-09 | Source sans carte → démarrer → « Aucune carte n'est disponible », pas de session | M | ✅ | `integration/quiz_load_cards#no due cards exposes a retryable empty state` |
| SET-10 | Aucune liste → ouvrir → « Crée d'abord une liste » | F | ✅ | `widget/screens/start_session_screen#empty lists: no language to pick` |
| SET-11 | Listes étudiées et non étudiées → ouvrir → deux groupes | F | ✅ | `widget/screens/start_session_screen#lists split into` |

## 9. Session : commun à tous les modes

| ID | Étant donné → quand → alors | R | Statut | Preuve |
|---|---|---|---|---|
| QUIZ-01 | Une carte → la noter → sa planification FSRS est enregistrée | E | ✅ | `widget/screens/quiz_screen#flashcard: flip reveals the answer`<br>`integration/progress_repository#three Good ratings keep the learned interval on SQLite readback` (partie : la planification relue en base SQLite) |
| QUIZ-02 | Une carte notée → double appui → une seule note enregistrée | E | ✅ | `flows/double_tap_flow#a grade tapped twice on a flashcard records one grade only` (partie : le double appui fait sur l'écran d'une carte)<br>`flows/double_tap_flow#tapped twice in a typed session` (partie : le double appui fait sur l'écran Écrire)<br>`integration/quiz_session_history#a flashcard graded twice records one review event` |
| QUIZ-03 | Carte notée → afficher → « Prochaine révision … » correspond à la date enregistrée | M | ✅ | `widget/screens/quiz_screen#vocabulary verdict shows the interval returned by the saved rating` |
| QUIZ-04 | Une carte passée sans réponse → fin des cartes → elle revient en rattrapage | E | ✅ (carte passée sans réponse avec « Passer » ; une réponse fausse est notée et ne revient pas dans la session) | `widget/screens/quiz_screen#a card passed without an answer comes back after the last` |
| QUIZ-05 | Rattrapage → afficher → « Rattrapage n/m » juste | F | ✅ | `widget/screens/quiz_screen#hands-free deferred cards show their actual retry position`<br>`widget/screens/quiz_screen#a card passed without an answer comes back after the last` |
| QUIZ-06 | Les deux sens → session → pas deux fois la même carte dans le même sens | M | ✅ | `unit/quiz/session_assembly#adjacent same-concept pair` |
| QUIZ-07 | Session en cours → Quitter → les cartes déjà notées restent notées | E | ✅ | `flows/killed_app_flow#in the middle of a session keeps the cards already graded` |
| QUIZ-08 | Session en cours → Quitter → pas de session terminée dans l'historique | M | ✅ | `widget/screens/quiz_screen#Quitter in the middle of a session records no finished` |
| QUIZ-09 | Fin de session → bilan → pourcentage juste | E | ✅ | `widget/screens/quiz_screen#the summary score counts the cards shown` |
| QUIZ-10 | Fin de session → bilan → « N / M corrects » juste | E | ✅ | `widget/screens/quiz_screen#the summary score counts the cards shown` |
| QUIZ-11 | Bilan → Recommencer → nouvelle session sur la même sélection | M | ✅ | `widget/screens/quiz_screen#summary actions can restart` |
| QUIZ-12 | Bilan → Accueil → retour à l'accueil | M | ✅ | `widget/screens/quiz_screen#done goes home` |
| QUIZ-13 | Fin de session → historique → une ligne avec liste, mode, sens, score | E | ✅ | `widget/screens/quiz_screen#a finished session is recorded with its mode and direction`<br>`widget/screens/profile_stats_screen#a history row shows the list, the mode, the direction`<br>`flows/quiz_history_flow#a session with mistakes shows its score` (partie : la session finie à l'écran apparaît avec sa liste et son score sur l'écran Progrès) |
| QUIZ-14 | Première session du jour → fin → la journée compte pour la série | E | ✅ (série calculée sur l’appareil, hors ligne aussi, [ADR du 4 décembre](../decisions/2026-12-04-offline-streak.md)) | `flows/streak_flow#offline, a first session starts a 1-day streak`<br>`flows/streak_flow#a streak confirmed yesterday grows by one with a session` |
| QUIZ-15 | Journée étudiée → fin → le rappel de série du soir est annulé | M | ✅ | `widget/screens/quiz_screen#offline quiz completion keeps the streak warning off` |
| QUIZ-16 | Chargement des cartes en échec → ouvrir → message traduit et retour possible | M | ✅ | `widget/screens/quiz_screen#a failed card read is localized` |
| QUIZ-17 | Paysage, clavier ouvert, très grand texte → répondre → boutons accessibles | M | ✅ | `widget/screens/quiz_screen#landscape typing keeps input` |
| QUIZ-18 | Bouton retour Android en session → appuyer → confirmation ou sortie sans perte | E | ✅ (le bouton retour quitte la session sans confirmation ; les notes données restent) | `widget/screens/quiz_screen#the Android back button in a session leaves without losing`<br>`widget/screens/quiz_screen#system back handles PCM cleanup failure` |

## 10. Mode cartes

| ID | Étant donné → quand → alors | R | Statut | Preuve |
|---|---|---|---|---|
| CARD-01 | Carte face cachée → toucher → la réponse s'affiche | M | ✅ | `widget/screens/quiz_screen#flashcard: flip reveals the answer` |
| CARD-02 | Carte face cachée → essayer de se noter → impossible | M | ✅ | `widget/screens/quiz_screen#flashcard: a hidden card cannot be graded` |
| CARD-03 | Carte retournée → « Je savais » → note « bon » enregistrée | E | ✅ | `widget/screens/quiz_screen#flashcard: Je savais is stored as good, not easy`<br>`widget/screens/quiz_screen#flashcard grades are available as focusable buttons` |
| CARD-04 | Carte retournée → « Pas encore » → note « à revoir » enregistrée | E | ✅ | `integration/progress_repository#new card + Again` (partie : la note « à revoir » relue en base)<br>`integration/progress_repository#a padded card rated again then good` (partie : la note suivante part de la révision « à revoir » enregistrée)<br>`widget/screens/quiz_screen#flashcard grades are available as focusable buttons` |
| CARD-05 | Note donnée → planification → date conforme à FSRS | E | ✅ (date relue en base pour chaque note, par le cas d’usage que les cartes appellent) | `integration/progress_repository# grade stores the date FSRS schedules` (partie : la date relue en base)<br>`unit/quiz/fsrs_algorithm#again → learning, 1-day interval`<br>`unit/quiz/fsrs_algorithm#good → still learning at 1 day`<br>`unit/quiz/fsrs_algorithm#easy → graduates straight to review` |
| CARD-06 | Note donnée → afficher → la carte suivante | M | ✅ | `widget/screens/quiz_screen#flashcard grades are available as focusable buttons` |
| CARD-07 | Carte retournée → glisser à droite → comme « Je savais » | M | ✅ | `widget/screens/quiz_screen#flashcard: flip reveals the answer` |
| CARD-08 | Carte retournée → glisser à gauche → comme « Pas encore » | M | ✅ | `widget/screens/quiz_screen#flashcard: swiping left is stored as again` |
| CARD-09 | Carte → « Écouter » → le mot est lu dans sa langue | M | ✅ (bouton ajouté le 6 décembre, décision de Thomas : il lit la face visible, la question puis la réponse) | `widget/screens/quiz_screen#flashcard: Écouter reads the visible word in its language` |
| CARD-10 | Dernière carte → la noter → le bilan s'affiche | M | ✅ | `widget/screens/quiz_screen#flashcard: flip reveals the answer` |

## 11. Mode écrire

| ID | Étant donné → quand → alors | R | Statut | Preuve |
|---|---|---|---|---|
| TYPE-01 | Réponse exacte → Valider → « Correct ! », note « bon » | E | ✅ (« Correct ! » depuis le 6 décembre, décision de Thomas) | `widget/screens/quiz_screen#typing: a right answer shows Correct and is stored as good`<br>`widget/screens/quiz_screen#typing: a correct answer shows the correct verdict` |
| TYPE-02 | Mauvaise réponse → Valider → « Réponse : … » avec la bonne, note « à revoir » | E | ✅ (« À revoir ! Réponse : » puis la bonne réponse depuis le 6 décembre, décision de Thomas) | `widget/screens/quiz_screen#typing: a wrong answer shows the right one and is stored`<br>`widget/screens/quiz_screen#typing: a wrong answer shows the wrong verdict` |
| TYPE-03 | Réponse sans accents → Valider → acceptée selon la règle | E | ✅ (la règle au niveau Unit ; le test Widget prouve que l’écran Écrire l’applique) | `unit/core/answer_validator#documented normalisations still pass`<br>`widget/screens/quiz_screen#typing: an answer without accents is accepted` (partie : l'écran Écrire applique la règle) |
| TYPE-04 | Majuscules ou espaces en trop → Valider → acceptée | E | ✅ (la règle au niveau Unit ; le test Widget prouve que l’écran Écrire l’applique) | `unit/core/answer_validator#documented normalisations still pass`<br>`widget/screens/quiz_screen#typing: capitals and extra spaces are accepted` (partie : l'écran Écrire applique la règle) |
| TYPE-05 | Une faute de frappe, un article ou un « to » en plus ou en moins, une apostrophe ou un tiret oublié → Valider → refusée (V1-09 : forme du dictionnaire, sans similarité ; règle de Thomas du 7 décembre) | E | ✅ (la règle au niveau Unit ; le test Widget prouve que l’écran Écrire l’applique) | `unit/core/answer_validator#no similarity: a typo is wrong`<br>`unit/core/answer_validator#the dictionary form only: nothing added, nothing left out`<br>`unit/core/answer_validator#apostrophes, hyphens and spaces must be typed as written`<br>`widget/screens/quiz_screen#typing: a one-letter typo is refused` (partie : l'écran Écrire applique la règle) |
| TYPE-06 | Un autre mot proche, une négation ou un suffixe → Valider → refusé | E | ✅ (la règle au niveau Unit ; le test Widget prouve que l’écran Écrire l’applique) | `unit/core/answer_validator#negation, affixes, particles and extra words change the meaning`<br>`widget/screens/quiz_screen#typing: a negation of the answer is refused` (partie : l'écran Écrire applique la règle) |
| TYPE-07 | Hangul tapé syllabe par syllabe → Valider → comparé correctement | E | ✅ (la règle au niveau Unit ; le test Widget prouve que l’écran Écrire l’applique) | `unit/core/answer_validator#documented normalisations still pass`<br>`unit/core/answer_validator#canonical French and Hangul equivalents`<br>`widget/screens/quiz_screen#typing: Hangul typed as separate letters is compared as` (partie : l'écran Écrire applique la règle) |
| TYPE-08 | Particule coréenne en plus ou en moins → Valider → refusée à l’écrit (V1-09), tolérée à la voix | E | ✅ (les règles au niveau Unit ; les tests Widget prouvent le refus à l’écrit et l’acceptation à la voix) | `unit/core/answer_validator#negation, affixes, particles and extra words change the meaning`<br>`unit/core/answer_validator#a heard run longer than the answer is cut back: answer + particle`<br>`widget/screens/quiz_screen#typing: an extra Korean particle is refused` (partie : l'écran Écrire refuse la particule)<br>`widget/screens/quiz_screen#saying the answer with a Korean particle is accepted` (partie : la voix tolère la particule à l'écran) |
| TYPE-09 | Une variante du mot ou une variante déclarée (`accept`) → Valider → acceptée | E | ✅ | `unit/core/answer_validator#declared forms of the accepted answer pass`<br>`unit/seed/declared_answers#a seed word lends its declared answers to quiz cards`<br>`widget/screens/quiz_screen#typing: a declared variant of a starter word is accepted` (partie : l'écran Écrire accepte la variante déclarée)<br>`widget/screens/quiz_screen#typing: a declared variant is stored as a right answer` (partie : la réponse est enregistrée comme juste) |
| TYPE-10 | Champ vide → Valider → rien ne se passe | F | ✅ (corrigé le 6 décembre : un champ vide validait une mauvaise réponse, à l’écrit comme au clavier du mode voix) | `unit/answer_validator#blank string is always incorrect`<br>`widget/screens/quiz_screen#typing: an empty answer does nothing` (partie : l'écran Écrire ignore le champ vide)<br>`widget/screens/quiz_screen#the voice keyboard ignores an empty answer` (partie : le clavier de la voix ignore le champ vide) |
| TYPE-11 | Clavier physique → Entrée → valide | F | ✅ | `widget/screens/quiz_screen#typing submits and continues to the next card by keyboard` |
| TYPE-12 | Clavier coréen du téléphone → taper → saisie correcte | M | 📵 (recette physique V1-20) |  |

## 12. Mode voix

| ID | Étant donné → quand → alors | R | Statut | Preuve |
|---|---|---|---|---|
| VOICE-01 | Micro autorisé → « Activer le microphone » → « Écoute en cours » | E | ✅ (corrigé le 6 décembre sur décision de Thomas : en voix, « Écoute en cours · <langue> » s’affiche pendant l’écoute) | `widget/screens/quiz_screen#Activer le microphone opens a visible listening state`<br>`widget/screens/quiz_screen#voice microphone has a localized name` |
| VOICE-02 | Bonne réponse dite → fin d'écoute → « Juste ! », note « bon » | E | ✅ | `unit/quiz_orchestration/voice_turn_machine#transition → prompt → cue → mic → match → grade correct`<br>`widget/screens/quiz_screen#shows its verdict screen with the answer` (partie : « Juste ! » affiché à l'écran) |
| VOICE-03 | Mauvaise réponse dite → fin d'écoute → « À revoir », bonne réponse affichée | E | ✅ | `unit/quiz_orchestration/voice_turn_machine#a real wrong answer grades wrong`<br>`widget/screens/quiz_screen#shows its verdict screen with the answer` (partie : « À revoir » et la bonne réponse à l'écran) |
| VOICE-04 | Rien dit → fin d'écoute → « Pas reconnu », réessayer possible | M | ✅ | `unit/quiz_orchestration/voice_turn_machine#silence retries with the prompt`<br>`widget/screens/quiz_screen#system voice distinguishes terminal` (partie : « Pas reconnu » et le nouvel essai à l'écran) |
| VOICE-05 | Micro refusé → activer → message traduit et repli clavier | E | ✅ (corrigé le 6 décembre : « Microphone non disponible — vérifie les permissions dans les réglages. » puis le champ clavier, avec le moteur Système comme avec Course ; en mains libres, le message s’affiche sur la carte, sans noter ni passer la carte) | `widget/screens/quiz_screen#a refused microphone under Système says so` (partie : le message à l'écran, voix Système)<br>`widget/screens/quiz_screen#a refused microphone under Course says so` (partie : le refus vu par l'enregistreur partagé du moteur Course, celui par défaut, mène au message et au clavier)<br>`widget/screens/quiz_screen#hands-free with a refused microphone says so and grades` (partie : le message traduit en mains libres, sans aucune note donnée)<br>`unit/speech/system_stt_engine#a failed start says whether the microphone was refused`<br>`unit/speech/speech_recognition_service#an unknown microphone permission does not blame the microphone`<br>`widget/screens/quiz_screen#a rejected native recorder permission allows a safe retry` (partie : le nouvel essai sans danger à l'écran) |
| VOICE-06 | Aucun moteur → activer → « Aucun moteur de reconnaissance disponible » | E | ✅ (corrigé le 6 décembre : le message s’affiche au toucher du micro, puis le champ clavier) | `widget/screens/quiz_screen#no ready recognizer says so and offers the keyboard`<br>`widget/widgets/stt_status_strip#a finished attempt without any engine says so` |
| VOICE-07 | Micro occupé → activer → message et réessai | M | ✅ | `widget/screens/quiz_screen#waits for system release` |
| VOICE-08 | Écoute en cours → Échap ou sortie → micro fermé, résultat tardif ignoré | M | ✅ | `widget/screens/quiz_screen#closes PCM and drops a delayed result` |
| VOICE-09 | Tolérance souple → réponse approximative → acceptée | M | ✅ | `unit/core/answer_validator#drivingThreshold is tunable`<br>`widget/screens/settings_screen#stores the voice threshold` (partie : le réglage choisi à l'écran est enregistré)<br>`widget/screens/quiz_screen#near-miss spoken answer under` (partie : la tolérance appliquée pendant la session) |
| VOICE-10 | Tolérance stricte → la même réponse → refusée | M | ✅ | `unit/core/answer_validator#drivingThreshold is tunable`<br>`widget/screens/settings_screen#stores the voice threshold` (partie : le réglage choisi à l'écran est enregistré)<br>`widget/screens/quiz_screen#near-miss spoken answer under` (partie : la tolérance appliquée pendant la session) |
| VOICE-11 | « Voir la réponse » → toucher → réponse affichée, carte notée à revoir | M | ✅ | `widget/screens/quiz_screen#Voir la réponse shows the answer and stores a miss` |
| VOICE-12 | « Clavier » → toucher → passage à la saisie | M | ✅ | `widget/screens/quiz_screen#Clavier switches the card to a typed answer` |
| VOICE-13 | Whisper absent → choisir le moteur → demande d'accord avant téléchargement | E | 🐞 (sur Android, le réglage Course, celui par défaut, demande le modèle de 142 Mo dès que l'écoute démarre, en mode vocal comme en mains libres, sans aucun accord ; seul le réglage Système ne le demande jamais ; prouvé sur l'ordinateur avec un faux moteur, le vrai téléchargement reste à voir sur appareil ; V1-23) | `widget/screens/quiz_screen#voice Course starts the Whisper download without asking first`, `widget/screens/quiz_screen#hands-free Course also starts the Whisper download without asking` |
| VOICE-14 | Accord refusé → répondre → rien n'est téléchargé, repli sur le moteur du téléphone | E | 🐞 (aucun accord n'est demandé, donc rien ne peut être refusé : le modèle est demandé quand même ; le moteur du téléphone écoute déjà pendant que le modèle manque, quand la reconnaissance sur l'appareil existe ; V1-23) | `widget/screens/quiz_screen#voice Course starts the Whisper download without asking first`, `widget/screens/quiz_screen#voice Course listens with the phone recognizer while the`, `widget/screens/quiz_screen#voice System never asks for the Whisper model` |
| VOICE-15 | Vrai micro, vraie voix → répondre → reconnu | E | 📵 (recette physique V1-20) |  |
| VOICE-16 | Réponse dite approchée ou avec des mots autour → fin d'écoute → acceptée si un groupe de mots entendus ressemble assez à la réponse | E | ✅ (règle V1 de Thomas du 7 décembre au soir : un seul score de ressemblance, sans règle de sens ; « pas beau » passe pour « beau », limite connue) | `unit/core/answer_validator#right answers, misheard or with words around, pass`<br>`unit/core/answer_validator#a different word is refused`<br>`unit/core/answer_validator#known limits of a score without meaning` |

## 13. Mode mains libres (fonction clé)

| ID | Étant donné → quand → alors | R | Statut | Preuve |
|---|---|---|---|---|
| HF-01 | Session mains libres → démarrer sans toucher l'écran → elle va jusqu'au bilan | E | ✅ (prouvé avec le moteur Système ; la course du réglage Course est prouvée carte à carte ; le téléchargement sans accord du réglage Course, celui par défaut, est le défaut V1-23 (VOICE-13)) | `widget/screens/quiz_screen#a whole hands-free session runs to its summary without a`<br>`widget/screens/quiz_screen#hands-free vocabulary awaits native configuration and both prompts` |
| HF-02 | Nouvelle carte → affichage → le mot est lu dans sa langue | E | ✅ | `widget/screens/quiz_screen#hands-free vocabulary awaits native configuration and both prompts`<br>`widget/screens/quiz_screen#each word read in its language` |
| HF-03 | Mot lu → fin de lecture → signal sonore puis écoute | E | ✅ | `widget/screens/quiz_screen#hands-free vocabulary awaits native configuration and both prompts`<br>`widget/screens/quiz_screen#recognizer preflight precedes first and retry opening cues`<br>`widget/screens/quiz_screen#native opening cue requires completion across failures` |
| HF-04 | Bonne réponse dite → verdict → « Juste ! » affiché, la réponse n’est pas relue | E | ✅ | `unit/quiz/audio_policy#hands-free speaks only when the answer was wrong`<br>`widget/screens/quiz_screen#a right spoken answer shows JUSTE and is not read back` (partie : « Juste ! » à l'écran, sans relecture) |
| HF-05 | Bonne réponse → verdict → note « bon » enregistrée | E | ✅ | `widget/screens/quiz_screen#a hands-free verdict advances once after background and resume`<br>`widget/screens/quiz_screen#a right spoken answer shows JUSTE and is not read back` |
| HF-06 | Bonne réponse → verdict → carte suivante automatique | E | ✅ (le test Data prouve la session de grammaire, que le test Widget ne couvre pas) | `integration/grammar_session#a hands-free correct answer advances only after its audio window` (partie : le passage automatique d'une session de grammaire)<br>`widget/screens/quiz_screen#a whole hands-free session runs to its summary without a` |
| HF-07 | Mauvaise réponse → verdict → bonne réponse lue | E | ✅ | `unit/quiz/audio_policy#hands-free speaks only when the answer was wrong`<br>`widget/screens/quiz_screen#a wrong spoken answer reads the right one aloud and is` (partie : la bonne réponse lue pendant une session) |
| HF-08 | Mauvaise réponse → verdict → note « à revoir » enregistrée | E | ✅ | `unit/quiz_orchestration/voice_turn_machine#a real wrong answer grades wrong`<br>`widget/screens/quiz_screen#a wrong spoken answer reads the right one aloud and is` (partie : la note enregistrée par l'écran) |
| HF-09 | Rien entendu → fin d'écoute → nouvel essai, « essai n/N » | E | ✅ | `unit/quiz_orchestration/voice_turn_machine#silence retries with the prompt`<br>`widget/screens/quiz_screen#silence retries with essai n/3, skips ungraded, then pauses` (partie : « essai n/3 » à l'écran) |
| HF-10 | Dernier essai sans réponse → fin → carte passée sans note | E | ✅ | `unit/quiz_orchestration/voice_turn_machine#silence NEVER grades wrong`<br>`widget/screens/quiz_screen#silence retries with essai n/3, skips ungraded, then pauses` (partie : la carte passée sans note à l'écran) |
| HF-11 | Mal compris → fin → « Je n'ai pas bien compris — répète » | M | ✅ (corrigé le 6 décembre, règle de Thomas : « pas 100 % sûr » se lit sur l’analyse, les moteurs ne donnant pas de confiance utilisable ; une réponse fausse qui ressemble à la bonne (score de 0,55 ou plus, la tolérance Souple) fait dire « Je n’ai pas bien compris — répète » et redonne un essai ; au dernier essai elle est notée fausse ; jamais en grammaire, notée sur la forme exacte) | `unit/quiz_orchestration/unsure_miss#a wrong answer close to the right one is not sure`<br>`unit/quiz_orchestration/unsure_miss#grammar is graded on the exact form, never close`<br>`unit/quiz_orchestration/voice_turn_machine#an unsure wrong answer asks again`<br>`widget/screens/quiz_screen#an unsure wrong answer says it was not understood and` (partie : « répète » dit et affiché à l'écran) |
| HF-12 | Silence prolongé → attente → pause « Je ne t'entends pas » | M | ✅ | `unit/quiz_orchestration/voice_turn_machine#two silent-skipped cards in a row pause the session`<br>`widget/screens/quiz_screen#silence retries with essai n/3, skips ungraded, then pauses` (partie : la pause à l'écran) |
| HF-13 | En écoute → Pause → écoute arrêtée, aucune relance | E | ✅ | `widget/screens/quiz_screen#hands-free pause cancels the scheduled retry`<br>`widget/screens/quiz_screen#Pause stops the open microphone and nothing relaunches it` |
| HF-14 | En compte à rebours → Pause → ni signal ni écoute | E | ✅ | `widget/screens/quiz_screen#hands-free pause during countdown` |
| HF-15 | En pause → Reprendre (ou Entrée) → la carte reprend | E | ✅ | `widget/screens/quiz_screen#Enter resumes an automatic hands-free pause`<br>`widget/screens/quiz_screen#native opening cue requires completion across failures` |
| HF-16 | Carte → Répéter → le mot est relu | M | ✅ | `widget/screens/quiz_screen#vocabulary prompt can be repeated after failure`<br>`widget/screens/quiz_screen#Répéter reads the word again before any failed attempt` |
| HF-17 | Carte → Passer → carte reportée plus loin, sans note | M | ✅ | `integration/grammar_session#each replay once without grading` (partie : le report dans une session de grammaire)<br>`widget/screens/quiz_screen#hands-free deferred cards show their actual retry position` |
| HF-18 | Fin des cartes → signal de fin → attend la fermeture du micro | M | ✅ | `widget/screens/quiz_screen#the hands-free end cue waits for the capture to close` |
| HF-19 | Cartes reportées → affichage → position de relance juste | F | ✅ | `widget/screens/quiz_screen#hands-free deferred cards show their actual retry position` |
| HF-20 | Leçon de grammaire en mains libres → carte → consigne lue | M | ✅ | `widget/screens/quiz_screen#hands-free awaits the grammar instruction and word on both cards` |
| HF-21 | Lecture de la consigne en échec → carte → message et « Répéter » | M | ✅ | `widget/screens/quiz_screen#grammar TTS failure permits a retry` |
| HF-22 | Fin de session → historique → la session mains libres y est | E | ✅ | `flows/hands_free_flow#a hands-free review chosen on the daily path runs to its` |
| HF-23 | Appel entrant pendant la session → fin d'appel → pause propre puis reprise | E | 🟡 (mise en arrière-plan seulement, pas un vrai appel) | `widget/screens/quiz_screen#a hands-free verdict advances once after background and resume` |
| HF-24 | Écran verrouillé → session → continue ou se met en pause proprement | E | 📵 (recette physique V1-20) |  |
| HF-25 | Casque Bluetooth ou voiture → session → son et micro par le casque | M | 📵 (recette physique V1-20) |  |

## 14. Révision espacée dans le temps

| ID | Étant donné → quand → alors | R | Statut | Preuve |
|---|---|---|---|---|
| SRS-01 | Carte notée « bon » aujourd'hui → avant le jour de sa date (aujourd'hui) → elle n'est pas due | E | ✅ | `flows/spaced_review_flow#a card known today is not due before its date` (partie : une note « bon » du jour place la date au lendemain, vu depuis l'accueil)<br>`integration/progress_repository#excludes future-scheduled cards` |
| SRS-02 | Même carte → le jour de sa date → elle est due | E | ✅ (due dès le début de sa journée, règle de l'[ADR du 4 décembre](../decisions/2026-12-04-word-forms-edits-and-due-day.md), corrigée sur décision de Thomas du 6 décembre) | `integration/progress_repository#a card is due from the start of its review day`<br>`integration/smart_lists#the daily counter counts a card due later today`<br>`integration/progress_repository#a list session loads a card due later today before a new card`<br>`integration/progress_repository#a list session offers a card dated tomorrow only as an early`<br>`integration/smart_lists#SQLite and Dart agree on the start of tomorrow` |
| SRS-03 | Même carte → le jour de sa date → l'accueil la compte dans « à revoir » | E | ✅ | `flows/spaced_review_flow#comes back on the home screen and in the review on its date` (partie : la carte revient sur l'accueil le jour de sa date)<br>`integration/smart_lists#the daily counter counts a card due later today` |
| SRS-04 | Même carte → le jour de sa date → la révision du jour (« Choisir le mode ») la propose | E | ✅ | `flows/spaced_review_flow#comes back on the home screen and in the review on its date` |
| SRS-05 | Carte notée « à revoir » → peu après → elle redevient due | E | ✅ | `integration/progress_repository#an Again grade comes back due a short time later` |
| SRS-06 | Intervalles successifs « bon » → plusieurs révisions → les intervalles grandissent | E | ✅ | `integration/progress_repository#Good grades given on each date make the intervals grow` |
| SRS-07 | Une rechute après plusieurs « bon » → noter « à revoir » → l'intervalle repart court | E | ✅ | `integration/progress_repository#an Again grade after several Good ones restarts with a short` |
| SRS-08 | 30 jours d'absence → rouvrir → toutes les cartes en retard sont dues, sans erreur | E | ✅ | `flows/spaced_review_flow#after 30 days away every card is due` |
| SRS-09 | Plus de cartes dues que la taille de session → réviser → session plafonnée, le reste attend | M | ✅ | `integration/quiz_load_cards#both directions fill a due-only limit` |
| SRS-10 | Changement d'heure (été / hiver) → le lendemain → les cartes prévues sont dues | M | 🟡 (temps écoulé dans le calcul ; aucun changement d’heure simulé) | `unit/quiz/fsrs_algorithm#recall uses elapsed time` |
| SRS-11 | Changement de fuseau → rouvrir → pas de carte perdue ni de date absurde | M | ❌ |  |
| SRS-12 | Heure du téléphone reculée → rouvrir → pas de planification négative | M | ✅ | `flows/spaced_review_flow#with the phone clock set two days back` |
| SRS-13 | Mot en révision depuis 21 jours → calcul → « maîtrisé » | M | ✅ | `unit/quiz/fsrs_algorithm#review + >= 21 scheduled days → mastered` |

## 15. Série

| ID | Étant donné → quand → alors | R | Statut | Preuve |
|---|---|---|---|---|
| STRK-01 | Pas de série → étudier → série de 1 | E | ✅ (hors ligne ; le serveur reçoit le jour à la reconnexion, [ADR du 4 décembre](../decisions/2026-12-04-offline-streak.md)) | `flows/streak_flow#offline, a first session starts a 1-day streak` (partie : la session enregistre le jour, l'accueil l'affiche et le serveur le reçoit à la reconnexion)<br>`unit/social/streak#no study anywhere shows 0, a first local day shows 1` |
| STRK-02 | Série de N étudiée hier → étudier aujourd'hui → N+1 | E | ✅ (hors ligne, puis le serveur arrive au même chiffre après la synchro) | `flows/streak_flow#a streak confirmed yesterday grows by one with a session` (partie : la session du lendemain enregistre le jour, l'accueil l'affiche et le serveur suit)<br>`unit/social/streak#a local day today extends the chain the server confirmed`<br>`unit/providers/displayed_streak_provider#a screen left open across midnight counts the new day` |
| STRK-03 | Série de N → étudier deux fois le même jour → toujours N | E | ✅ (à l’écran pour N = 1 et N = 5 ; le jour n’est rejoué qu’une fois au serveur) | `flows/streak_flow#offline, a first session starts a 1-day streak`<br>`flows/streak_flow#a streak confirmed yesterday grows by one with a session` |
| STRK-04 | Série de N, un jour manqué → étudier → 1 | E | ✅ (après un jour manqué la série affichée tombe à 0, puis 1 à la session, hors ligne ; le serveur suit à la synchro) | `flows/streak_flow#after a missed day the streak is lost` (partie : la session après un jour manqué, affichée à l'accueil et reçue par le serveur)<br>`unit/social/streak#after a missed day, studying today restarts at 1` |
| STRK-05 | Session commencée avant minuit, finie après → fin → la bonne journée compte | M | ✅ (le jour civil de fin de session compte, comme le dit la [synchronisation](../synchronization.md)) | `widget/screens/quiz_screen#a session started before midnight and finished after counts` |
| STRK-06 | Série de N → accueil, profil, statistiques → N affiché partout | M | ✅ | `widget/screens/profile_stats_screen#home, profile and statistics show the same streak` (partie : les trois écrans montrent le même chiffre)<br>`unit/providers/displayed_streak_provider#a screen left open across midnight counts the new day` |
| STRK-07 | Meilleure série → afficher au profil → juste | F | ✅ | `widget/screens/profile_stats_screen#the profile best streak is the longest one, never below` |

## 16. Leçons de grammaire

| ID | Étant donné → quand → alors | R | Statut | Preuve |
|---|---|---|---|---|
| GRAM-01 | Vocabulaire requis non connu → ouvrir la leçon → verrouillée | E | ✅ | `flows/grammar_lesson_flow#a locked lesson leads to its vocabulary` |
| GRAM-02 | Leçon verrouillée → toucher le vocabulaire requis → ouvre cette liste | M | ✅ | `flows/grammar_lesson_flow#a locked lesson leads to its vocabulary` |
| GRAM-03 | 80 % au total et 70 % par liste connus → ouvrir → débloquée | E | ✅ | `unit/grammar/grammar_provider#saved progress at 80% overall with both lists at 70% unlocks`<br>`integration/list_stats#80% weighted progress unlocks` (partie : le total pondéré par le nombre de mots, sur des listes de tailles différentes)<br>`widget/screens/grammar_screen#an unlocked rule shows mastery progress and opens its lesson` (partie : l'écran montre la leçon débloquée) |
| GRAM-04 | 79 % au total → ouvrir → toujours verrouillée | E | ✅ | `unit/grammar/grammar_provider#saved progress at 79% overall keeps the lesson locked`<br>`integration/list_stats#weighted total prevents` (partie : le total pondéré par le nombre de mots, sur des listes de tailles différentes)<br>`widget/screens/grammar_screen#a locked rule shows the unlock bar` (partie : l'écran montre la leçon verrouillée) |
| GRAM-05 | Une liste requise à 69 % → ouvrir → toujours verrouillée | E | ✅ | `unit/grammar/grammar_provider#saved progress with one list at 69% keeps the lesson locked`<br>`widget/screens/grammar_screen#a locked rule shows the unlock bar` (partie : l'écran montre la leçon verrouillée) |
| GRAM-06 | Leçon débloquée → Lire la leçon → pages dans l'ordre | M | ✅ | `widget/screens/grammar_lesson_screen#keeps reading and pagination` |
| GRAM-07 | Page d'exemple → Voir le détail → traduction affichée | F | ✅ | `widget/screens/grammar_lesson_screen#opens contextual example details` |
| GRAM-08 | Dernière page → Passer aux exercices → préparation de session | M | ✅ | `widget/screens/grammar_lesson_screen#continues from the final lesson page to practice` |
| GRAM-09 | Exercice de particule → bonne réponse → acceptée | E | ✅ | `unit/grammar/grammar_drill_generator#particle drills apply the rule correctly`<br>`integration/grammar_session#catalog nouns take the topic particle of their last sound` (partie : les vrais mots du catalogue)<br>`integration/grammar_session#catalog nouns take the subject and object particles` (partie : les vrais mots du catalogue)<br>`integration/grammar_session#a decomposed Korean catalog word still takes the batchim particle` (partie : un vrai mot du catalogue décomposé) |
| GRAM-10 | Exercice de conjugaison → bonne réponse → acceptée | E | ✅ | `unit/grammar/grammar_drill_generator#conjugation drills use only verbs`<br>`integration/grammar_session#catalog verbs take the Korean polite present` (partie : les vrais verbes du catalogue)<br>`integration/grammar_session#KO to FR present cards grade the lesson forms from the catalog` (partie : les vrais verbes du catalogue, sens KO→FR)<br>`integration/grammar_session#English catalog drills admit authored forms of to be busy` (partie : le vrai catalogue anglais)<br>`integration/grammar_session#Italian catalog present grades studi for studiare in p2sg` (partie : le vrai catalogue italien) |
| GRAM-11 | Exercice de négation → bonne réponse → acceptée | E | ✅ | `integration/grammar_session#real Korean negation grades` |
| GRAM-12 | Chaque règle embarquée → ses vecteurs → tous passent | E | ✅ | `unit/grammar/korean_grammar#EVERY authored test vector`<br>`unit/grammar/latin_grammar#every authored test vector passes through the module` |
| GRAM-13 | Exercice écrit réussi → fin → la maîtrise de la règle augmente | E | ✅ | `integration/grammar_session#a correct typed answer records rule progress` |
| GRAM-14 | Exercice en cartes → fin → la maîtrise ne bouge pas | E | ✅ | `integration/grammar_session#cartes NEVER records grammar progress` |
| GRAM-15 | Maîtrise atteinte → liste des leçons → « Maîtrisée » | M | ✅ | `widget/screens/grammar_screen#a mastered rule keeps its reader` (partie : « Maîtrisée » à l'écran)<br>`unit/grammar/grammar_provider#derives locked, unlocked and mastered` |
| GRAM-16 | Pour chaque direction V1 → Leçons → des leçons, ou « arrive bientôt » | E | ✅ | `unit/grammar/grammar_provider#loads every shipped grammar curriculum`<br>`widget/screens/grammar_screen#hub lists the lessons of` (partie : l'écran Leçons pour chaque direction) |
| GRAM-17 | Pas assez de vocabulaire maîtrisé → s'entraîner → message, pas de session vide | M | ✅ | `widget/screens/grammar_reader_eligibility#its drill explains the missing ` |
| GRAM-18 | Leçon introuvable → ouvrir → message traduit | F | ✅ | `widget/screens/grammar_lesson_screen#shows the unavailable-lesson message` |

## 17. Niveau 0 hangul

| ID | Étant donné → quand → alors | R | Statut | Preuve |
|---|---|---|---|---|
| HAN-01 | Direction vers le coréen → ouvrir → le Niveau 0 est proposé | E | ⏳ (Niveau 0 pas encore livré) |  |
| HAN-02 | Niveau 0 → exercice → aucun audio requis | E | ⏳ (Niveau 0 pas encore livré) |  |
| HAN-03 | Exercice de reconnaissance → bonne réponse → acceptée | E | ⏳ (Niveau 0 pas encore livré) |  |
| HAN-04 | Exercice de reconnaissance → mauvaise réponse → refusée, bonne affichée | E | ⏳ (Niveau 0 pas encore livré) |  |
| HAN-05 | Niveau 0 terminé → progrès → enregistré | M | ⏳ (Niveau 0 pas encore livré) |  |

## 18. Progrès et statistiques

| ID | Étant donné → quand → alors | R | Statut | Preuve |
|---|---|---|---|---|
| STAT-01 | N sessions → Statistiques → « Sessions » vaut N | M | ✅ | `integration/quiz_session_history#completed quiz survives` (partie : la session relue après réouverture de la vraie base)<br>`integration/quiz_session_dao#the statistics totals cover every session` (partie : les totaux de la vraie requête)<br>`widget/screens/profile_stats_screen#the summary counts every session and card` |
| STAT-02 | N cartes étudiées → Statistiques → « Cartes » vaut N | M | ✅ | `integration/quiz_session_history#completed quiz survives` (partie : la session relue après réouverture de la vraie base)<br>`integration/quiz_session_dao#the statistics totals cover every session` (partie : les totaux de la vraie requête)<br>`widget/screens/profile_stats_screen#the summary counts every session and card` |
| STAT-03 | N mots maîtrisés → Statistiques → « Maîtrisés » vaut N | M | 🟡 (le chiffre vient du dernier bilan : après une remise à zéro, une liste supprimée ou une synchro, il reste l’ancien jusqu’à la session suivante ; les bilans d’avant le 6 décembre gardent leur compte doublé, décision de Thomas du 6 décembre) | `integration/progress_repository#a mastered word counts as one mastered word` (partie : le compte de la base)<br>`integration/quiz_session_history#completed quiz survives` (partie : la session relue après réouverture de la vraie base)<br>`widget/screens/profile_stats_screen#the summary counts every session and card` |
| STAT-04 | Sessions dans deux directions → Statistiques → totaux justes (V1-13) | M | ✅ | `integration/progress_repository#one word mastered in both directions counts once` (partie : le compte de la base, deux directions)<br>`integration/quiz_session_history#completed quiz survives` (partie : la session relue après réouverture de la vraie base)<br>`integration/quiz_session_dao#the statistics totals cover every session` (partie : les totaux de la vraie requête)<br>`widget/screens/profile_stats_screen#the summary counts every session and card` |
| STAT-05 | Une session → historique → liste, score, sens, nombre de cartes | M | ✅ | `integration/quiz_session_history#completed quiz survives` (partie : la session relue après réouverture de la vraie base)<br>`widget/screens/quiz_screen#a finished session is recorded with its mode and direction`<br>`widget/screens/profile_stats_screen#a history row shows the list, the mode, the direction`<br>`flows/quiz_history_flow#a session with mistakes shows its score` (partie : la session finie à l'écran apparaît avec sa liste et son score sur l'écran Progrès) |
| STAT-06 | Aucune session → historique → « Aucune session pour l'instant » | F | ✅ | `widget/screens/profile_stats_screen#an empty history says there is no session yet` |
| STAT-07 | Mots maîtrisés dans le temps → courbe → points justes | F | ✅ (les points d’avant le 6 décembre gardent leur compte doublé, décision de Thomas du 6 décembre) | `integration/quiz_session_history#completed quiz survives` (partie : la session relue après réouverture de la vraie base)<br>`integration/quiz_session_dao#the mastered chart points are the recorded counts` (partie : les points de la vraie requête)<br>`widget/screens/profile_stats_screen#the mastered chart draws one point per session` |
| STAT-08 | Interface en anglais ou coréen → dates et nombres → format de cette langue (V1-13) | M | 🟡 (série et dates vérifiées ; nombres non formatés (« 1500 ») et pourcentage à la française (« 25 % ») quelle que soit la langue) | `widget/screens/profile_stats_screen#the streak and dates follow the ` |
| STAT-09 | Progrès ouvert depuis le profil → Retour → profil ; depuis l'onglet → reste dans l'onglet (V1-12) | F | ✅ | `widget/screens/profile_stats_screen#opened from the profile returns to the profile`<br>`widget/screens/profile_stats_screen#opened as a tab has no Back and stays` |
| STAT-10 | Une liste → Réinitialiser la progression → ses cartes redeviennent nouvelles | M | ✅ | `integration/list_stats#progress so its words are new again` |
| STAT-11 | Liste réinitialisée → autres listes → progrès intacts | M | ✅ | `integration/list_stats#does not touch another list` |

## 19. Rappels

| ID | Étant donné → quand → alors | R | Statut | Preuve |
|---|---|---|---|---|
| REM-01 | Premier lancement → ouvrir → rappel quotidien programmé à 09:00 | M | ✅ | `flows/reminder_flow#the daily reminder can be moved` (partie : le rappel armé au vrai démarrage de l'app)<br>`widget/screens/notification_settings_screen#renders with both toggles on by default and schedules 09:00` |
| REM-02 | Changer l'heure → valider → reprogrammé à la nouvelle heure | M | ✅ | `widget/screens/notification_settings_screen#picking a reminder time reschedules` |
| REM-03 | Nouvelle heure → relancer → heure gardée | M | ✅ | `flows/reminder_flow#the daily reminder can be moved` |
| REM-04 | Couper le rappel → toucher → programmation annulée | M | ✅ | `widget/screens/notification_settings_screen#turning the daily reminder off persists and cancels it` |
| REM-05 | Rappel coupé → relancer → reste coupé | M | ✅ | `widget/screens/notification_settings_screen#turning the daily reminder off persists and cancels it`<br>`flows/reminder_flow#a reminder turned off stays off after a relaunch` (partie : la relance ne réarme pas le rappel coupé et l'interrupteur reste coupé) |
| REM-06 | Journée non étudiée → 20 h → alerte de série programmée | M | ✅ | `unit/notifications/authenticated_reminders_policy#a streak not studied today arms its warning`<br>`unit/notifications/notification_schedule#active streak before 8 PM`<br>`unit/notifications/notification_schedule#Android schedules both notices in` |
| REM-07 | Journée étudiée → fin de session → alerte de série annulée | M | ✅ | `widget/screens/quiz_screen#offline quiz completion keeps the streak warning off` |
| REM-08 | Série vide ou expirée → programmer → pas d'alerte de série | M | ✅ | `unit/notifications/notification_schedule#no streak → skip`<br>`unit/notifications/authenticated_reminders_policy#no streak or an expired one arms no warning` |
| REM-09 | Autorisation accordée → demander → « Notifications activées ! » | M | ✅ | `widget/screens/notification_settings_screen#the permission tile asks the OS and reports` |
| REM-10 | Autorisation refusée → demander → « Permission refusée » | M | ✅ | `widget/screens/notification_settings_screen#the permission tile asks the OS and reports` |
| REM-11 | Alarme exacte refusée → demander → pas de faux « accordé » (M12) | M | 🐞 (M12) | `unit/notifications/notification_schedule#Android asks for notifications then exact alarms` |
| REM-12 | Notification de test → toucher → programmée dans 1 minute, sans toucher au rappel quotidien (M11) | F | 🐞 | `widget/screens/notification_settings_screen#(known defects)` |
| REM-13 | Langue d'interface changée → rappels → textes reprogrammés dans cette langue | M | ✅ | `flows/settings_flow#the dark theme and the English language apply` (partie : la langue changée à l'écran reprogramme le rappel)<br>`unit/notifications/authenticated_reminders_policy#a streak not studied today arms its warning`<br>`unit/notifications/notification_schedule#Android schedules both notices in` |
| REM-14 | Téléphone redémarré → rappels → toujours programmés | M | 📵 (recette physique V1-20) |  |
| REM-15 | Heure du rappel → arrivée → la notification s'affiche | M | 📵 (E2E du lot E ou recette V1-20) |  |
| REM-16 | Notification → toucher → l'app s'ouvre | M | 📵 (E2E du lot E ou recette V1-20) |  |

## 20. Réglages

| ID | Étant donné → quand → alors | R | Statut | Preuve |
|---|---|---|---|---|
| SETG-01 | Thème sombre → choisir → toute l'app en sombre | F | ✅ | `flows/settings_flow#the dark theme and the English language` (partie : toute l'app en sombre, pas seulement Réglages)<br>`widget/screens/settings_screen#tapping the dark theme pill` |
| SETG-02 | Thème système → choisir → suit le téléphone | F | ✅ | `flows/settings_flow#the dark theme and the English language` |
| SETG-03 | Langue anglaise → choisir → toute l'interface en anglais | E | 🟡 (écrans principaux (chaque onglet, parcours du jour, liste et ses mots) et une session de cartes jusqu’au bilan, textes affichés, infobulles et libellés du lecteur d’écran  ; seule l’absence de français est vérifiée, pas la présence de la langue choisie ; non parcourus : mains libres, modes écrire et voix, leçon de grammaire, import et export, premier lancement et sa préparation, statistiques avec des sessions, sous-écrans du profil (rappel, abonnement), modification ou suppression d’un mot, dialogues et messages éphémères) | `flows/interface_language_flow#English chosen in the settings leaves no French`<br>`flows/settings_flow#the dark theme and the English language` |
| SETG-04 | Langue coréenne → choisir → toute l'interface en coréen | E | 🟡 (écrans principaux (chaque onglet, parcours du jour, liste et ses mots) et une session de cartes jusqu’au bilan, textes affichés, infobulles et libellés du lecteur d’écran  ; seule l’absence de français est vérifiée, pas la présence de la langue choisie : en coréen, l’onglet Grammaire montre trois titres de règles en anglais (titres coréens absents de `assets/seed/grammar/ko/rules.json`, repli sur l’anglais ; contenu à compléter, décision de Thomas du 4 décembre) ; non parcourus : mains libres, modes écrire et voix, leçon de grammaire, import et export, premier lancement et sa préparation, statistiques avec des sessions, sous-écrans du profil (rappel, abonnement), modification ou suppression d’un mot, dialogues et messages éphémères) | `flows/interface_language_flow#Korean chosen in the settings leaves no French` |
| SETG-05 | Langue choisie → relancer → langue gardée | E | ✅ | `flows/relaunch_flow#the theme, language, voice speed, reminder and direction` |
| SETG-06 | Vitesse de lecture lente → lire un mot → lu plus lentement | M | ✅ | `widget/screens/settings_screen#selecting the fast speech option persists rate 1.1` (partie : le choix à l'écran est enregistré)<br>`unit/audio/audio_provider#the player reading words uses the chosen speech rate`<br>`unit/audio/flutter_tts_service#mobile release keeps queued requests fenced`<br>`unit/audio/audio_player_service#premium playback uses a cached Storage clip at the chosen` |
| SETG-07 | Tonalité → lire un mot → tonalité appliquée | F | 🟡 (la voix de l’appareil reçoit la tonalité ; les enregistrements gardent la leur) | `unit/settings/settings_provider#setPitch updates + persists`<br>`unit/audio/audio_provider#the player reading words uses the chosen speech rate`<br>`unit/audio/flutter_tts_service#mobile release keeps queued requests fenced` |
| SETG-08 | Tolérance vocale → répondre → tolérance appliquée | M | ✅ | `widget/screens/settings_screen#stores the voice threshold` (partie : le réglage choisi à l'écran est enregistré)<br>`unit/core/answer_validator#drivingThreshold is tunable`<br>`widget/screens/quiz_screen#near-miss spoken answer under` (partie : la tolérance appliquée pendant la session) |
| SETG-09 | Temps d'écoute de N s → écouter → l'écoute dure N s | M | 🟡 (bornes du réglage ; la durée d’écoute n’est pas vérifiée) | `unit/settings/settings_provider#values are clamped to 3–15 seconds` |
| SETG-10 | Moteur vocal → choisir → ce moteur est utilisé | M | ✅ | `widget/screens/settings_screen#choosing the System engine stores it`<br>`widget/screens/quiz_screen#near-miss spoken answer under`<br>`widget/screens/quiz_screen#System starts without consulting the connectivity`<br>`widget/screens/quiz_screen#a rejected connectivity channel lets Course continue` |
| SETG-11 | V1 → ouvrir les réglages → aucune section compte, abonnement, déconnexion (V1-06) | E | 🐞 (les réglages montrent encore COMPTE, ABONNEMENT avec « Passer Premium », et « Se déconnecter » ; à inverser avec V1-06) | `flows/v1_scope_flow#the V1 settings still show the account, subscription and` |

## 21. Interface, langue et accessibilité

| ID | Étant donné → quand → alors | R | Statut | Preuve |
|---|---|---|---|---|
| UI-01 | Fichiers de traduction → comparer → fr, en, ko ont les mêmes clés | E | ✅ | `seed/v1_content_matrix#fr, en and ko interfaces carry the same translation keys` |
| UI-02 | Écrans V1 → analyse automatique → aucun texte affiché codé en dur | E | 🐞 (deux textes codés en dur connus) | `flows/navigation_flow#an unknown address shows the not-found page`<br>`flows/import_list_flow#damaged one is refused` |
| UI-03 | Chaque parcours V1 → en anglais → aucun texte français | E | 🟡 (écrans principaux (chaque onglet, parcours du jour, liste et ses mots) et une session de cartes jusqu’au bilan, textes affichés, infobulles et libellés du lecteur d’écran  ; seule l’absence de français est vérifiée, pas la présence de la langue choisie ; non parcourus : mains libres, modes écrire et voix, leçon de grammaire, import et export, premier lancement et sa préparation, statistiques avec des sessions, sous-écrans du profil (rappel, abonnement), modification ou suppression d’un mot, dialogues et messages éphémères) | `flows/interface_language_flow#English chosen in the settings leaves no French` |
| UI-04 | Chaque parcours V1 → en coréen → aucun texte français ni débordement | E | 🟡 (écrans principaux (chaque onglet, parcours du jour, liste et ses mots) et une session de cartes jusqu’au bilan, textes affichés, infobulles et libellés du lecteur d’écran  ; seule l’absence de français est vérifiée, pas la présence de la langue choisie ; non parcourus : mains libres, modes écrire et voix, leçon de grammaire, import et export, premier lancement et sa préparation, statistiques avec des sessions, sous-écrans du profil (rappel, abonnement), modification ou suppression d’un mot, dialogues et messages éphémères) | `flows/interface_language_flow#Korean chosen in the settings leaves no French` |
| UI-05 | Chaque bouton des écrans V1 → lecteur d'écran → un nom compréhensible (V1-11) | M | 🐞 (chaque onglet garde des boutons sans nom pour le lecteur d’écran ; V1-11) | `flows/accessibility_flow#the main tabs still miss screen-reader names` |
| UI-06 | Chaque bouton des écrans V1 → mesurer → zone tactile ≥ 48 dp (V1-11) | M | 🐞 (l’avatar de l’accueil et les barres de progression des leçons font moins de 48 dp ; V1-11) | `flows/accessibility_flow#the main tabs still miss screen-reader names` |
| UI-07 | Textes en clair et en sombre → mesurer → contraste suffisant (V1-11) | M | 🐞 (deux textes, dans Listes et Profil, sont juste sous le contraste demandé, en thème clair ; le sombre n’est pas mesuré ; V1-11) | `flows/accessibility_flow#the main tabs still miss screen-reader names` |
| UI-08 | Bibliothèque → clavier seul → tout est atteignable (V1-11) | M | 🟡 (lignes de mots seulement) | `widget/screens/list_detail_screen#word row edit and delete are usable by keyboard` |
| UI-09 | Écrans V1 → petit écran et texte ×2 → aucun débordement | M | 🟡 (parcours du jour seulement) | `widget/screens/daily_path_screen#small screen and large text keep the path usable` |
| UI-10 | Hors session → bouton retour Android → retour logique, pas de sortie surprise | M | 🐞 (le Retour système sur la racine d'un onglet ferme l'app ; le bouton Retour de la bibliothèque revient bien au chemin du jour, d'après le test widget « library Back returns to the daily path », qui passe ; V1-25) | `flows/navigation_flow#system Back on a tab root closes the app` |
| UI-11 | Adresse inconnue → ouvrir → page traduite (V1-06) | F | 🐞 (V1-06) | `flows/navigation_flow#an unknown address shows the not-found page` |
| UI-12 | Écrans clés → capture → identique à la référence | M | ⏳ (tests de rendu du lot F) |  |

## 22. Contenu embarqué

| ID | Étant donné → quand → alors | R | Statut | Preuve |
|---|---|---|---|---|
| CONT-01 | Chaque liste de départ des 6 directions → lire → mots présents dans les deux langues | E | ✅ | `seed/seed_catalog_validity#every studyable language fully covers the registry`<br>`seed/seed_catalog_validity#registry: list ids unique, concept ids unique` |
| CONT-02 | Chaque mot de départ → lire → pas de traduction vide | E | ✅ | `seed/seed_catalog_validity#every studyable language fully covers the registry` |
| CONT-03 | Chaque leçon → chaque langue d'interface → textes présents | M | ✅ | `seed/seed_catalog_validity#grammar curricula` |
| CONT-04 | Exemples et traductions → relecture → pas de faux sens | M | 🟡 (relecture humaine) | `seed/v1_content_matrix#content review manifest` |

---
