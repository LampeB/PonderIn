# Ponderin — état actuel

**Mis à jour : 9 décembre 2026**

## Direction de livraison retenue

La [roadmap produit](docs/release-roadmap.md) devient la référence de périmètre :
**V1 100 % hors ligne**, sans IA, TTS/STT distants, exercices adaptatifs, social,
abonnement ou compte/connexion ; **FSRS conservé**. Le **mode quiz mains
libres** reste en V1 avec la voix et la reconnaissance du téléphone et Whisper
sur l'appareil ([décision du 30 novembre](docs/decisions/2026-11-30-v1-hands-free-quiz.md), lot V1-23). La V2 réintroduit comptes
et IA ; la V3 ajoute les niveaux d'abonnement. Le retour social n'est pas décidé.

**Ce découplage n'est pas encore implémenté.** Le code livré ci-dessous reste
celui audité sur main, avec ses dépendances Auth, cloud, voix et achats.
La [décision](docs/decisions/2026-11-28-offline-v1-and-release-phases.md) et le
[tri des 22 retours d'audit](docs/audits/2026-11-28-release-triage.md) distinguent
les travaux V1 de ceux à traiter avant réintroduction des capacités reportées.

Le [plan de réalisation V1](docs/plans/2026-11-29-offline-v1.md) détaille
l'ordre des lots, leurs dépendances, les décisions ouvertes et les critères de
validation. **26 tickets sont créés dans Notion** : pilotage, 22 lots V1 et trois
fiches de suite. Les correctifs livrés sont notés ci-dessous. Le
[pilotage PLAN-V1](https://app.notion.com/p/4277700fd0fb819db4f6de8254163f7a?pvs=204)
relie toutes les fiches ; V1-01 et V1-02 cadrent les décisions et la migration,
V1-09 (faux positifs des réponses écrites) est livré le 4 décembre : saisie stricte et variantes déclarées. Le 7 décembre, Thomas resserre l'écrit (seule la forme du dictionnaire : apostrophes, tirets et espaces exigés, ni article ni « to » ajouté) et simplifie la voix : un seul score de ressemblance, sans règle de sens (V1, voir `docs/seed-content-authoring.md`).
V1-12 (retour de l'écran Progrès) est livré le 6 décembre ; V1-13 (agrégats de progression) l'est en partie : les anciens bilans gardent leur compte (décision de Thomas) ; restent « Maîtrisés » qui reprend le dernier bilan, le format des nombres et la mesure sur un gros volume.
Le suivi des tickets reste dans [Notion — VocabApp — Tasks](https://app.notion.com/p/f2af1e16ae5e41468d600fd8a98fa0b9),
la documentation dans le vault Obsidian du dépôt et le code/PR/CI dans GitHub.

Les plans détaillés [V2 comptes/IA](docs/plans/2026-11-29-accounts-ai-v2.md)
et [V3 abonnements](docs/plans/2026-11-29-subscriptions-v3.md) préparent aussi
les phases suivantes : **31 sous-lots supplémentaires sont créés dans Notion**,
rattachés aux deux pilotages existants : 18 pour V2, 13 pour V3. Les liens sont
dans les plans et leurs pilotages ; tous sont OnHold à la création.
Les choix d'offre, de synchronisation, de retour
voix et d'exercices restent ouverts ; aucun code ni service n'est réactivé.
M01 est à corriger dans V2-04 avant consommation de droits, sans attendre V3.

## Produit en une phrase

Ponderin est une application Flutter d'apprentissage de vocabulaire et de
grammaire, hors ligne d'abord, avec répétition espacée FSRS, listes libres,
parcours guidé optionnel et révision vocale ou par flashcards.

Le sélecteur de paire propose les **six directions V1** : FR→KO, EN→KO, KO→FR,
KO→EN, FR→EN et EN→FR (depuis le 29 novembre, `guidedLearningPairs`). Leur
contenu reste incomplet : exercices fixes, leçons rédigées pour toutes les
règles et Niveau 0 hangul sans audio ne sont pas encore livrés ; voir la
[décision de contenu V1](docs/decisions/2026-11-29-v1-content-scope.md). Le test
`test/seed/v1_content_matrix_test.dart` mesure l'écart par direction (381
manques le 29 novembre, 42 après l'ouverture des six directions et l'ajout des
56 exemples manquants, 26 depuis l'ajout des textes coréens des règles
anglaises le 4 décembre, 20 depuis les trois leçons pilotes avec quick-checks
fixes, 12 depuis les leçons des quatre autres règles coréennes, 6 depuis celles des
trois autres règles françaises, 0 depuis celles des trois autres règles
anglaises (4 décembre) ; liste à cliquet `test/seed/v1_known_gaps.json`) et
sert de contrôle de sortie V1 avec `V1_RELEASE_GATE=true`. Le modèle de données et les listes
libres restent génériques pour d'autres langues.

## Ce qui est réellement livré

### Noyau pédagogique

- Listes personnelles/importées étudiables immédiatement, sans cursus.
- Décision du 27 novembre, après comparaison des deux maquettes : la pratique
  libre du plateau utilise une feuille **Quoi → Sens → Mode**. Elle conserve
  la paire de l'en-tête et lance directement le quiz. Les leçons gardent leur
  configurateur complet ; le contrat est dans
  [Pratique libre](docs/design/map/pratique-libre.md).
- Quiz flashcards, saisie, voix et mains-libres ; FSRS et historique local.
- Les flashcards de vocabulaire enregistrent good/again en FSRS, conformément
  à la décision du 8 août ; les cartes de grammaire restent une pratique libre.
- Pré-requis de leçon isolés de la pratique libre : 80 % pondéré de mots
  gradués, avec au moins 70 % dans chaque liste requise.
- Règles de grammaire, lecteur de leçon et drills issus des données seedées.
- Drift/SQLite local, synchronisation Supabase et opérations hors ligne.
- Les correctifs d'intégration unifient les envois dans la file durable,
  protègent les éditions locales, propagent les suppressions et préservent
  les paires lors des exports/imports. Leur contrat est dans
  [la spécification de synchronisation](docs/synchronization.md).

### Voix et audio

- `VoiceTurnMachine` pilote les tours mains-libres ; `AudioDirector` séquence
  les prompts, réponses et signaux.
- La synthèse de l'appareil sur Android/iOS utilise des ponts de l'application
  qui attendent l'arrêt natif identifié avant de permettre une autre lecture
  ou le microphone. Le protocole et les limites de validation sont dans
  [le contrat voix](docs/stt-improvement-plan.md).
- `SttRace` valide une hypothèse contre la réponse attendue et coordonne les
  moteurs système, Whisper et ElevenLabs selon leur disponibilité ; depuis
  2026-10-02 les décodeurs PCM (Whisper, téléphone via le pont et ElevenLabs)
  transcrivent la même capture partagée. Le reconnaisseur système exclusif
  possède son propre micro en mode Système ou en secours de Course sans
  décodeur local compatible. L'état de chaque moteur est affiché en direct.
- Les enregistrements de corpus et le laboratoire STT permettent de comparer
  les moteurs sur un appareil.
- Les audios de quiz sont provisionnés à la création/publication puis téléchargés
  en cache local ; un quiz ne génère pas de TTS ElevenLabs à chaque carte.

### Outils de test

- Écran admin caché des builds debug et de recette (lots 1 à 3, complet) : appui
  long à deux doigts sur la page Paramètres, une fois connecté. Il affiche
  l'environnement (serveur, commit, compte), l'interrupteur « Grammaire : tout
  débloquer » (déplacé depuis Paramètres, actif aussi en recette) et
  « Marquer connue » pour chaque liste, qui prépare un compte aux exercices de
  grammaire (même service que Patrol), et « Remettre à zéro », qui efface
  après confirmation la progression des mots du compte, sur le téléphone et
  sur le serveur. La porte reste fermée dans les builds de production, ce que
  la CI vérifie. Voir [outils de test](docs/test-tools.md).

### Slice V3 livrée

Le flux visible suivant est implémenté et relié :

```text
splash/auth + seed → plateau → chemin du jour → liste/prérequis
→ configurateur → flashcards ou mains-libres → bilan
```

La portée, les composants et les écarts de cette slice sont documentés dans
[docs/design/v3-sentier-de-cartes.md](docs/design/v3-sentier-de-cartes.md).

## Ce qui n'est pas terminé

La cible V1 strictement hors ligne reste à réaliser. Les écarts V0/V3 suivants
décrivent le périmètre historique plus large ; ils ne sont pas tous des
conditions de sortie de la nouvelle V1.

### V0 pédagogique

La **définition de sortie complète** de `docs/v0-daily-loop-plan.md` n'est pas
encore satisfaite. Il manque notamment : découverte réellement séquencée, écho
non noté, plan quotidien figé/persistant, complétion, et validation physique
sur les trois paires.

Les pages et exemples de leçon rédigés et relus pour KO→FR restent un bloqueur
de contenu avant bêta pédagogique.

### Finition V3

- Les entrées V3, le plateau, le chemin et les commandes de sortie utilisent
  FR/EN/KO. L'audit des autres flux de révision reste à compléter.
- Décider et créer les variantes claires du plateau, du chemin et du splash.
- Les piles décoratives du plateau/chemin sont retirées et leur scroll est
  signalé ; la généralisation des plongées reste à terminer.
- Migrer les écrans non inclus : bibliothèque globale, leçons, voix/écrire,
  profil, réglages, shell/navigation, social et paiement.
- Sur un écran de téléphone, le bouton « Nouvelle liste » couvre le milieu de
  la dernière carte de l'onglet Listes (marge basse trop courte), et une liste
  créée peut y finir (tri à la seconde sans second critère) ; trouvé par
  le parcours `word_change_flow_test` le 4 décembre, à corriger dans une PR qui
  touche `lib/`.

### Recette V1 sur téléphone (5 décembre 2026)

Recette faite par Claude sur un Galaxy S22 Ultra avec la build de recette, qui
passe par le relais `ponderin-staging` (voir
`docs/runbooks/recette-staging.md`). Inscription, Niveau 0 (5 groupes), les
six directions en écriture, hors ligne, trois langues d'interface, deux thèmes
et police 1.3 passent. Neuf anomalies d'affichage relevées ; A1 à A8 corrigées
(barre du bas, contraste des boutons en sombre, pastille de défilement, pluriel
de la série, noms de listes dans la langue de l'interface, libellés des
boutons de thème, barre d'état en clair, « Upgrade » traduit). Restent :

- A9 (mineur) : le sélecteur de langue a maintenant un bouton « Fermer » qui
  suit la nouvelle langue ; le libellé du fond (toucher en dehors) reste fixé
  à l'ouverture, limite de Flutter acceptée.
- Barre du bas : quand un libellé ne tient pas sur une ligne (petit écran,
  grande police), tous les onglets passent en icônes seules, le nom restant en
  info-bulle et pour les lecteurs d'écran (décision de Thomas).
- Bonne réponse tapée en hangul testée à la main après ajout du clavier
  coréen : FR→KO 7/10 avec 3 erreurs volontaires, EN→KO 5/5.
- QCM de grammaire testés sur téléphone (5 leçons, build debug avec
  déverrouillage dev) : verdicts, explications, FR→KO et EN→KO, clair et
  sombre corrects. A10 : le verdict faux doublait le point final d'une
  réponse déjà ponctuée (« 가요.. ») ; corrigé. A11 : en clair, la bonne
  réponse n'était marquée que par une teinte pâle ; une icône ✓/✗ s'ajoute.
  Les exercices de grammaire (cartes, écrire) restent à tester sur un compte
  qui connaît déjà des mots.

### Validation avant bêta

- Vérification visuelle V3 sur petits écrans, grandes polices, deux thèmes et
  trois locales.
- Tests réels microphone, latence réseau, cache audio, reprise arrière-plan et
  synchronisation sur deux appareils.
- Audit de la configuration Supabase/Edge Functions, secrets, JWT, limites et
  coût ; les limites bêta sont décidées mais leur configuration opérationnelle
  dans les tableaux de bord fournisseurs reste à vérifier.

## Tests et CI

Dernière validation locale complète du 28 novembre : **1 569 tests hôte
réussis**, douze diagnostics positifs exclus sans opt-in, couverture
**78,7 %** (16 756 / 21 292 lignes). L'analyse Flutter
globale est propre. Les 25 diagnostics ciblés passent avec opt-in ; la sonde
compilée en mode produit les refuse, même avec l'option fournie.

La pyramide de tests de l'app est formalisée en six étages (Unit, Widget, Data, Flow,
Device E2E, Golden) dans le [guide d'écriture](docs/tests/writing-tests.md#1-the-test-pyramids).
L'étage Flow est livré (`test/flows/`, l'app entière sur l'hôte, sur un compte connecté simulé à adapter avec V1-04) ; l'étage Golden et l'E2E hors ligne sont **planifiés, pas livrés** :
le [plan de tests](docs/plans/2026-11-30-test-pyramid.md) visait 90 % de
couverture hors code généré ; l'objectif est atteint au lot 3. Mesure du 2 décembre en CI : **90,2 %**
hors code généré et classes de tables Drift (79,2 % en CI en comptant tout), avec
un plancher CI de **90 %** sur ce chiffre.

Tableau de bord des tests ([plan du 4 décembre](docs/plans/2026-12-04-test-dashboard.md)) :
lot 1 livré, chaque job de tests de l'app, des fonctions Edge et de l'E2E Android
écrit un rapport JSON par niveau (artefacts `test-report-*`, voir
[Test report](docs/tests/README.md#test-report)). Les suites Patrol Android
comptent comme l'E2E de l'app (décision de Thomas du 5 décembre). B3 et B4 ne
sont pas encore mesurés (fil à part) ; l'E2E iOS n'a pas de lancement en CI. Lot 2 livré : `tool/test_dashboard.py`
écrit la page (pyramide, couverture par comportement, échecs, instables,
archive). Lot 3 livré : chaque nuit sur `main`, `test-dashboard-nightly.yml`
relance les tests de l'app et des fonctions Edge, reprend l'E2E de nuit et
publie la page dans `tests/` de `gh-pages` avec son historique ; les messages
d'échec E2E n'y sont jamais publiés. Première publication faite le 5 décembre
(https://lampeb.github.io/PonderIn/tests/). Suite ([plan du 5 décembre](docs/plans/2026-12-05-dashboard-widgets.md)) :
lot A livré, la vue d'ensemble est un tableau de blocs à personnaliser (ajout,
retrait, place, largeur, titre) avec un choix de thèmes de couleurs, gardés
dans le navigateur. Lot B livré : bloc « Couverture par fonctionnalité et
niveau » (une colonne par niveau de la pyramide, « par comportement »). Lot C
livré : réglages par bloc (seuils, période, lignes par fonctionnalité ou par
risque, nombre affiché) et bloc « Erreurs les plus fréquentes ». Widgets
génériques ([plan](docs/plans/2026-12-05-dashboard-generic-widgets.md)) : lot 1
livré, widgets « Chiffre » et « Graphique » ajoutables plusieurs fois, chacun
avec ses réglages (indicateur, seuils, période, filtre par niveau ou
plateforme) ; les tuiles et les deux courbes en sont des préréglages. Lot 2
(Tableau) livré : widget « Tableau » (lignes, colonnes et mesure au choix),
dont la Pyramide et la couverture par fonctionnalité et niveau sont des
préréglages. Lot 3 (Liste) livré : widget « Liste » (source, nombre et seuil
au choix), dont « Depuis la nuit d'avant », les erreurs les plus fréquentes et
les tests instables sont des préréglages. La page prend l'allure de l'exemple
de Thomas ([plan](docs/plans/2026-12-05-dashboard-example-look.md)) : lot 1
livré, ses feuilles de style et ses thèmes, son en-tête avec le menu
« Display », les tuiles KPI au-dessus des onglets et ses onglets. La page
est en anglais (lot « Anglais »), pour des candidatures internationales. Le tableau
« Coverage by feature and level » montre une barre empilée par fonctionnalité
(lot « Barre empilée ») : chaque comportement compte une fois, au niveau le
plus bas qui le teste ; un test plus haut qui refait la même vérification
est une revalidation, hors mesures (règle de Thomas). Depuis le lot R1 du
[plan des revalidations](docs/plans/2026-12-07-revalidations.md), le
catalogue le dit : chaque preuve au-dessus de l'étage le plus bas porte
« (partie : <raison>) » si elle prouve une autre partie du « alors » (elle
compte ; le tableau de bord la comptera au lot R2), ou « (revalidation : <raison>) » si elle refait la même vérification,
et `tool/check-behaviours.ps1` refuse une preuve plus haute sans note
(101 parties, 0 revalidation ; 11 preuves retirées : 2 doublons, 5 hors sujet
et 4 tests plus bas qui passaient sous une ligne 🐞).

Depuis le 2 décembre, la doc a **deux pyramides** : l'app (six étages) et le
backend Supabase (six étages, de B1 « logique serveur » à B6 « E2E avec
comptes »), avec un objectif par étage (aucun sous 90 %, listes visées à
100 %). La CI applique le plancher global de 90 % de l'app et, depuis le
lot S1 (3 décembre), les planchers Deno : B1 à 97,2 % et B2 à 94,7 % (plancher
90 %, chaque fonction comprise), les 4 fichiers critiques serveur à 100 %
(plancher 95 %) et la liste B2 à 7/7 : six fonctions Edge testées en accès
accepté et refusé jusqu'à leur handler, le point retiré `elevenlabs-proxy` par
son 410. Depuis le lot S2a, la CI vérifie aussi la matrice d'accès B3
(chaque table × opération × profil, résultat autorisé ou refusé), le rejeu de
chaque migration (001 à 003 archivées, 000 les remplace pour toute nouvelle base) et un test pour
chaque fonction SQL appelée. Depuis le lot S2b, elle mesure aussi la
couverture des instructions PL/pgSQL (`plpgsql_check`) : 98,0 % le
4 décembre, chaque fonction au-dessus du plancher de 90 %. Depuis le lot S2c,
sur les PR qui touchent le backend et chaque nuit, elle démarre la vraie pile
Supabase en local et y vérifie les parcours de compte, le bucket audio, les
7 fonctions Edge et les règles sensibles par l'API REST. Les tests de contrat sont **planifiés, pas livrés** (lot S2d ; pas de
plancher par dossier de l'app, Thomas garde le seuil global le 5 décembre,
[plan « tests par comportement »](docs/plans/2026-12-02-tests-by-behaviour.md)) : voir le
[plan front + back](docs/plans/2026-12-02-test-pyramid-front-back.md), ramené
au backend le 3 décembre, et l'[inventaire backend](docs/tests/backend-inventory.md)
qui détaille l'état des listes B2 et B3.

Depuis le 2 décembre, la mesure principale est le
[catalogue des comportements V1](docs/tests/behaviours.md) (292 comportements,
[plan](docs/plans/2026-12-02-tests-by-behaviour.md)) : 149 à risque élevé, dont
122 vérifiés, 6 partiels, 15 défauts connus enregistrés, **aucun sans test**, 2
appareil seulement et 4 pas encore livrés. **Couverture par comportement**
(✅ ou 🐞, hors ⏳) : 260 / 284 = 91,5 % le 8 décembre (259 / 283 le 6 décembre), objectif 90 % atteint en six PR
par fonctionnalité ([plan du 6 décembre](docs/plans/2026-12-06-behaviour-coverage-90.md),
PR 1 : voix et mains libres ; PR 2 : écrire et cartes ; PR 3 : préparer une session, session, révision espacée et série ; PR 4 : listes, mots, import et export ; PR 5 : accueil, progrès et réglages ; PR 6 : grammaire, rappels, données, démarrage, interface ; puis tickets V1-24 et V1-25) ; le script l'affiche, refuse qu'une ligne couverte cesse de l'être sans une nouvelle raison « rétrogradé : », et qu'une ligne non couverte sorte du compte sans une nouvelle raison « reclassé : ». Un
comportement se prouve à l'étage le plus bas ; un test plus haut qui refait la
même vérification est une « revalidation » qui ne compte pas, et un test plus
haut qui prouve une autre partie (l'écran quand la règle est prouvée plus bas)
compte (règles de Thomas du 6 et du 8 décembre, « Étage » de `docs/tests/behaviours.md`). `tool/check-behaviours.ps1` vérifie
chaque preuve en CI et refuse toute hausse au-dessus de 0 comportement à
risque élevé sans test (plafond 0 depuis le 5 décembre, fin du lot B), sauf
ligne justifiée « ajouté : » ou « rétrogradé : ». Depuis le 9 décembre,
`tool/check_empty_tests.py` refuse en CI un test Dart sans vérification ou
avec une vérification toujours vraie
([décision](docs/decisions/2026-12-09-tests-qui-peuvent-echouer.md)). Un mot modifié garde la
progression de son ancienne forme, contre la règle de Thomas (défaut
enregistré, WORD-08, correction au lot V1-08). Les écrans hors V1 (connexion au premier
lancement, compte, abonnement, IA, lien de partage) restent visibles, et
la 4e liste créée ouvre l'offre d'abonnement
(défauts enregistrés, OFF-02, OFF-12, SETG-11, V1-04 à V1-06). Sur Android, le réglage
vocal Course, celui par défaut, demande le modèle Whisper de 142 Mo dès que
l'écoute démarre, sans accord (défaut enregistré, VOICE-13 et VOICE-14, V1-23). Une session mains libres va
jusqu'au bilan sans toucher l'écran, prouvée avec la vraie écoute et le moteur
Système (HF-01, 6 décembre ; le réglage Course garde le défaut V1-23), et chaque mode
choisi sur le parcours du jour démarre la révision dans ce mode. Une vraie relance de l'app
(même fichier de base, mêmes préférences) garde listes, mots, sessions, dates
de révision, listes de départ modifiées ou supprimées et langue ; après une
relance sans réseau, la part de la série confirmée par le serveur est perdue
(défaut enregistré, V1-03 et V1-04). Un mot
modifié montre sa nouvelle forme à la session suivante et son ancienne forme est
refusée ; un mot supprimé quitte les révisions et le compte de l'accueil. Un
mot collé en forme décomposée est gardé tel quel et le même mot tapé
normalement est refusé au quiz (défaut enregistré). Une carte apprise revient
sur l'accueil et dans la révision le jour prévu, pas avant ; après 30 jours
d'absence toutes les cartes sont dues, et une heure de téléphone reculée ne
planifie aucune carte dans le passé. Une liste exportée part au partage et se
réimporte avec la même paire et les mêmes mots ; un fichier vide ou d'une
autre app est refusé sans rien créer, avec un message anglais brut (défaut
enregistré, V1-10). Chaque version de la base présente dans `main` (1, 2, 10 à 15) est testée en
mise à jour avec les données de l'apprenant ; une mise à jour arrêtée au milieu
laisse désormais l'ancienne base intacte (transaction, 3 décembre). L'app tuée
au milieu d'un import ou d'une suppression de liste laisse la liste entière ou
absente, jamais à moitié, et les cartes notées avant un arrêt brutal ou un
« Quitter » restent notées. Un mot de départ réécrit ou supprimé par
l'apprenant le reste quand le contenu de départ est appliqué de nouveau ; mais
une nouvelle version du contenu n'atteint pas une installation déjà servie
(défaut enregistré : contenu appliqué une fois par paire, de nouveau
seulement si une version change à la main la clé du drapeau ; version du
contenu jamais lue). En anglais comme en coréen, les écrans principaux et une
session de cartes ne montrent aucun texte d'interface français (texte
affiché, infobulles, lecteur d'écran) et rien ne déborde ; les dialogues et
les autres modes de révision ne sont pas parcourus. La série affichée est
calculée sur l'appareil depuis le 4 décembre
([ADR](docs/decisions/2026-12-04-offline-streak.md)) : une session compte
tout de suite, hors ligne aussi (première série, jour suivant, deux sessions
le même jour, jour manqué), et le serveur arrive au même chiffre quand les
jours lui sont rejoués. Sans réseau, un parcours V1 tente encore le serveur
du compte (profil, série) et le téléchargement des polices : aucune police
de l'interface, hangul compris, n'est livrée avec l'app (défauts
enregistrés, V1-04 et V1-07).

La CI obligatoire comprend les tests sur push, la qualité Flutter, les
frontières fournisseurs, les secrets, les dépendances, la sécurité des
workflows et les builds Android/iOS. Les huit checks du parent examiné
`36e3931` sont verts avec provenance workflow/événement/PR/tête/base vérifiée.
Les checks de chaque nouvelle tête sont suivis dans la PR ; un résultat
antérieur ne satisfait jamais le sas du nouveau commit. Aucun APK/IPA n'est
publié par ces contrôles.

La validation serveur locale passe **20 suites PostgreSQL** (au lot S2b) après migrations
réelles, les upgrades historiques 012/015/017, l'activation générée et quatre
courses à deux connexions (reset, purge, jour étudié, bail seed). Le contrat
Patrol actuel est **`study-catalog-v5`**, après **029** : consentement vrai et
politiques de contenu exactes, gardes Storage, portée complète des triggers et
isolement effectif des événements privés. Les transports Edge refusent les
redirections avec clés ou corps privés.
Les **tests Edge (108 au lot S1) et sept bundles gelés**, 46 tests Python du dépôt, dix
tests Python E2E et le test Node de refus des redirections passent localement.
Les workflows et les politiques de chemins/documentation sont vérifiés.
Le projet de test hébergé est activé depuis le 5 décembre 2026 : migrations
jusqu'à 029, contrat `study-catalog-v5`, 40 comptes de scénario et
`PATROL_E2E_ACTIVATION` posée. La première suite complète sur `main`
([run 47540331468](https://github.com/LampeB/PonderIn/actions/runs/47540331468))
a ses 10 groupes verts, après une relance de deux jobs en échec
d'infrastructure (Maven 429, plantage de l'émulateur au démarrage). Le
cluster jetable est arrêté.

Les comportements actuellement livrés et leurs preuves sont regroupés par
contrat, plutôt que par ancien passage de validation :

- [Synchronisation](docs/synchronization.md) : file durable, identité qualifiée
  par propriétaire, tombstones et purges, checkpoint rejouable. SQLite 16
  remplace les instantanés complets du pull par des révisions ciblées, en
  préservant édition/ACK et descendants modifiés. Le rattrapage à une ligne
  est exercé sur 34 000 concepts et 68 000 variantes. Les historiques d'étude
  et les compteurs se libèrent hors de leurs surfaces actives.
- [Voix/audio](docs/stt-improvement-plan.md) : capture partagée ou système
  exclusive, arrêt confirmé par session avant nouvelle lecture/micro/note,
  refus et erreurs récupérables. Le pont iOS conserve 1110/no_match. Les
  traces hôte et compilations natives ne constituent pas des essais physiques.
- [Fournisseurs](docs/runbooks/provider-budget.md) : limites, baux, identité
  de session et requêtes bornées. La preuve seed porte sur l'objet Storage
  courant, y compris sous rôle serveur. Les anciens objets non prouvés restent
  conservés mais illisibles ; secours appareil et cache privé utilisable.
- [Pratique libre](docs/design/map/pratique-libre.md) : feuille Quoi/Sens/Mode,
  cartes annoncées sans répétition de remplissage, inconnus distincts des
  zéros. Le configurateur complet reste accessible depuis toute liste avec
  sa paire, garde l'historique inconnu sélectionnable et son compteur lisible.
- [Leçons et drills](docs/design/map/grammar-drills.md) : accès au lecteur
  après maîtrise, prérequis relus au lancement, notation stricte après NFC,
  consignes visibles/parlées cohérentes. Les 272 vecteurs des six catalogues
  conservent leurs résultats avec entrée NFD. La règle anglaise a/an garde
  Nourriture + Salutations et le seuil de cinq noms éligibles.
- [Couverture fonctionnelle, archivée](docs/archive/tests/feature-coverage.md) : liens Auth mobiles
  traités une seule fois, confirmation d'inscription sans faux bootstrap,
  droits RevenueCat attachés au compte et récupérables après panne. Le rappel
  de série ne protège qu'une chaîne civile encore active, avec jours locaux
  durables acquittés ou en attente.

Le premier cycle de vingt passes s'est arrêté sans convergence. L'utilisateur
autorise le **cycle 2, vingt nouvelles passes au maximum**, le 28 novembre.
Les relecteurs restent libres d'explorer ; les correcteurs cherchent cause,
cas voisins, consommateurs et effets. Les dix premières passes sont réunies
par groupes de quatre verdicts avant correction. La passe 10 relève treize
Important distincts, corrigés ensemble avec leurs cas voisins. Sa Suggestion
sur le journal de métadonnées reste conservée comme optimisation non bloquante.

Convergence collective **0/2** après **10/20** (cumulée 30).
Le cycle 2 est clos : l'utilisateur accepte une
[exception pour cette seule intégration](docs/decisions/2026-11-28-main-integration-exception.md).
Elle a été fusionnée avec les constats Bloquant/Important connus traités, les
huit checks CI verts sur la tête finale, les conversations résolues et
l'approbation du bot de l'époque. Son attestation distincte ne prétend pas à une convergence. Les audits
généraux suivants ont leur liste de travaux et des PR de correction ciblées.
Pour les PR suivantes, la convergence suit
[`docs/pr-validation.md`](docs/pr-validation.md) : les profils exigés par les
fichiers de la PR (les quatre pour le code de l'app, depuis le
[9 décembre](docs/decisions/2026-12-09-review-by-changed-files.md)) propres
sur le même SHA, sur Codex et Claude, deux passes de suite depuis le
[8 décembre](docs/decisions/2026-12-08-two-clean-passes.md) ; tout commit remet
le compte à zéro. Une PR n'a qu'un seul cycle (P1 à P10, choix du
9 décembre). Les rapports, doublons, commandes et anciens
résultats sont conservés dans les registres du
[premier cycle](docs/archive/reviews/2026-11-27-integration.md) et du
[cycle 2](docs/archive/reviews/2026-11-28-integration-cycle2.md), selon
[le protocole de PR](docs/pr-validation.md).

## Documentation et gouvernance

- **Ponderin** est le nom de travail interne de l'application. Le renommage
  visible peut avancer pendant le développement ; la disponibilité de marque,
  domaine et stores reste à vérifier avant toute diffusion externe, et les
  identifiants `vocab_kr` restent temporairement stables. Voir la
  [décision](docs/decisions/2026-11-23-ponder-working-name.md).
- Le nom retenu pour le dépôt GitHub est **PonderIn** (décision utilisateur du
  26 novembre). L'opération distante suit la fusion de l'intégration dans `main`
  et ne change pas les identifiants techniques Flutter.

- La racine du dépôt est un vault Obsidian versionné. Son point d'entrée est
  [`docs/knowledge-base/00-Accueil.md`](docs/knowledge-base/00-Accueil.md) ;
  Git et Markdown, et non une base Obsidian séparée, restent la source de
  vérité.
- [`AGENTS.md`](AGENTS.md) oblige tout agent à consulter le portail et la
  spécification active avant une décision matérielle, à demander une décision
  absente ou ambiguë, puis à documenter la réponse.
- Le hook versionné `.githooks/pre-commit`, installé par
  `tool/install-git-hooks.ps1`, vérifie les liens Markdown et refuse un commit
  de code/configuration sans mise à jour documentaire. Son usage et l'exception
  rare sont documentés dans
  [`docs/runbooks/documentation-et-commits.md`](docs/runbooks/documentation-et-commits.md).
- Le protocole de validation des PR est décidé : quatre relecteurs agents
  indépendants doivent converger avant la fusion, sans se substituer à la CI.
  Le skill, les quatre profils, le hook et la CI sont en place ; l'activation
  du Dependency Graph et des alertes Dependabot a été réalisée le 26 novembre
  (la comparaison des dépendances répond désormais). La protection GitHub de
  `main` exige huit checks CI, une branche à jour, des commits signés et la
  résolution des conversations, y compris pour l'admin, sans approbation. La
  PR nº 2 a été fusionnée avec l'attestation d'exception du 28 novembre et
  le bot d'approbation de l'époque, retiré depuis ; voir
  [`docs/pr-validation.md`](docs/pr-validation.md).
- Depuis le 1er décembre, la revue par agents se fait avant GitHub et GitHub
  ne vérifie que la CI : le statut `PR / Independent agent reviews` n'est plus
  requis sur `main`, et le bot d'approbation, son workflow et le chemin léger
  sont retirés. Le compte rendu des relecteurs est écrit dans la PR, puis
  l'auto-merge fusionne dès que les checks obligatoires sont verts. Voir la
  [décision](docs/decisions/2026-12-01-review-before-github.md).
- Depuis le 5 décembre, chaque PR porte un tableau de revue (une ligne par
  relecteur, une colonne par passe, des cellules `X,Y,Z` de Bloquants,
  Importants et commentaires) vérifié par le check `PR / Review report`, obligatoire sur `main` ; voir la
  [décision](docs/decisions/2026-12-05-review-table-gate.md). Depuis le
  8 décembre, ce check exige deux passes propres de suite sur la tête, avec
  huit verdicts chacune (quatre Claude, quatre Codex) ; voir la
  [décision](docs/decisions/2026-12-08-two-clean-passes.md). Depuis le
  9 décembre, les profils exigés suivent les fichiers de la PR (Produit/contrat
  seul pour des docs), chacun sur Claude et Codex, les relecteurs Claude
  tournent sur Sonnet et les rapports sont courts ; voir la
  [décision](docs/decisions/2026-12-09-review-by-changed-files.md).
  GitHub bloquant `pull_request_target` sur les dépôts publics, le check tourne
  sur `pull_request` avec le script de `main`
  ([décision](docs/decisions/2026-12-05-review-table-pull-request.md)).
- Le corpus vocal de travail reste local et interdit par le garde de PR.
  Les deux historiques affectés ont été purgés avec sauvegarde ; l'utilisateur
  a explicitement accepté le reliquat des anciens objets GitHub pour cette
  intégration. Aucun effacement de ces caches n'est revendiqué.
- Les anciennes maquettes, audits et plans V1/V2 ont été retirés du vault pour
  éviter les sources concurrentes ; leur historique reste récupérable dans Git.
- Nettoyage avant V1 (T1) : les 60 fichiers du dossier `canvas` des
  maquettes (≈770 Ko, cités par aucun document) sont supprimés ; le README des
  maquettes annonçait déjà un seul prototype conservé.
- Nettoyage avant V1 (T3a) : les widgets `MasteryBar` et `StreakCounter`, présents
  depuis le commit initial et sans aucune référence dans le code, les tests, la
  CI ni les docs, sont supprimés. Le reste du code non importé est classé à part :
  les capacités reportées à V2/V3 (comptes, STT) ne sont pas supprimées par le
  nettoyage.
- Nettoyage avant V1 (T3b) : l'ancien `HomeScreen`, remplacé par `V3HomeScreen`
  dans le routeur, est supprimé avec son test et sa ligne de `theme_sweep_test`.
  Le rappel de série reste couvert sur la vraie route `/home` par
  `authenticated_reminders_test` ; la valeur de série affichée est vérifiée
  sur l'accueil (`streak_flow_test`), pas encore sur le profil ni les
  statistiques (STRK-06 du [catalogue des comportements](docs/tests/behaviours.md)).
- Validation des PR (décision du 30 novembre) : chaque PR est relue par Codex
  et par Claude. Une passe = les profils exigés par les fichiers de la PR
  (depuis le 9 décembre, les quatre pour le code de l'app) sur Codex et sur
  Claude, en parallèle sur le même SHA (huit verdicts au plus, consolidés avant tout correctif ;
  itérations `2k-1` et `2k`, soit 10 passes au plus, un seul cycle par PR
  depuis le 9 décembre). Depuis le 8 décembre,
  une session Claude du cloud lance Codex sur le PC de Thomas, et une PR ne
  fusionne qu'après deux passes propres de suite sur sa tête, avec les
  verdicts de tous les profils exigés ; voir
  [la décision du 30 novembre](docs/decisions/2026-11-30-codex-and-claude-review.md),
  [celle du 8 décembre](docs/decisions/2026-12-08-two-clean-passes.md),
  [celle du 9 décembre](docs/decisions/2026-12-09-review-by-changed-files.md) et
  [`docs/pr-validation.md`](docs/pr-validation.md).
- Nettoyage avant V1 (T2) : la documentation de tests a une entrée unique,
  [`docs/tests/README.md`](docs/tests/README.md), qui regroupe `TESTS.md`,
  `writing-tests.md`, `feature-coverage.md` (archivé le 2 décembre, remplacé
  par `behaviours.md`) et `test-scenarios.md` et décrit
  comment vérifier un changement comme le fait la CI. Depuis le 5 décembre,
  `TESTS.md` à la racine est une page de synthèse pour les visiteurs
  (stratégie, portes CI, revue par agents, reporting), demandée par Thomas ;
  elle ne fixe aucune règle : en cas d'écart, `docs/tests/` fait foi.
- Nettoyage avant V1 (T5) : les deux journaux bruts de revue de la PR nº 2
  (≈3 000 lignes) quittent `docs/reviews/` pour
  [`docs/archive/reviews/`](docs/archive/reviews/2026-11-27-integration.md),
  dossier d'historique jamais normatif. Seuls les chemins changent ; aucune
  décision acceptée n'est réécrite.
- Nettoyage avant V1 (T6) : le nom de travail Ponderin remplace « VocabKR » dans
  les textes (profils d'agents `.codex`, skill de validation des PR, commentaire
  d'en-tête de la migration 000, User-Agent du script E2E, description du
  `pubspec.yaml`). Les identifiants techniques (`vocab_kr`,
  `com.vocabkr.vocab_kr`, `vocabkr://`) ne changent pas, conformément à la
  [décision du 23 novembre](docs/decisions/2026-11-23-ponder-working-name.md).
- Nettoyage avant V1 (T7) : le skill `seed-content` a une source éditable unique,
  `.agents/skills/seed-content/SKILL.md`. La copie de `.claude/skills` reste un
  vrai fichier (les liens symboliques Git ne sont pas suivis sur un poste Windows
  par défaut) et un test de la validation des PR échoue si elle diverge. Voir
  [`docs/seed-content-authoring.md`](docs/seed-content-authoring.md).
- Nettoyage avant V1 (T8) : `build_release.ps1` et `run_tests.ps1` quittent la
  racine pour `tool/` et se calent sur la racine du dépôt quel que soit le
  dossier d'appel (`run_tests.ps1` pointait vers un ancien dépôt en dur). Ses
  valeurs par défaut (fichier d'environnement `test.free.env.json` et trois
  cibles Patrol historiques) restent à réviser : voir [`docs/tests/README.md`](docs/tests/README.md)
  pour les suites maintenues.
- Nettoyage avant V1 (T9) : huit dépendances sans aucun import sont retirées du
  `pubspec.yaml` (`image_picker`, `cached_network_image`, `qr_flutter`,
  `mobile_scanner`, `lottie`, `riverpod_annotation`, `json_annotation`,
  `riverpod_generator`), avec le dossier d'assets vide `assets/animations/`.
  Aucune permission caméra ou photos n'était déclarée. Les capacités reportées à
  V2/V3 (Supabase, IA, TTS/STT, achats) gardent leurs dépendances.

## Priorités recommandées

1. Spécifier l'identité locale et la reprise des données, puis découpler le
   démarrage, le seeding et la progression des comptes et services distants.
2. Isoler les parcours et dépendances reportés ; embarquer les ressources et
   vérifier une première ouverture réellement sans réseau.
3. Corriger les retours V1 de sauvegarde FSRS, notation, import local,
   navigation, accessibilité, statistiques et rappels conservés.
4. Valider la persistance au redémarrage et les parcours locaux sur appareil ;
   cadrer une sauvegarde de progression avant de la présenter comme complète.
5. Préparer une réintroduction progressive des comptes/IA en V2, puis des
   abonnements en V3, sans perdre les données locales.

## Références

- [Portail documentaire](docs/README.md)
- [Base de connaissances](docs/knowledge-base/00-Accueil.md)
- [Décisions produit](docs/design/map/app-map.md)
- [Couverture et stratégie de test](docs/tests/README.md)
- [Roadmap de contenu](docs/content-roadmap.md)
