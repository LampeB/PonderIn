# Comptes E2E permanents par scénario

Décision du 1 octobre 2026 : **chaque scénario possède son propre compte**,
réutilisé et remis dans un état connu avant chaque exécution. Le catalogue
[scenarios.json](../../tool/e2e/scenarios.json) contient 40 identifiants stables,
y compris les anciens tests. Aucun compte personnel ne doit être inscrit.

## Activation Supabase

1. Réactiver le projet si nécessaire. Appliquer les migrations manquantes dans
   l'ordre de [la CI PostgreSQL](../../.github/workflows/pr-validation.yml),
   jusqu'à [029](../../supabase/migrations/029_review_event_readiness.sql).
   Patrol exige les gardes de [013](../../supabase/migrations/013_e2e_isolation.sql),
   les suppressions persistantes de [014](../../supabase/migrations/014_vocabulary_tombstones.sql),
   les identifiants qualifiés par propriétaire de [015](../../supabase/migrations/015_vocabulary_owner_namespace.sql),
   le contrôle des écritures de [016](../../supabase/migrations/016_vocabulary_write_order.sql),
   l'inventaire et le rattrapage de [017](../../supabase/migrations/017_vocabulary_pull_catchup.sql),
   les protections de la progression et des tombstones de [018](../../supabase/migrations/018_vocabulary_progress_boundaries.sql),
   les références de défi contrôlées par [019](../../supabase/migrations/019_challenge_list_boundaries.sql),
   la convergence après purge physique de [020](../../supabase/migrations/020_vocabulary_physical_purges.sql)
   l'autorisation d'amitié de [021](../../supabase/migrations/021_friendship_consent.sql),
   les jours d'étude de [022](../../supabase/migrations/022_study_days.sql)
   et l'identité catalogue des tombstones de 023. La migration 024 étend aux
   concepts et variantes la visibilité de leur liste pour les amis confirmés.
   [025](../../supabase/migrations/025_patrol_upgrade_readiness.sql) répare
   les anciens chemins 012/015 et exige `study-catalog-v2`. La migration 026
   ajoute la réservation des clips du catalogue et ne change pas ce prévol.
   La migration 027 lie la lecture seed à une preuve d'upload et réinstalle
   les gardes SELECT. Elle établit `study-catalog-v3`, avec
   vérification exacte des commandes, rôles et prédicats de lecture, en plus
   des protections d'écriture et du bucket privé établies en 025.
   La migration 028 rétablit le consentement vrai de `lists_friends` et exige
   alors `study-catalog-v4` : les sept politiques permissives de lecture
   du contenu sont vérifiées exactement, sans permissive supplémentaire, et
   les triggers requis gardent leur portée complète sans WHEN inhibiteur.
   La migration 029 restaure la frontière propriétaire de `review_events` et
   établit **`study-catalog-v5`**. Elle exige RLS active, droits client effectifs
   attendus et politique permissive exacte, sans rôle contournant cette RLS.
   La version actuelle de
   [007](../../supabase/migrations/007_audio_storage.sql) ferme les lectures
   client de `vocab-audio` jusqu'aux règles définitives de
   [012](../../supabase/migrations/012_security_boundaries.sql).
   Si le projet a appliqué une ancienne version de 007 et attend encore
   012, rejouer la version actuelle de 007 avant les autres étapes. Si la
   version actuelle de 012 est déjà appliquée, passer aux migrations manquantes.

   Si 008, 009 et 012 à 029 restent à appliquer et que les migrations 000,
   004 à 007, 010, 011 et `add_subscription_type.sql` sont déjà présentes,
   le générateur
   `python3 tool/e2e/build_activation.py > /tmp/activer-vocab-e2e.sql` regroupe
   008, 009 et 012 à 029 dans une transaction. Si une ancienne version de 015
   à 021 est déjà présente, fermer d'abord la RPC de reset aux rôles client
   avec `REVOKE EXECUTE ON FUNCTION public.reset_e2e_account(text) FROM PUBLIC, anon, authenticated;`.
   Appliquer les migrations manquantes. La migration 020 met à jour un ancien
   017 sans rejouer les migrations appliquées. La migration 025 établit le
   contrôle d'écriture v2 ; 027 complète Storage en v3, 028 établit v4 puis 029 v5
   avant toute activation. Si 023 est déjà installée, appliquer uniquement les
   migrations 024 à 029 manquantes,
   sans rejouer les migrations précédentes.

   Les migrations doivent être appliquées avec des fins de ligne LF. Les
   contrôles de préparation comparent mot pour mot le texte des règles sur
   plusieurs lignes : un script collé en CRLF (copie Windows) s'applique sans
   erreur mais laisse `e2e_patrol_contract()` à NULL. `.gitattributes` force
   LF pour les `.sql` et le générateur écrit toujours en LF. Constaté le
   5 décembre 2026 sur le projet de test, corrigé en recréant les fonctions
   sans `\r`.

   Premier lancement hébergé (5 décembre 2026) : toutes les suites échouaient
   avant leur premier écran, car l'appel GET de `e2e_patrol_contract` sans
   `params` lève une ArgumentError dans postgrest avant toute requête. Le
   helper passe désormais une map vide.

   Les chemins historiques 012/015 vérifiés sont ceux de `90a8298`. Une version
   antérieure de 012 sans les politiques SELECT restrictives reste refusée
   dès 013 : diagnostiquer ce schéma avant de poursuivre, sans contourner le
   prévol. Le contrat v5 vérifie les protections Storage actives, la portée des
   commandes et rôles, leurs prédicats, RLS et le bucket privé, puis les gardes
   de namespace 015 et d'ordre d'écriture 016, avec tous les contrôles ultérieurs.
2. Avant toute publication du secret CI, créer l'environnement GitHub Actions
   `patrol-e2e`. Dans *Deployment branches and tags*, sélectionner les branches
   et tags explicitement autorisés et ajouter uniquement la branche `main`.
   Depuis la racine du dépôt, avec `.env.json` configuré pour ce projet :

   ```bash
   python3 tool/e2e/provision.py --publish-github
   ```

   Saisir la clé Supabase `service_role` ou secret key dans l'invite masquée du
   terminal. Ne pas la coller dans un chat. Elle reste en mémoire et n'est
   transmise ni à GitHub ni à l'APK. Le provisionnement exige l'origine HTTPS
   du projet Supabase et s'arrête sur toute redirection. L'option GitHub
   nécessite `gh auth login` et écrit le secret des comptes dans
   l'environnement `patrol-e2e`.
3. Sauvegarder **privément** `.e2e/accounts.json`. Ce fichier ignoré par Git
   conserve les mots de passe et UUID ; `test.accounts.env.json` est généré
   pour Patrol. Les fichiers sont écrits avec des permissions 0600 sur POSIX
   et une ACL réservée à l'utilisateur courant sur Windows.
4. Une fois les migrations appliquées, vérifier le schéma Patrol du projet
   qui correspond aux secrets CI avec le contrôle en lecture seule.

   ```bash
   python3 tool/e2e/check_activation.py --config .env.json
   ```

   Lorsque le contrôle réussit, définir la variable de dépôt GitHub
   `PATROL_E2E_ACTIVATION` à `study-catalog-v5` pour autoriser le CI manuel et
   planifié. Une valeur absente ou différente garde le CI désactivé. Retirer
   la variable pour suspendre les lancements. Lancer ensuite une suite et
   vérifier son résultat réel.

   Chaque soir sur `main`, si la variable n'a pas cette valeur, le workflow
   *Nightly E2E dispatch* échoue avec un message qui dit pourquoi les suites
   n'ont pas tourné, et GitHub envoie sa notification d'échec. Pour une pause
   voulue, mettre la variable à `paused` : le workflow reste vert et note
   seulement la pause.

L'outil crée les comptes via l'API administrateur, avec email confirmé et
métadonnées administrateur identifiant le scénario. Il les inscrit via une RPC
réservée au rôle serveur. Une relance reprend une création interrompue sans
changer les mots de passe ni recréer les identités. Un compte distant existant
sans sauvegarde locale ou une identité incohérente provoque un arrêt, sans
adoption ni suppression. Le fichier `.e2e/project.json` lie les données au projet.
Les adresses générées sont consultables dans le fichier privé ; rien à inventer
ou à saisir manuellement pour chaque test.

L'ancien compte partagé reste non attribué et ne peut plus appeler le reset.
Aucun compte existant n'est supprimé par cette migration.

## Isolation et état initial

Chaque `isolatedPatrolTest` reçoit un `scenarioId` explicite. La configuration
`TEST_ACCOUNTS_JSON` associe chaque ID à un UUID, email, mot de passe et pseudo.
Les UUID et emails doivent être distincts ; aucune entrée de secours partagée.
Avant `app.main()`, le helper :

1. vérifie le schéma Patrol hébergé en lecture seule, sélectionne le compte du
   scénario, se connecte et vérifie UUID et email ;
2. appelle `reset_e2e_account(p_scenario_id)` et vérifie identité, scénario,
   pseudo et baseline `empty-free-v1` ;
3. vide transactionnellement les tables SQLite et les préférences locales ;
4. démarre l'app, puis les étapes `given.*` construisent les préconditions.

Le serveur vérifie l'association compte/scénario sous verrou. La liste
`e2e_private.accounts` a RLS activée sans politique client et des droits retirés.
La fonction sans argument est privée ; le client ne peut cibler un autre UUID.
Une erreur annule le reset et fait échouer uniquement le scénario concerné.
Les autres suites continuent même après un échec. Les processus Android sont renouvelés par Test Orchestrator avec
`clearPackageData=true`. Le démarrage de l'application utilise l'initialisation
Supabase habituelle et chaque scénario se connecte avec son compte dédié.
Le helper Patrol refuse la définition `TEST_SESSION`.
La migration 012 étend le verrou transactionnel aux tables de relations et de
contenu avant le précontrôle : une écriture intercompte arrivant pendant le
reset attend sa fin au lieu d'être supprimée après un contrôle déjà passé.
La migration 013 refuse dès l'écriture les amitiés, demandes, défis et
progressions intercomptes impliquant un compte attribué à un scénario. Elle
contrôle aussi le propriétaire de la liste du défi ou de la variante étudiée.
La progression d'un compte E2E sur ses propres listes reste autorisée.
Le prévol CI, le helper Patrol et le reset exigent tous `study-catalog-v5`
depuis `e2e_patrol_contract()`. Cette réponse confirme les prérequis de 012,
les déclencheurs d'isolation de 013, les gardes de suppression de 014, les
clés qualifiées par propriétaire de 015, le contrôle des écritures de 016,
l'inventaire et les déclencheurs de rattrapage de 017, les protections
de 018 et 019, la prise en compte des purges de 020 et les droits
sociaux et d'historique de 021, la RPC de jour d'étude de 022 et les
tombstones catalogue de 023, avec la réparation et les gardes effectives de
025, puis les lectures et la provenance Storage de 027 et le consentement
effectif des politiques de contenu en 028 et l'isolement effectif de l'historique
en 029. Le prévol et le helper refusent
les réponses v1 à v4 : les anciens contrôles pouvaient accepter un nom
de politique ou un fragment textuel conservé dans un prédicat affaibli.
Les clients de validation n'appellent le reset qu'après le prévol v5.
Après 029, le reset vérifie ce
contrat à chaque appel. Les acceptations historiques ne constituent pas un
feu vert pour les clients actuels. Installer 027 avant le publieur corrigé,
puis 028 avant le nouvel Edge de provisionnement audio, 029 avant le prévol v5, et
vérifier le prévol en lecture seule avant d'activer les jobs. L'activation
générée protège la même fenêtre transactionnelle ; elle n'active aucun projet
hébergé à elle seule.

Le reset efface listes, concepts, variantes, progression, abonnements Supabase,
notifications et classement du compte. Il recrée son profil gratuit avec le
pseudo enregistré. Les historiques serveur optionnels sont également effacés.
Les amitiés, demandes, défis et progressions d'autres comptes sur ses listes
font **refuser** le reset : ne pas créer de fixtures partagées entre scénarios.
Les futurs tests sociaux devront disposer d'une stratégie dédiée documentée.

L'identité Auth est conservée. Le reset ne supprime pas les objets Storage ni
l'état des services externes. RevenueCat est désactivé en mode test et STT est
simulé. Toute nouvelle table synchronisée doit être intégrée au reset et à ses
tests. En `TEST_MODE`, la création de listes ne déclenche pas non plus le seeding
automatique : les fixtures restent seules responsables des listes présentes.
Le teardown reste au mieux ; il ne remplace jamais la préparation.

## Retrouver les comptes sur une autre machine

Les adresses et mots de passe des comptes E2E ne sont **jamais** dans le dépôt.
Ils n'existent qu'à deux endroits : le fichier privé `.e2e/accounts.json` de la
machine qui a lancé `provision.py`, et le secret GitHub `E2E_ACCOUNTS_JSON` de
l'environnement `patrol-e2e`, qui n'est pas relisible.

- Sauvegarder `.e2e/accounts.json` et `.e2e/project.json` dans un gestionnaire
  de mots de passe dès le provisionnement, et noter ici la machine d'origine.
- Sur une nouvelle machine : recopier ces deux fichiers dans `.e2e/` à la racine
  du clone, puis relancer `python3 tool/e2e/provision.py` (sans
  `--publish-github`). La relance reprend les comptes existants sans changer
  leurs mots de passe et régénère `test.accounts.env.json`.
- Sans la sauvegarde, `provision.py` s'arrête volontairement (comptes distants
  sans copie locale). Lancer alors
  `python3 tool/e2e/provision.py --recover --publish-github` : seuls les comptes
  que l'outil a créés pour ce scénario (métadonnées `e2e_managed_by` et
  `e2e_scenario_id`) reçoivent un nouveau mot de passe, écrit dans
  `.e2e/accounts.json` avant l'appel distant. Le secret CI est republié avec les
  nouveaux mots de passe ; sans `--publish-github`, la CI garde les anciens et
  échoue à la connexion. Aucun compte n'est supprimé ni recréé. Sauvegarder
  aussitôt le nouveau fichier.

Pour une recette manuelle sur téléphone, prendre un compte dont aucun scénario
Patrol ne tourne au même moment : le prochain lancement de ce scénario
réinitialise le compte et efface ce que la recette y a créé. La connexion se
fait à la main dans l'app ; une session agent ne saisit pas de mot de passe
vers le Supabase hébergé.

## Ajouter ou lancer un scénario

Ajouter un ID stable dans le test et dans le catalogue, puis relancer le script
de provisioning. Renommer une description ne change pas l'ID ni le compte.

```bash
patrol test --target patrol_test/quiz_test.dart \
  --dart-define-from-file=test.accounts.env.json -d <device-id>
```

La CI crée **dix jobs indépendants**, un par suite, avec **trois jobs maximum
simultanément** (`max-parallel: 3`, `fail-fast: false`). GitHub démarre une suite
en attente dès qu'un créneau se libère. Chaque job possède son propre émulateur.
Une suite dont la première tentative échoue **sans qu'aucun scénario Dart
n'échoue** est relancée **une seule fois** dans le même job
(`tool/e2e/run.sh`, décision dans `tool/e2e/retry.py`) : build Gradle en échec
(Maven Central répond 429), processus d'instrumentation planté au lancement
d'un scénario (« Test instrumentation process crashed », Patrol compte un test
de moins et affiche `Failed: 0`), ou blocage jusqu'au timeout. Un scénario qui
échoue sur une assertion n'est jamais relancé. Une suite verte à la seconde
tentative est marquée instable (`retried` dans son rapport, bandeau « flaky
suite(s) » sur le tableau de bord) ; les rapports de la première tentative
restent dans `e2e-reports/build/e2e-first-attempt/`, et, après chaque tentative
en échec, le logcat de l'appareil et les fichiers de l'orchestrateur de test
dans `e2e-reports/build/e2e-device/`. Le cache Gradle (`setup-java`,
`cache: gradle`) évite que les dix suites retéléchargent toutes les dépendances.
Le timeout est de **3 minutes par scénario**, **25 minutes par tentative
Patrol** (compilation comprise, arrêt forcé après 30 secondes de grâce) et
**60 minutes par job** (installation, émulateur et seconde tentative compris).
Le choix manuel d'un fichier ne crée qu'un job E2E. Le catalogue des dix suites
CI est dans `tool/e2e/matrix.py` ; ajouter toute nouvelle suite à cette liste.
Le verrou reste au niveau du workflow entier pour empêcher deux runs d'utiliser
simultanément le compte d'un même scénario.

La CI fixe `patrol_cli` à **4.4.0**, compatible avec `patrol` **4.6.1**.
Utiliser cette même version localement : `dart pub global activate patrol_cli 4.4.0`.
Une mise à jour du package Patrol doit réévaluer cette compatibilité.

Seuls les jobs issus de `main` utilisent l'environnement GitHub `patrol-e2e`.
`E2E_ACCOUNTS_JSON` appartient à cet environnement. `SUPABASE_URL` et
`SUPABASE_ANON_KEY` restent des secrets du dépôt pour la CI Android. Le
27 novembre, le secret historique a été transféré sous chiffrement scellé vers
la clé de cet environnement, puis sa copie dépôt a été retirée après vérification
de l'écriture. Les identifiants n'ont pas été affichés. La lecture effective du
secret depuis le runner intégré reste à confirmer après fusion et migrations.
Les anciens secrets `TEST_EMAIL`
et `TEST_PASSWORD` ne sont plus requis.
[Environnements GitHub Actions](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments).

Le premier job vérifie le contrat sur le projet ciblé avant de sélectionner
les suites. Le précontrôle de chaque suite valide ensuite le catalogue complet
sans modifier les comptes. Pour chaque job, le fichier de compilation contient
uniquement les comptes du fichier
Patrol ciblé. La cible manuelle `quiz_all_test.dart` reçoit les scénarios de ses
suites importées. Seul le scénario en cours réinitialise son compte.

Après activation, le dispatcher cible `main` chaque soir à 22 h 17 Asia/Seoul
(13 h 17 UTC). Le verrou `supabase-e2e-account` sérialise les
runs ; ne pas exécuter le même scénario localement pendant la CI. Un dispatcher
réussi ne prouve pas le succès du run « E2E (emulator) ».
Le trafic ne garantit pas contractuellement l'absence de pause Supabase.

## Vérification

- `python3 -m unittest discover -s tool/e2e -p 'test_*.py'` vérifie le catalogue,
  l'unicité, la reprise du provisioning sans rotation d'identité et le refus
  lorsque le contrôle hébergé est absent ou négatif.
- `flutter test test/unit/e2e_scenario_accounts_test.dart test/integration/e2e_reset_test.dart` :
  sélection, absence de compte partagé, reset local et rollback.
- Sur une base **jetable**, appliquer le bootstrap et les migrations dans
  l'ordre de [la CI PostgreSQL](../../.github/workflows/pr-validation.yml).
  Les tests de [reset](../../supabase/tests/reset_e2e_account.sql), de
  [liaison de compte](../../supabase/tests/e2e_scenario_accounts.sql) et
  d'[isolation en écriture](../../supabase/tests/e2e_isolation.sql) vérifient
  les permissions, le rollback, les refus et la préservation des autres comptes.
- La CI appelle le reset avec un compte inscrit après 009 et à chaque étape
  de 012 à 022, vérifie le refus et contrôle que ses données sont intactes.
  Après 023 elle vérifie les [références de défi](../../supabase/tests/challenge_list_boundaries.sql),
  les [références de progression](../../supabase/tests/vocabulary_progress_boundaries.sql)
  le [consentement d'amitié](../../supabase/tests/friendship_consent.sql)
  et l'[enregistrement des jours d'étude](../../supabase/tests/study_days.sql).
  Le [test de concurrence](../../supabase/tests/study_day_concurrency.sh)
  vérifie que deux jours reçus dans le désordre se sérialisent sur le profil.
  Une seconde base teste la mise à niveau depuis le 017 historique.
- Base hébergée activée le 5 décembre 2026 ; premier passage Patrol réel vert
  sur `main` (run 47540331468, après relance de deux jobs d'infrastructure).
- `supabase/tests/reset_concurrency.sh`, sur un PostgreSQL jetable dont le nom
  se termine par `_test`, vérifie avec deux connexions qu'une demande d'amitié
  concurrente attend le verrou du reset puis est refusée par l'isolation E2E.

## Diagnostic vocal local

Les routes, liens et enregistreurs des laboratoires STT exigent un build debug
lancé avec `--dart-define=STT_DIAGNOSTICS=true`. Cette option active les WAV,
les transcriptions du corpus et le journal brut dans ce build.
Le récepteur de corpus debug exige la permission système `DUMP` détenue par
`adb shell`, refuse les applications ordinaires, et limite ses fichiers WAV
PCM16 mono 16 kHz de 30 secondes au répertoire externe `files/corpus/` du build.
Les règles Android du build debug excluent des sauvegardes système et des
transferts entre appareils le corpus interne `app_flutter/stt_corpus`, le
journal externe `files/stt_logs` et le corpus de rejeu externe `files/corpus`.
L'extraction manuelle reste disponible via `adb pull` pour les fichiers
externes et via `adb exec-out run-as` pour le corpus interne du build debug.
[Règles Android de sauvegarde et de transfert](https://developer.android.com/identity/data/autobackup).

```bash
pkg=com.vocabkr.vocab_kr.debug
mkdir -p tool/stt_corpus
extract_dir=$(mktemp -d tool/stt_corpus/extraction.XXXXXX)
adb pull "/sdcard/Android/data/$pkg/files/stt_logs" "$extract_dir/"
adb exec-out run-as "$pkg" tar -cf - app_flutter/stt_corpus > "$extract_dir/stt_corpus.tar"
```

Les jobs conservent pendant 7 jours les rapports Android HTML/XML/textuels,
même en cas d’échec. Les identifiants configurés et JWT sont masqués avant
upload ; les APK et fichiers de configuration ne sont pas inclus.
