# Plan — tests mesurés par comportement

**Validé par Thomas le 2 décembre 2026.** Il prend la suite du
[plan du 30 novembre](2026-11-30-test-pyramid.md) après son lot 3 : la cible
« 90 % de lignes » cède la place au catalogue des comportements. Une PR par lot,
dans l'ordre ; chaque lot ne démarre qu'avec l'accord de Thomas. La pyramide de
[writing-tests.md §1](../tests/writing-tests.md#1-the-test-pyramids) reste la
règle : chaque comportement se prouve à l'étage le plus bas qui le peut.

## Pourquoi on change

Les 90 % comptaient les lignes exécutées par les tests. Ce chiffre ne dit pas si
un comportement est vérifié : une ligne peut tourner sans qu'aucun test ne
contrôle son résultat, et un risque comme « une mise à jour efface les données »
ne correspond à aucune ligne manquante. Au lot 3, on avait 90,2 % de lignes alors
que la mise à jour, la relance de l'app, le mains libres de bout en bout et la
révision sur plusieurs jours n'étaient pas testés.

On mesure maintenant trois choses, dans cet ordre d'importance :

1. **Les comportements** : la part des comportements V1 du
   [catalogue](../tests/behaviours.md) qui ont un test qui les prouve. C'est
   l'indicateur principal et le contrôle CI.
2. **La force des tests (mutation)** : sur la logique cœur, la part des erreurs
   volontaires que les tests attrapent (lot D).
3. **Les lignes** : un filet contre le code mort, plus un objectif. Le plancher
   de 90 % de `tool/check-coverage.ps1` reste en place pour l'instant
   (décision de Thomas du 3 décembre), à rediscuter quand le contrôle par
   comportements sera strict.

## Comment ça marche

- **Catalogue** : [`docs/tests/behaviours.md`](../tests/behaviours.md), 291
  comportements atomiques en 22 zones. Un comportement = une action + un
  résultat observable = au moins un test. Chaque ligne a un identifiant
  (`HF-01`), un risque E/M/F, un statut et ses preuves. Il remplace
  `feature-coverage.md`, archivé dans
  [docs/archive/tests/](../archive/tests/feature-coverage.md).
- **Preuves** : une colonne du catalogue cite chaque test par
  `dossier/fichier#fragment` (chemin sous `test/` sans `_test.dart`, morceau
  littéral du titre). On ne renomme pas les 1 400 tests existants. Le fichier
  et le fragment sont vérifiés à chaque CI.
- **Statuts** : ✅ vérifié, 🟡 partiel, 🐞 défaut connu enregistré, ❌ non testé,
  📵 appareil seulement, ⏳ fonction pas encore livrée. Le catalogue les définit.
- **Contrôle CI** : `tool/check-behaviours.ps1`, dans `pr-validation.yml` et
  `test.yml`. Il échoue si une preuve ne se trouve dans aucun titre de test,
  si un statut ne va pas avec ses preuves, si une ligne est mal formée, ou si
  le nombre de comportements **E** ❌ dépasse son plafond. Sur une PR, il
  refuse aussi qu'un E ❌ de la base sorte du compte sans preuve (sauf
  reclassement noté « reclassé : ») et que le plafond monte (sauf
  d'un cran par ligne notée « ajouté : » ou « rétrogradé : »). Il écrit le
  tableau par risque dans le résumé CI. Depuis le 6 décembre, il affiche aussi
  la couverture par comportement et refuse qu'une ligne couverte cesse de
  l'être sans une nouvelle raison « rétrogradé : », ou qu'une ligne non
  couverte sorte du compte sans une nouvelle raison « reclassé : » ([plan du 6 décembre](2026-12-06-behaviour-coverage-90.md)).
- **Plafond** : 51 comportements E ❌ au lot A. Chaque PR qui en prouve un
  baisse le plafond dans le même commit ; il ne remonte jamais. Il vaut 0 à la
  fin du lot B : à partir de là, aucun comportement E sans test.
- **Sortie V1** : tous les comportements E sont ✅, ou 📵 et couverts par la
  recette physique V1-20 ; plus aucun 🐞 E.

## Bilan au lot A

Photo du 2 décembre 2026 ; le résumé CI donne les chiffres à jour. Sur 148
comportements E : 20 ✅, 69 🟡, 2 🐞, **51 ❌**, 2 📵, 4 ⏳. Les six passes de
revue du lot A ont fait redescendre plus de 50 ✅ en 🟡 ou en ❌ : la règle est qu'un ✅ prouve tout le
résultat écrit, là où la ligne le place, et non une règle pure isolée.

## Les lots

Lots 0 à 3 : faits, voir le [plan du 30 novembre](2026-11-30-test-pyramid.md)
(pyramide, plancher CI, tests V1 manquants, étage Flow, PR nº 37).

### Lot A — Catalogue et contrôle par comportement
- **But** : que la CI mesure les comportements et bloque toute hausse des
  comportements E sans test.
- **Fichiers** : `docs/tests/behaviours.md`, `tool/check-behaviours.ps1`, les
  deux workflows, ce plan, liens de l'ancienne couverture fonctionnelle mis à
  jour. Aucun code produit ni test modifié (un seul commentaire de test
  pointait vers l'ancienne page).
- **Fin** : CI verte, tableau dans le résumé CI, plafond à 51.

### Lot B — Les comportements E manquants, dans l'ordre de Thomas
0. **Mises à jour de la base** (en tête, décision de Thomas du 3 décembre) :
   UPG-01 à UPG-08. Le schéma réel de chaque version présente dans `main`
   (1, 2, 10 à 15) est extrait de son commit dans
   `test/fixtures/database_schemas/`. Les versions 3 à 9 n'ont existé que sur
   la branche multi-langue écrasée dans le commit 931913d, jamais diffusée
   (confirmé par Thomas le 3 décembre) : UPG-01 ne les couvre pas. Le test
   d'UPG-08 a trouvé un défaut : une mise à jour arrêtée au milieu laissait la
   base à moitié migrée, et l'app ne l'ouvrait plus jamais. Thomas a choisi de
   le corriger dans ce lot : toutes les étapes, et l'écriture de la nouvelle
   version, tournent dans une seule transaction.
1. **Relancer l'app garde les données** : LIFE-01 à LIFE-05, LIFE-07 à LIFE-09
   sur une vraie relance, SETG-05. L'outil Flow apprend à rouvrir la même base
   sur fichier (`relaunchFlowApp`, avec les préférences enregistrées). Fait le
   3 décembre : tout est vérifié sauf LIFE-05, enregistré en défaut connu. Sans
   réseau, la série affichée tombe à 0, car elle ne vient que du profil
   serveur ; la correction relève de V1-03 et V1-04 (identité locale). La
   relance est une fermeture propre : un arrêt brutal (LIFE-10 à LIFE-12)
   demandera une autre variante. Dette : le test retrouve le menu d'une carte
   de liste par le nom d'une classe privée, ferme le choix de langue par un
   clic à des coordonnées fixes et lit des textes traduits ; des `WidgetKeys`
   les remplaceront dans une PR qui peut toucher `lib/`.
2. **Mains libres de bout en bout** : HF-01, HF-22, puis HF-02, HF-05 et HF-06
   dans le parcours complet, avec le simulateur de reconnaissance et une voix
   simulée. HOME-05 et HOME-06 (démarrer dans le mode choisi) suivent.
   Fait le 3 décembre (`test/flows/hands_free_flow_test.dart`) : les cartes
   sont rendues dues en avançant leur date de révision, comme après un jour.
   Le simulateur saute la vraie écoute (passage du haut-parleur au micro,
   course des moteurs) : les tests de widget de `quiz_screen` les prouvent
   carte à carte, mais aucun ne va jusqu'au bilan. HF-01 reste donc 🟡 ; le
   lot E le prouvera sur appareil. Depuis le 6 décembre, HF-01 est ✅ (test
   de widget jusqu'au bilan avec la vraie écoute, plan du 6 décembre).
3. **Modifier ou supprimer un mot, puis étudier** : WORD-04, WORD-06, WORD-07,
   WORD-11, WORD-12 dans un parcours. Pour WORD-08, Thomas a tranché le
   4 décembre : un mot modifié compte comme un mot supprimé puis un nouveau
   mot, qui repart de zéro (précision ajoutée à l'ADR) ; le test viendra avec
   la correction (finalement écrit avant, en défaut connu : voir l'étape 17). Fait le 4 décembre
   (`test/flows/word_change_flow_test.dart`) : WORD-06, WORD-07, WORD-11 et
   WORD-12 sont vérifiés. WORD-04 est enregistré en défaut connu : un texte
   tapé déjà composé est gardé à l'identique, mais un texte collé en forme
   décomposée (é écrit e + accent) est enregistré tel quel, sans passage en
   NFC. La vérification des réponses de vocabulaire ne normalise pas cette
   forme : le même mot tapé normalement (« été ») est alors refusé au quiz.
   Thomas a choisi de normaliser le 4 décembre (voir ses décisions) ; la
   correction relève d'une PR qui touche `lib/`. Le test a aussi montré que le bouton « Nouvelle liste »
   couvre le milieu de la dernière carte de liste sur un écran de téléphone :
   la nouvelle liste peut finir en dernier, car les listes sont triées sur leur
   date de changement, à la seconde, sans second critère. Le test touche la
   partie visible ; la correction (second critère de tri, marge basse à la
   hauteur du bouton) relève d'une PR qui touche `lib/`. Les parcours
   `own_list_flow_test` et `relaunch_flow_test` touchent encore le centre de
   la carte : la PR des `WidgetKeys` partagera ces aides dans `flow_app.dart`.
   WORD-07 est prouvé sur une réécriture éloignée ; une ancienne forme à une
   faute près reste acceptée, par la tolérance voulue de la vérification.
4. **Niveau 0 hangul** : HAN-01 à HAN-05 restent ⏳ ; leurs tests arrivent avec
   la fonction.
5. **Révision espacée sur plusieurs jours** : SRS-03, SRS-04, SRS-08, SRS-11,
   SRS-12, avec une horloge contrôlée. Fait le 4 décembre
   (`test/flows/spaced_review_flow_test.dart`) : l'app lit l'heure partout
   avec `DateTime.now()`, et une horloge contrôlée demanderait une dépendance
   (`clock`) et de toucher `lib/`. Le test fait donc passer le temps en
   reculant les dates de révision enregistrées (progression, sessions,
   réponses), puis rouvre l'app sur la même base pour l'absence de 30 jours
   et l'heure reculée. Cela revient au même pour les cartes dues et leur
   planification, qui comparent ces dates à l'heure actuelle ; les jours
   d'étude et la série ne sont pas décalés, ce substitut ne vaut donc pas
   pour eux. L'ancien libellé de SRS-04 citait « Prendre la carte », qui
   ouvre la découverte d'une liste : la ligne cite désormais la révision du
   jour, comme HOME-04, prouvée par le même parcours. Avant les 30 jours et
   l'heure reculée, les cartes sont apprises (état « review ») et l'une est
   oubliée (« relearning ») : c'est dans ces états que la planification
   dépend du temps écoulé. SRS-01, SRS-03, SRS-04, SRS-08 et SRS-12 sont vérifiés. SRS-11
   (changement de fuseau) reste ❌ : le fuseau du processus de test ne se
   change pas en cours de route ; il demandera l'horloge contrôlée ou le
   lot E. SRS-02 reste 🟡 : la règle est fixée le 4 décembre (due dès le début du
   jour), la correction reste à faire. Suivi du 6 décembre : corrigé dans la
   PR 3 du [plan des 90 %](2026-12-06-behaviour-coverage-90.md), SRS-02 est vérifié.
6. **Export puis import** : IO-04 (le fichier part au partage), IO-05 à IO-07
   par l'interface, IO-09, IO-10, IO-12. Fait le 4 décembre
   (`test/flows/export_import_flow_test.dart`) : une liste anglais → coréen
   exportée depuis sa page part au partage en JSON, et ce même fichier,
   réimporté depuis le menu des listes, redonne la même paire et les mêmes
   mots. IO-01, IO-04, IO-05 et IO-06 sont vérifiés ; IO-07 l'était déjà au
   niveau du dépôt (l'interface ne saisit ni tags ni exemples). Un fichier
   vide et un fichier d'une autre app sont refusés sans rien créer, mais
   avec un message anglais brut : IO-09 et IO-10 sont des défauts connus
   (V1-10). IO-12 (échec en cours d'écriture) reste ❌ : il faut provoquer
   une panne de la base au milieu de l'import, ce que l'outil Flow ne sait
   pas faire ; il viendra avec la correction de V1-10 (finalement prouvé au
   niveau du dépôt : voir l'étape 17).

**Suite du lot B**, dans l'ordre choisi par Thomas le 4 décembre
(comportements E ❌ hors des six points) :
7. **Listes** : LIST-08, LIST-10 (supprimer une liste laisse les autres
   intactes). Fait le 4 décembre (`test/flows/list_delete_flow_test.dart`) :
   annuler la suppression ne retire rien ; la confirmer retire la liste et
   sa progression, et toutes les autres listes, listes de départ comprises,
   gardent leurs mots et leur progression.
8. **Double appui** : QUIZ-02. Fait le 4 décembre
   (`test/flows/double_tap_flow_test.dart`) : « Je savais » touché deux fois,
   puis encore pendant que la carte part, note la carte une seule fois ;
   « Valider » et « Continuer » touchés deux fois en saisie enregistrent une
   seule réponse et ne sautent aucune carte.
9. **Accueil** : HOME-10 (chaque direction garde son parcours). Fait le
   4 décembre (`test/flows/two_directions_flow_test.dart`) : français →
   coréen et coréen → français sont étudiés chacun depuis leur parcours du
   jour. Une fois dix cartes de l'un et quatre de l'autre dues, l'accueil de
   chaque direction montre son propre bloc « Mon parcours » (liste en cours,
   leçons à découvrir) et son propre compteur, jamais ceux de l'autre ; sa
   révision du jour ne pose que ses cartes ; revenir à la première direction
   retrouve son parcours et son compteur. HOME-01 (« N cartes à revoir » sur
   l'accueil) est prouvé au passage.
10. **App tuée en plein travail** : LIFE-12, LIFE-13, QUIZ-07. Fait le
    4 décembre (`test/flows/killed_app_flow_test.dart`). L'outil Flow sait
    simuler un arrêt brutal : `FlowCrashRecorder` copie le fichier de la base
    et son journal après chaque écriture, et `relaunchFlowApp(killedAt:)`
    relance l'app sur une de ces copies, comme après un arrêt par le système.
    Un import et une suppression de liste tués après n'importe quelle
    écriture laissent la liste absente ou entière, jamais à moitié. Trois
    cartes notées puis « Quitter », ou puis un arrêt brutal, gardent leurs
    notes ; LIFE-10 passe ainsi en vérifié. Mutations attrapées : écriture
    hors transaction (import et suppression), notes enregistrées en différé.
11. **Contenu mis à jour** : LIFE-15. Fait le 4 décembre
    (`test/flows/content_update_flow_test.dart`). L'outil Flow sait servir
    d'autres fichiers de contenu, comme une nouvelle version de l'app
    (`serveFlowAssets`). Le test a trouvé un défaut : une nouvelle version du
    contenu n'atteint pas une installation déjà servie : le contenu de
    départ n'est appliqué qu'une fois par paire, de nouveau seulement si une
    version change à la main la clé du drapeau, et la version du contenu
    n'est lue nulle part (LIFE-14 passe en défaut connu). Quand le contenu
    est appliqué de nouveau, son mot ajouté arrive et les mots que
    l'apprenant a réécrits ou supprimés restent tels quels : LIFE-15 vérifié.
    Mutations attrapées : contenu appliqué sans reconnaître les mots
    existants, contenu qui réécrit les mots existants.
12. **Interface en coréen** : SETG-04, UI-04. Fait le 4 décembre
    (`test/flows/interface_language_flow_test.dart`), en anglais aussi
    (SETG-03, UI-03). Choisie dans les réglages, la langue s'applique à
    chaque onglet, au parcours du jour, à une liste et ses mots, et à une
    session de cartes jusqu'au bilan : aucun texte d'interface français
    (repéré grâce à `fr.json`, partout dans un texte affiché, une infobulle
    ou un libellé du lecteur d'écran, à chaque position des listes) et
    aucun débordement. L'outil Flow charge désormais toutes les langues de
    l'app, avec le français en secours, comme l'app ; un test vérifie que
    sa liste reste celle de `PonderinLocalization`. Les quatre lignes
    restent partielles : seule l'absence de français est vérifiée, et mains
    libres, modes écrire et voix, leçon de grammaire, import et export,
    premier lancement, statistiques avec des sessions, sous-écrans du profil,
    modification ou suppression d'un mot, dialogues et messages éphémères ne
    sont pas parcourus. Constat : les
    noms des listes de départ restent dans la langue du premier lancement
    (données de l'apprenant, modifiables), et les textes de la section de
    développement des réglages sont en français, à dessein et en mode debug
    seulement. Décision de Thomas du 4 décembre, contenu à compléter (lot
    U8 de `docs/content-roadmap.md`) : en coréen, l'onglet Grammaire montre
    trois titres de règles en anglais (« The topic particle 은/는 »…), car
    `assets/seed/grammar/ko/rules.json` n'a que les titres français et
    anglais et l'app se replie sur l'anglais. Mutations attrapées : traduction coréenne manquante (le
    français s'affiche en secours), y compris dans un texte composé (« 18
    mots ») et en haut des réglages hors de l'écran, nom de langue resté
    en français, infobulles restées en français (« Exporter », « Quitter »),
    débordement en coréen seulement.
13. **Série** : QUIZ-14, STRK-01 à STRK-04. Fait le 4 décembre
    (`test/flows/streak_flow_test.dart`), après la décision de Thomas :
    l'app calcule la série sur l'appareil, puis la synchronise
    ([ADR](../decisions/2026-12-04-offline-streak.md)). Un seul calcul
    (`displayedStreakProvider`) sert l'accueil, le profil et les
    statistiques ; l'outil Flow simule le serveur (`FlowServer`), coupé puis
    rejoint pendant le parcours. Changement visible : après un jour manqué,
    la série affichée tombe à 0 au lieu de garder l'ancien chiffre du
    serveur. LIFE-05 reste un défaut connu : le profil serveur n'est pas
    gardé sur l'appareil (V1-03). Mutations attrapées : accueil qui lit le
    profil serveur, chaîne serveur ignorée.
14. **Polices et réseau** : OFF-05, OFF-06, OFF-07. Fait le 4 décembre
    (`test/flows/offline_flow_test.dart`), trois défauts connus. L'outil Flow
    enregistre les requêtes tentées par les clients HTTP Dart (`flowRequests` :
    serveur du compte, polices, clients de `dart:io`), sans rien envoyer ;
    les SDK natifs (RevenueCat, configuré par `main()` que l'outil Flow ne
    lance pas) ne sont pas vus et restent à prouver sur appareil. Sans
    réseau, un parcours V1 (accueil, liste et mots, session, bilan) tente le
    profil et `record_study_day` (V1-04) et télécharge les polices. Aucune
    police de l'interface n'est livrée avec l'app, hangul compris : seule la
    police d'icônes l'est (V1-07). Les glyphes du hangul seront vérifiés par
    les captures du lot F, une fois les polices embarquées.
15. **Moteur Whisper** : VOICE-13, VOICE-14. Fait le 5 décembre sur
    l'ordinateur et non sur appareil
    (`test/widget/screens/quiz_screen_test.dart`), deux défauts connus
    (V1-23) : sur Android, le réglage Course, celui par défaut, demande le
    modèle de 142 Mo dès que l'écoute démarre, en mode vocal comme en mains
    libres, sans accord ni refus possible. Le moteur du téléphone écoute déjà
    pendant que le modèle manque ; seul le réglage Système ne le demande
    jamais. Un faux moteur compte les demandes de modèle ; le vrai
    téléchargement reste à voir sur appareil. Mutations attrapées : demande
    supprimée, demande aussi en mode Système.
16. **Écrans hors V1 encore visibles** : OFF-02, OFF-12, SETG-11. Fait le
    5 décembre (`test/flows/v1_scope_flow_test.dart`), trois défauts connus
    qui s'inverseront avec V1-04, V1-05 et V1-06 : sans compte, le premier
    lancement s'ouvre sur l'écran de connexion ; les réglages gardent
    COMPTE, ABONNEMENT et « Se déconnecter » ; le profil, le dialogue d'ajout
    d'un mot, le menu d'une liste et la liste des listes proposent
    déconnexion, Premium, IA et lien de partage ; le social n'a plus d'onglet
    mais sa route ouvre encore l'écran ; la 4e liste est refusée et ouvre
    l'offre d'abonnement. Pas encore couverts : le plafond de 50 mots, le
    quota IA et les liens `vocabkr://import` et `vocabkr://auth`. Mutations
    attrapées : section compte retirée, lien de partage retiré, bouton IA du
    dialogue retiré, route du social retirée, plafond de listes relevé.
17. **Les deux derniers** : WORD-08 et IO-12, le 5 décembre ; le plafond
    tombe à 0, fin du lot B. IO-12 est vérifié : une écriture qui échoue au
    milieu d'un import annule tout l'import
    (`test/integration/vocabulary_repository_test.dart`, mutation attrapée :
    import sans transaction). WORD-08 est un défaut connu
    (`test/flows/word_change_flow_test.dart`) : la paire modifiée garde la
    progression de son ancienne forme, alors que la règle de Thomas la fait
    repartir de zéro ; le test précède la correction, avec l'accord de Thomas
    de poursuivre vers les seuils (5 décembre). La correction touche `lib/`
    et lui sera présentée ; elle est rattachée au lot V1-08 (choix du
    5 décembre). Sur un échec
    d'écriture, l'écran affiche le message technique brut de l'exception,
    comme IO-09 et IO-10 (V1-10).

### Lot C — Les comportements M
Dans l'ordre du risque, en commençant par les 🟡 dont la note dit ce qui manque.

### Lot D — Tests de mutation sur la logique cœur
- **But** : prouver que les tests attrapent les erreurs, pas seulement qu'ils
  exécutent le code.
- **Outil** : paquet Dart `mutation_test` (dépendance de développement).
  **Nouvelle dépendance : couverte par l'accord général de Thomas du
  4 décembre sur la qualité des tests, à lui annoncer au moment de l'ajout.**
- **Périmètre** : FSRS, validation des réponses, assemblage des sessions,
  règles de série et de rappel.
- **Quand** : chaque nuit et à la demande, pas sur chaque PR (trop long).
- **Fin** : score de mutation par fichier ; plancher fixé avec Thomas à partir
  de la mesure ; chaque mutant survivant est attrapé par un nouveau test ou
  justifié.

### Lot E — E2E sur appareil (ancien lot 4)
2 ou 3 parcours Patrol hors ligne sur émulateur, chaque nuit. Ils prennent les
comportements 📵 qui se prouvent sur émulateur. Dépend de V1-04 (app sans
compte) ; à rediscuter avant de démarrer.

### Lot F — Rendu (golden, ancien lot 5)
5 captures, chaque nuit, comme prévu au plan du 30 novembre. Le hangul et les
polices embarquées rejoignent OFF-06 et OFF-07.

### Lot G — Doc de tests à jour (ancien lot 6)
`docs/tests/` décrit le catalogue, le contrôle, la mutation et la pyramide
réelle.

## Décisions attendues de Thomas

Aucune pour l'instant.

## Décisions de Thomas du 5 décembre

- **Pas de plancher par dossier de l'app** : le seuil reste global, 90 % des
  lignes de toute l'app, imposé par la CI.
- **Lot des corrections de WORD-08 et WORD-04** : la progression d'un mot
  modifié (WORD-08) va au lot V1-08, qui porte la durabilité de la
  progression ; la normalisation des mots à l'enregistrement (WORD-04) est
  une suite de V1-09, déjà livré pour la saisie au quiz.

## Décisions de Thomas du 4 décembre

Consignées dans l'ADR
[Forme des mots, mot modifié et échéance à la journée](../decisions/2026-12-04-word-forms-edits-and-due-day.md) :
normaliser les mots (WORD-04), retirer la progression de l'ancienne forme
d'un mot modifié, qui repart de zéro comme un nouveau mot (WORD-08), carte due dès le début de
sa journée (SRS-02). Thomas accepte aussi toute amélioration de la
couverture ou de la qualité des tests, à condition qu'on lui dise à chaque
fois ce qui est mis en place ; la dépendance `mutation_test` du lot D en est
une application, à lui annoncer au moment de l'ajout.

## Décision de Thomas sur la série (4 décembre)

[La série se calcule sur l'appareil, puis se synchronise](../decisions/2026-12-04-offline-streak.md),
avec un principe général : calculer en local, puis synchroniser avec le
serveur.

## Défauts connus

La liste des défauts enregistrés par les tests (M11, M12, page introuvable,
fichier de liste illisible) reste dans le
[plan du 30 novembre](2026-11-30-test-pyramid.md#défauts-connus-enregistrés-par-les-tests) ;
dans le catalogue, ce sont les lignes 🐞.

À examiner plus tard, sans correction pour l'instant (relevé le 4 décembre
2026 en stabilisant `vocabulary_network_deadline_test.dart`) : le budget de
restauration compte tout le travail SQLite local de la restauration, pas
seulement le réseau : l'ouverture et la migration de la base, le chargement
du point de reprise et l'écriture de chaque page reçue
(`lib/data/repositories/vocabulary_repository_impl.dart`, `_restore`). Sur
un appareil lent avec un gros catalogue, ce travail local peut consommer une
part du temps prévu pour le réseau. À confirmer par un test avant de décider s'il s'agit d'un
défaut.

## Sources
- [Couverture des exigences (itemis)](https://www.itemis.com/en/glossary/requirements-coverage/)
- [100 % de couverture ne veut pas dire testé (DZone)](https://dzone.com/articles/100-code-coverage-means-tested)
- [Tests basés sur le risque (Testlio)](https://testlio.com/blog/risk-based-testing)
- [Tests de mutation (Wikipédia)](https://en.wikipedia.org/wiki/Mutation_testing)
- [mutation_test pour Dart](https://pub.dev/packages/mutation_test)
