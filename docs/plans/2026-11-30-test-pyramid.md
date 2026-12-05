# Plan — tests à 90 % et pyramide complète

> **Lots 0 à 3 faits. La suite (lots A à G) est dans le
> [plan de tests par comportement](2026-12-02-tests-by-behaviour.md) du
> 2 décembre 2026 : la cible de 90 % de lignes y cède la place au
> [catalogue des comportements](../tests/behaviours.md). Les lots 4 à 6
> ci-dessous y deviennent les lots E, F et G.**

**Validé par Thomas le 30 novembre 2026.** Une PR par lot, dans l'ordre ; chaque
lot ne démarre qu'après la fusion du précédent et l'accord de Thomas.
Base : `main` à `643ad01`. La règle de la pyramide est tenue à jour dans
[writing-tests.md §1](../tests/writing-tests.md#1-the-test-pyramids), qui fait foi ;
noms anglais des étages : Unit, Widget, Data, Flow, Device E2E, Golden.

## Où on en est

| Étage (nom actuel) | Aujourd'hui | Manque |
|---|---|---|
| Unitaires (`test/unit`) | 61 fichiers | Rien de gros |
| Widget (`test/widget`) | 37 fichiers | Rappels (permission, bouton test) |
| Intégration (`test/integration`) | 24 fichiers, mais seulement base Drift + repositories | Aucun test qui lance **l'app entière** et enchaîne plusieurs écrans |
| E2E sur appareil (`patrol_test`) | 13 fichiers, **0 qui tourne** depuis le 27/11 | Tout : dépend de comptes Supabase, hors périmètre V1 |

Couverture au départ : 78,7 % au total, 89,3 % hors `*.g.dart` et tables Drift (audit). Plancher CI : 47,5 %.
Le lot 1 n'excluait que `*.g.dart` et `*.freezed.dart` (mesure : **88,5 %**). Le lot 2 exclut aussi les classes de tables Drift, jamais exécutées (mesure : **89,6 %**). À périmètre constant, la comparaison honnête est 89,3 % (audit, même base) → 89,6 % (lot 2) ; avec la règle du lot 1, le même rapport donnerait 88,8 %. Les tests du lot 2 apportent donc environ 0,3 point, l'exclusion des tables environ 0,8.

## La pyramide, formalisée

**Ce qui existe déjà** : `docs/tests/writing-tests.md` (§1) décrit 4 couches en anglais : *Unit*, *Integration*, *Widget*, *E2E (Patrol)*. Mais « Integration » y veut dire seulement base de données + repositories, il n'y a aucune couche « app entière sans appareil », aucun plancher par étage, et rien ne dit quand chaque étage tourne en CI.

**Proposition : 6 étages nommés**, du bas vers le haut. Le Rendu (golden) est au sommet : lourd et fragile, donc très peu de tests.

| # | Étage (nom court) | Ce qu'il prouve | Où il vit | Quand en CI | Plancher |
|---|---|---|---|---|---|
| 1 | **Unitaire** (`U`) | Une classe seule : calcul, FSRS, validation, conversion | `test/unit/` | Chaque PR | Plancher global de couverture |
| 2 | **Widget** (`W`) | Un écran ou un composant seul : affichage, boutons, états | `test/widget/` | Chaque PR | Plancher global de couverture |
| 3 | **Données** (`D`) | Repository / DAO contre une vraie base SQLite en mémoire | `test/integration/` (dossier inchangé) | Chaque PR | Plancher global de couverture |
| 4 | **Parcours** (`P`) — nouveau | L'app entière, sans appareil ni réseau, sur plusieurs écrans | `test/flows/` | Chaque PR | Liste des parcours V1 obligatoires : chacun doit avoir son test |
| 5 | **E2E appareil** (`E`) | Un vrai parcours sur émulateur Android, hors ligne | `patrol_test/` | Chaque nuit + à la demande | 2 ou 3 parcours critiques, verts 3 nuits de suite |
| 6 | **Rendu** (`R`, golden) — nouveau, sommet | L'image de quelques écrans clés est identique à une capture de référence | `test/golden/` (+ captures dans `test/golden/goldens/`) | Chaque nuit + à la demande sur une PR qui touche l'interface | Les 4 écrans clés gardent leur capture |

Règles simples :
- On teste toujours à **l'étage le plus bas** qui peut prouver le comportement.
- Un parcours utilisateur V1 = **un test Parcours** ; seuls les plus critiques montent aussi en **E2E**.
- Le **Rendu** ne remplace pas un test Widget : il vérifie seulement l'apparence de quelques écrans clés. On n'en ajoute pas sans raison.
- Le **plancher de couverture** est global (étages 1 à 4, hors code généré). Pour les étages 4, 5 et 6, le plancher est la **liste de parcours ou d'écrans** : on ne peut pas en retirer un sans le dire dans la PR.
- Chaque fichier de test commence par un commentaire d'une ligne qui donne son étage et ce qu'il prouve.

**Où ça s'insère** : nouveau **lot 0**, documentation seule, en tête. Il réécrit le §1 de `writing-tests.md` avec ces étages et ajoute un tableau « étage → dossier → CI → plancher » dans `docs/tests/README.md`. Les lots suivants s'y réfèrent ; le lot 6 met les chiffres à jour à la fin.

## Ce que veut dire « 90 % »

Je propose de viser **90 % hors code généré** ; depuis le lot 2, la base exclut aussi les classes de tables Drift, qui ne s'exécutent jamais. Le code généré par Drift (4 239 lignes à 44 %) n'est pas écrit par nous et le tester n'a pas de sens. Viser 90 % en le comptant demanderait de tester du code de bibliothèque. Le vrai chiffre de qualité, c'est celui hors généré. Les fichiers qu'aucun test n'importe (`main.dart`, par exemple) n'apparaissent pas du tout dans le rapport ; l'étage Parcours, qui charge l'app entière, réduit cet angle mort.

## Les paliers du plancher CI

Règle : après chaque lot, plancher = couverture mesurée − 0,5 point (marge contre les petites variations). On ne le baisse jamais. À partir du lot 3, le plancher reste à 90 % minimum (décision de Thomas).

| Après lot | Plancher visé |
|---|---|
| 1 | **88 %** (fait : mesuré 88,5 % hors `*.g.dart` et `*.freezed.dart`) |
| 2 | **89,1 %** (fait : mesuré 89,6 %, tables Drift exclues) |
| 3 | **90 %** (fait : mesuré 90,2 % en CI ; Thomas a fixé le plancher à 90 %, sans la marge de 0,5) |
| 4, 5 et 6 | 90 % maintenu (couverture visée 90 %, atteinte au lot 3 ; les goldens ne bougent pas la couverture) |

Attention : la suppression du code mort (ticket T3, `HomeScreen` etc.) peut faire baisser la couverture de quelques dixièmes. Si elle passe avant, on remesure avant de fixer le palier.

## Les lots (une PR à la fois, dans cet ordre)

### Lot 0 — Formaliser la pyramide (doc seule)
- **But** : écrire noir sur blanc les 6 étages, leurs noms, leurs dossiers, quand ils tournent et leurs planchers.
- **Fichiers** : `docs/tests/writing-tests.md` (§1), `docs/tests/README.md`.
- **Fin** : doc relue par Thomas, liens vérifiés, aucun code touché.

### Lot 1 — Plancher CI honnête
- **But** : que la CI mesure le bon chiffre et bloque une vraie baisse.
- **Fichiers** : `.github/workflows/test.yml`, `tool/check-coverage.ps1` (exclure `*.g.dart` et `*.freezed.dart` ; les tables Drift, écrites à la main, restent comptées), un seul script pour les deux workflows, retirer les références au roadmap disparu.
- **Fin** : CI verte, le résumé CI affiche la couverture hors généré, plancher 88 % (mesure 88,5 % − 0,5).

### Lot 2 — Tests V1 manquants (unitaires et widget)
- **But** : boucher les trous V1 de l'audit.
- **Fichiers** : tests, plus le script de couverture. Rappels (`notification_service`, `notification_settings_screen` : permission Android 13, alarmes exactes, bouton « test »), `quiz_session_dao` (remappage vers la liste canonique), états d'erreur du lancement de session, de la leçon et de la création de liste.
- **Fait autrement que prévu** : les routes de `app.dart` ne se testent qu'en lançant l'app entière ; elles passent au lot 3. Les classes de tables Drift sont finalement exclues de la mesure : leurs getters ne servent qu'au générateur et ne s'exécutent jamais (0 % partout), elles ne pouvaient donc pas être couvertes. Le script compare maintenant le chiffre exact au plancher, et la CI garde le rapport lcov même en cas d'échec (suggestions de la revue du lot 1).
- **Fin** : CI verte, couverture 89,6 %, plancher 89,1 %.

### Lot 3 — Nouvel étage « parcours » (intégration app entière)
- **But** : combler le vide au milieu de la pyramide, sans appareil. On lance l'app réelle sur l'hôte avec une base Drift en mémoire et des faux services (pas de réseau), et on enchaîne de vrais parcours V1.
- **Fichiers** : nouveau dossier `test/flows/` + un petit outil de démarrage commun dans `test/helpers/`.
- **Parcours visés** (4) : premier lancement → choix d'une des six directions → première session ; session de quiz complète → résultat → historique ; leçon de grammaire ; réglage d'un rappel.
- **Fin prévue** : 4 parcours verts dans la CI normale (ils comptent dans la couverture), plancher à **90 %** (voir la fin réelle ci-dessous).
- **Fait autrement que prévu** : l'app actuelle route encore sur un compte connecté (l'identité locale arrive avec V1-03/V1-04). L'outil commun `test/helpers/flow_app.dart` démarre donc Supabase contre un faux client HTTP local avec une session restaurée : aucun réseau, mais un « premier lancement » de compte connecté plutôt que sans compte. Il faudra l'adapter quand V1-04 livrera le démarrage sans compte. `test/widget/screens/authenticated_reminders_test.dart` garde sa propre copie de ce démarrage : la faire passer par `flow_app.dart` à ce moment-là. Les quatre parcours sont livrés, avec trois de plus pour atteindre 90 % : créer sa liste et l'étudier, importer un fichier de liste, changer le thème et la langue. Les routes de `app.dart` (déconnecté renvoyé vers l'accueil, adresse inconnue) sont dans `navigation_flow_test.dart`. Le plancher est fixé à 90 % et non à « mesure − 0,5 » (89,5 %) : choix de Thomas, qui ne veut pas descendre sous 90 %.
- **Fin réelle** : 15 tests Parcours verts, couverture 90,2 % en CI (14 684 lignes pour 14 652 exigées), plancher 90 %. La CI couvre 8 lignes de moins que le local (cause non trouvée : l'artefact lcov de la CI n'est pas lisible depuis la session) ; le parcours d'import et des tests unitaires de grammaire ont été ajoutés pour garder une marge en CI. Une partie de ces tests lit l'ancienne forme fr→ko du cache d'exercices IA : si V1-05 retire ce code, remesurer la couverture à ce moment-là.

### Lot 4 — E2E hors ligne sur émulateur
- **But** : remettre un étage E2E qui tourne vraiment, sur un vrai Android.
- **Fichiers** : 2 ou 3 tests Patrol hors ligne (repris des parcours du lot 3), `.github/workflows/e2e.yml` simplifié (plus de secret Supabase, plus de variable d'activation), nightly réactivé. On met de côté (sans supprimer) les suites Supabase et on retire les cibles orphelines (`auth_test`, `vocab_list_test`, `sign_up_test`, `quiz_all_test`).
- **Fin** : le nightly E2E passe 3 nuits de suite.

### Lot 5 — Tests de rendu (golden), sommet de la pyramide
- **But** : détecter une régression visuelle (mise en page cassée, couleur, texte coupé, hangul mal affiché) en comparant chaque écran à une capture de référence.
- **Existant** : aucun golden aujourd'hui dans le dépôt.
- **Outil** : le `matchesGoldenFile` natif de Flutter, sans paquet en plus. `golden_toolkit` n'est plus maintenu. `alchemist` remplace le texte par des blocs en CI, donc il ne vérifierait pas le hangul, qui est justement ce qu'on veut voir.
- **Écarts Windows / Linux / CI** :
  - **Linux est la seule référence.** Les captures sont générées par un workflow GitHub lancé à la main (« mettre à jour les goldens »), jamais sur un PC Windows. En local sous Windows, les tests golden sont sautés par défaut (tag `golden`).
  - **Polices embarquées** : l'app utilise `google_fonts`, qui télécharge les polices à l'exécution. Pour les tests, on met les fichiers de police (police de l'app + Noto Sans KR pour le hangul) dans les assets de test, on coupe le téléchargement, et on les charge dans `test/flutter_test_config.dart`. Sinon le texte sort en carrés.
  - **Tolérance** : un petit comparateur qui accepte un écart de quelques pixels (≈0,5 %) pour absorber l'anticrénelage.
  - Taille d'écran, densité et langue fixées dans un helper commun.
- **Écrans capturés, volontairement peu** (5 captures) : accueil, quiz en mode cartes (clair et sombre), résultat de session, Niveau 0 hangul. Ce sont les écrans les plus vus et celui où le hangul compte le plus.
- **Quand ils tournent** : chaque nuit avec l'E2E, et à la demande sur une PR qui touche l'interface ou le thème. Pas sur chaque PR, pour ne pas bloquer le travail sur un faux écart.
- **Mise à jour** : quand un changement visuel est voulu, on lance le workflow, il produit les nouvelles captures, on les regarde dans la PR (GitHub affiche l'avant/après des images) et on les valide avec la PR.
- **Fichiers** : `test/golden/`, `test/flutter_test_config.dart`, polices de test, un workflow `.github/workflows/update-goldens.yml` et ajout au nightly. Exclus de `flutter test` par défaut (tag `golden`).
- **Fin** : 5 captures vertes dans le nightly, workflow de mise à jour testé une fois, règle écrite dans `docs/tests/`.

### Lot 6 — Doc de tests à jour
- **But** : que `docs/tests/` décrive la pyramide réelle (6 étages, chiffres justes, comment lancer chaque étage).
- **Fichiers** : `docs/tests/README.md` (`feature-coverage.md` a été remplacé par `behaviours.md` au lot A du nouveau plan).
- **Fin** : comptes justes, plus aucun lien mort.

## Défauts connus enregistrés par les tests

M11 et M12 sont déjà triés dans l'[audit du 28 novembre](../audits/2026-11-28-release-triage.md) et leur correction est planifiée dans le lot **V1-14** du [plan V1](2026-11-29-offline-v1.md). La page introuvable et le fichier de liste illisible ont été relevés au lot 3 et relèvent de **V1-06** et **V1-10**. Les lots de tests ne changent pas le code produit : leurs tests enregistrent le comportement actuel, renvoient au lot V1 qui corrigera le défaut et seront durcis quand ce lot sera livré.

- **M11, bouton « notification de test »** : la minute repasse à 0 sans avancer l'heure (à HH:59, le test part le lendemain). Il réutilise le créneau du rappel quotidien avec répétition quotidienne : il remplace le rappel de l'apprenant, ou en réactive un qu'il avait désactivé, jusqu'à la prochaine réapplication des réglages.
- **M12, alarme exacte refusée** : `requestPermissions()` ignore la réponse de la demande d'alarme exacte, donc un refus s'affiche comme « autorisation accordée » ; à la programmation, le rappel est ensuite abandonné sans secours (la tolérance d'un rappel inexact reste une question ouverte de V1-14).
- **Page introuvable (lot 3, hors V1-14)** : une adresse inconnue affiche le texte anglais codé en dur « Page not found » suivi de l'erreur brute du routeur, même en français. `navigation_flow_test.dart` enregistre ce comportement ; à traiter avec la navigation V1 (**V1-06**), puis à durcir dans ce test.
- **Fichier de liste illisible (lot 3, hors V1-14)** : l'import d'un fichier abîmé affiche le message anglais brut « Invalid JSON file », même en français. `import_list_flow_test.dart` enregistre ce comportement ; `export_import_flow_test.dart` enregistre aussi « Invalid JSON file » pour un fichier vide et « Invalid export format » pour le fichier d'une autre app. À traiter avec les imports locaux (**V1-10**), puis à durcir dans ces deux tests. Les critères actuels de V1-10 ne parlent pas de la traduction de ce message : critère à y ajouter.

- **Contenu de départ mis à jour (4 décembre, LIFE-14)** : une nouvelle version du contenu embarqué n'atteint pas une installation déjà servie. `StarterSeeder` ne tourne qu'une fois par paire (drapeau `seeded_starter_v3_…` dans les préférences) ; il ne tourne de nouveau que si une version change à la main la clé du drapeau (comme le passage à v3), et le champ `version` de `assets/seed/vocab/registry.json` n'est lu par aucun code. `content_update_flow_test.dart` enregistre ce comportement, puis montre qu'un contenu relancé (comme le ferait une nouvelle clé de drapeau) ajoute ses mots sans écraser ceux que l'apprenant a réécrits ou supprimés. Thomas a choisi le 4 décembre de le corriger après la V1 (par un mécanisme lié à la version ou une règle de publication) ; à durcir dans ce test une fois corrigé.

- **Réseau et polices hors ligne (4 décembre, OFF-05 à OFF-07)** : sans réseau, un parcours V1 tente encore le serveur du compte au démarrage et après une session (`/rest/v1/profiles`, `record_study_day`), et toutes les polices de l'interface viennent de `google_fonts`, téléchargées au premier affichage ; aucune n'est livrée avec l'app, la police du hangul comprise. `offline_flow_test.dart` enregistre ce comportement ; à durcir avec V1-04 (démarrage sans compte) et V1-07 (polices embarquées). Il ne voit que les clients HTTP Dart et ne lance pas `main()` : le vrai démarrage (réglages de Supabase, configuration de RevenueCat, SDK natif) reste à vérifier avec V1-04.

- **Modèle Whisper sans accord (5 décembre, VOICE-13 et VOICE-14)** : sur Android, le réglage vocal Course, celui par défaut, appelle `ensureModel()` dès que l'écoute démarre, en mode vocal comme en mains libres ; cet appel télécharge le modèle Whisper de 142 Mo sans accord ni moyen de refuser. Le moteur du téléphone écoute déjà pendant que le modèle manque, quand la reconnaissance sur l'appareil existe ; seul le réglage Système ne demande jamais le modèle. `quiz_screen_test.dart` enregistre ce comportement avec un faux moteur ; le vrai téléchargement reste à voir sur appareil. À corriger avec V1-23.

- **Écrans hors V1 encore visibles (5 décembre, OFF-02, OFF-12, SETG-11)** : sans compte, le premier lancement s'ouvre sur l'écran de connexion (« Commencer gratuitement », « J'ai déjà un compte ») ; les réglages gardent les sections compte, abonnement et déconnexion ; le profil, le dialogue d'ajout d'un mot, le menu d'une liste et la liste des listes proposent déconnexion, « Passer Premium », traduction et « Suggestions IA », « Lien de partage » ; la route du social ouvre encore l'écran ; la 4e liste créée est refusée et ouvre l'offre d'abonnement, alors que V1 retire les plafonds. `v1_scope_flow_test.dart` enregistre ce comportement ; à inverser avec V1-04, V1-05 et V1-06. Pas encore couverts : le plafond de 50 mots, le quota IA et les liens `vocabkr://import` et `vocabkr://auth`, à tester avant d'inverser.

- **Mot modifié qui garde sa progression (5 décembre, WORD-08)** : un mot modifié garde l'identifiant de sa variante, donc la progression de son ancienne forme ; la règle de Thomas (ADR du 4 décembre) le compte comme supprimé puis ajouté, avec une progression qui repart de zéro. `word_change_flow_test.dart` enregistre ce comportement ; la correction touche `lib/`, est rattachée au lot V1-08 (5 décembre) et sera présentée à Thomas. Le test de WORD-06 et WORD-07 du même fichier suppose aujourd'hui la progression conservée (la carte modifiée revient dans la session suivante) : il sera revu avec la correction.

## Le choix à faire sur l'E2E

| Option | Pour | Contre |
|---|---|---|
| **A. E2E hors ligne (recommandé)** | Teste exactement la V1. Aucun compte, aucun secret, rien à casser côté Supabase. Rapide à remettre en route. | Les suites comptes/synchro restent en pause jusqu'à la V2. |
| B. Réparer Patrol + Supabase | Garde les 9 suites existantes. | Teste surtout comptes et synchro, qui sont hors V1. Préparation fragile (c'est elle qui a cassé). Secrets à gérer. |

Ma recommandation : **A**. Les suites Supabase reviendront avec la V2, quand les comptes reviendront.

## Suite

Les lots 4 à 6 continuent dans le [plan front + back du 2 décembre](2026-12-02-test-pyramid-front-back.md), qui ajoute la pyramide backend et un objectif par étage. Il remplace le lot 5 ci-dessus par les lots 5a et 5b (repris depuis au lot F du plan « tests par comportement », voir plus bas), et avance les tests backend avant la V2 (décision de Thomas du 2 décembre) : pour ces tests, le « Hors plan » ci-dessous et la phrase « Les suites Supabase reviendront avec la V2 » ne s'appliquent plus. Les suites Patrol avec comptes restent en V2.

Le 3 décembre, le plan front + back a été ramené au backend : les lots 4 à 6
(E2E, golden, doc) passent aux lots E, F et G du
[plan « tests par comportement »](2026-12-02-tests-by-behaviour.md).

## Hors plan
Synchro, achats, social, STT : pas de tests en plus maintenant, ils reviennent avec la V2/V3.
