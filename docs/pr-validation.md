# Validation des pull requests

Cette spécification définit le sas obligatoire avant une fusion dans `main`.
Les contrôles mécaniques (CI) restent la source de vérité pour ce qui est
déterministe ; les relecteurs agents recherchent les défauts de jugement que
ces contrôles ne peuvent pas exprimer.

**Exception décidée le 28 novembre :** la seule PR nº 2 de rattrapage suit
la [décision d'intégration](decisions/2026-11-28-main-integration-exception.md).
Son cycle 2 est clos après dix passes sans convergence. Les constats importants
connus sont corrigés ; CI, conversations résolues, approbation et protection
restent exigées. Les futures PR suivent les règles générales ci-dessous.

**Chemin léger décidé le 29 novembre :** une PR dont chaque fichier est de la
documentation hors gouvernance ou une suppression pure sous `lib/`, `test/` ou
`test_data/` demande une seule relecture propre ; voir [Chemin léger](#chemin-léger) et la
[décision](decisions/2026-11-29-light-review-path.md).

## Les quatre relecteurs

Chaque relecteur est lancé sur le diff entre la branche de la PR et `main`.
Il est en lecture seule, repart sans le contexte de l'auteur et rend un rapport
structuré. Il ne modifie jamais la branche.

| Relecteur | Mission | Cherche en particulier |
| --- | --- | --- |
| Produit, contrat et expérience | Vérifier que le changement respecte les décisions, spécifications et état du projet applicables, et qu'il reste cohérent pour l'apprenant. | Contrat produit ou technique contredit, documentation manquante ou devenue factuellement fausse, décision non autorisée, localisation, accessibilité, petits écrans, thèmes, parcours visible et cohérence pédagogique des seeds. |
| Qualité du code, architecture et performance | Relire le code lui-même comme un mainteneur senior, indépendamment des tests. | Duplication d'une capacité existante, mauvaise frontière de couches, API ou abstraction inutile, cycle de vie Flutter incorrect, rebuilds ou I/O évitables, synchronisation coûteuse, dette de lisibilité ou de maintenabilité. |
| Correction et tests | Relire le comportement Flutter/Dart et les tests comme un propriétaire du code. | Régression, cas limite, effet de bord, erreur de persistance/synchronisation, test manquant ou fragile. |
| Sécurité et livraison | Examiner les frontières externes et le chemin de livraison. | Secret, permissions ou workflow CI dangereux, dépendance à risque, artefact généré versionné, régression de configuration ou de build. |

Un relecteur dont la spécialité n'est pas touchée le signale explicitement ;
il vérifie tout de même que le diff ne franchit pas une frontière relevant de
sa mission.

Les missions restent ouvertes : chaque profil peut suivre une piste inattendue
et signaler tout défaut concret relevant de sa spécialité. Les points
d'attention issus des analyses sont indicatifs et non exhaustifs. Ils peuvent
évoluer entre deux itérations, sans changer les critères de preuve ou de
sévérité pour obtenir un verdict propre. Les consignes restent identiques
pendant la collecte des quatre verdicts d'une itération.

## Format de verdict

Chaque observation porte obligatoirement **un type unique** : `Bloquant`,
`Important` ou `Suggestion`. Aucun autre libellé (`mineur`, `nit`, `à voir`,
etc.) ne remplace ces types. Elle donne aussi la preuve (fichier et ligne ou
scénario reproductible), le risque et la correction attendue.

- **Bloquant** : défaut à corriger avant fusion.
- **Important** : défaut ou absence de validation à corriger avant fusion.
- **Suggestion** : amélioration non bloquante, conservée pour décision humaine.
- **Aucun constat** : aucun bloquant ni important trouvé.

Chaque rapport utilise ce format, même lorsqu'il n'a aucun constat :

```text
Relecteur : <profil>
Commit analysé : <SHA>

- Type : Bloquant | Important | Suggestion
  Emplacement : <fichier:ligne ou scénario>
  Preuve et risque : <constat vérifiable>
  Correction attendue : <action précise>

Zones examinées : <principales zones réellement lues ou exercées>
Limites : <hypothèses ou validations non vérifiées>

Verdict final : BLOQUÉ | PROPRE
```

`BLOQUÉ` est obligatoire dès qu'au moins un **Bloquant** ou **Important** est
présent. `PROPRE` signifie strictement qu'il n'y a ni Bloquant ni Important ;
il peut contenir des Suggestions. L'orchestrateur conserve les types à
l'identique lors de la consolidation et ne peut pas rétrograder un Bloquant ou
un Important sans décision humaine documentée.

Les observations de style sans conséquence ne sont pas rapportées : le
formatage et les règles mécaniques appartiennent à la CI.

Le relecteur de qualité du code ne remplace pas le linter : le linter impose
formatage, analyse statique et règles mesurables ; ce relecteur juge la qualité
que ces outils ne peuvent pas inférer du diff.

## Boucle de revue

Une **passe** est atomique : les quatre relecteurs examinent **le même commit**,
une fois sur Codex et une fois sur Claude, lancés en parallèle (voir
« Revue Codex et Claude » plus bas), soit **huit verdicts**. Aucun correctif n'est
fait avant que les huit verdicts soient réunis. L'orchestrateur déduplique les
observations, puis l'auteur traite tous les bloquants et importants de la passe,
quel que soit le moteur qui les a relevés, en une seule modification. La PR
passe ensuite à la passe suivante sur son nouveau commit.

```text
commit de PR
  → huit verdicts indépendants (quatre profils × Codex et Claude)
  → consolidation de toutes les remontées
  → correction unique de tous les bloquants/importants
  → passe suivante sur le nouveau commit
```

Si les huit verdicts ne contiennent aucun bloquant ni important, aucun code
n'est modifié et la convergence est atteinte. La lecture du second moteur tient
lieu de seconde lecture indépendante du même commit : elle compense le caractère
non déterministe de l'analyse par agent, sans relire deux fois avec le même
moteur.

La convergence est atteinte seulement lorsque chacun des quatre relecteurs a
obtenu, sur le même commit final, un verdict propre sur Codex **et** un sur
Claude. Tout nouveau commit remet ces compteurs à zéro pour les quatre
relecteurs : un correctif local peut avoir un effet de bord hors de sa zone
apparente.

**Numérotation.** Une passe consomme deux itérations du cycle, dans cet ordre :
la passe `k` (k ≥ 1) attribue l'itération `2k-1` aux rapports Codex et `2k` aux
rapports Claude, avec les mêmes numéros pour les quatre profils. Une passe qui
comporte un constat consomme ses deux itérations. Les numéros ne repartent pas
à 1 sur un nouveau commit ; ils continuent dans le cycle.

Chaque relecteur a au plus **20 itérations par cycle explicitement numéroté**,
soit **10 passes** (10 commits relus). Si cette limite est atteinte sans convergence, la boucle s'arrête sans fusion
automatique et produit un rapport pour décision humaine. Seule une décision
utilisateur peut ouvrir un nouveau cycle ; les anciens rapports et compteurs
restent visibles. Une paire de verdicts propres appartient au même cycle et
au même SHA. Aucun verdict d'un cycle antérieur ne remplit le nouveau compteur.

Le 28 novembre 2026, après les vingt passes du premier cycle, l'utilisateur
autorise le **cycle 2, passes 1 à 20**, avec les règles de correction ci-dessous.
Cela correspond aux relectures cumulées 21 à 40, sans réécrire le premier
cycle ni autoriser automatiquement un troisième. Voir la
[décision](decisions/2026-11-28-review-corrections-and-cycles.md).

## Traitement des corrections

L'orchestrateur attribue un identifiant stable à chaque constat consolidé
(par exemple `C2-P1-01`), conserve les références des doublons et leur sévérité
maximale, puis répartit les fichiers entre agents de correction. Le profil
[pr_finding_corrector](../.codex/agents/pr-finding-corrector.toml) et le skill
de validation encadrent ce travail. Aucun correcteur ne remplace une revue
indépendante.

Le correcteur doit identifier la cause et l'invariant attendu, chercher les
capacités existantes, puis examiner les cas voisins et les consommateurs
partagés concernés par la même cause. Cette investigation reste proportionnée
au risque : elle n'autorise ni nouveau choix produit ni réécriture étrangère
au lot. Une correction de traduction partagée doit vérifier les autres
langues utilisatrices ; un défaut de notation orale conduit à examiner les
règles présentant la même ambiguïté, plutôt qu'un seul exemple.

La validation démontre le cas remonté et les effets pertinents du changement,
avec des scénarios voisins ou négatifs lorsque le risque les justifie. Les
tests doivent atteindre les vrais chemins, données et sémantiques concernés :
identifiants réellement en conflit, catalogue effectivement généré, route
active, ou distinction entre ACK natif et fin de lecture. Le nombre de tests
ou la couverture globale seuls ne prouvent pas la correction.

Le registre conserve les identifiants, la cause, les cas voisins examinés et
leur traitement, les fichiers/commit corrigés, les commandes réellement
exécutées, leurs résultats et les limites restantes. Les agents ne déclarent
pas un constat résolu sur la seule description de leur modification. Après
réunion des retours des correcteurs et contrôles nécessaires, l'orchestrateur
fait un commit commun et relance une passe complète (Codex et Claude, relecteurs
vierges) sur le nouveau commit.

## Revue Codex et Claude

Décision de Thomas du 30 novembre 2026 (voir la
[décision](decisions/2026-11-30-codex-and-claude-review.md)) : **chaque PR du
protocole général est relue à la fois par Codex et par Claude**, et
l'orchestrateur demande explicitement la partie Claude ; elle n'est jamais
implicite. La voie d'exception de la PR nº 2 reste régie par sa décision.

- **Une passe = huit verdicts en parallèle sur le même SHA.** Les quatre profils
  sur Codex (rapports d'itération `2k-1`), puis les quatre mêmes profils sur
  Claude (rapports d'itération `2k`), voir « Numérotation » plus haut. Les
  instances Claude sont quatre instances vierges, chacune recevant, sans les
  reformuler, les `developer_instructions` du profil lues sur le **commit de
  base** (jamais celui de la PR). Aucun code ne change entre les deux moteurs,
  et les huit instances sont distinctes.
- **Prérequis de l'orchestrateur.** La partie Claude exige une session capable de
  lancer des sous-agents Claude (une session Claude Code). Une session Codex
  n'en lance pas : elle ne peut pas obtenir seule les huit verdicts. Dans ce
  cas, elle confie la partie Claude à une session Claude, ou laisse le statut
  `pending` ; elle ne fabrique jamais un rapport et ne compte pas deux fois
  Codex comme un verdict Claude.
- **Dans la session.** Les instances Claude tournent avec les outils de la
  session (sous-agents). Ne pas lancer un processus `claude` séparé depuis un
  shell : son authentification peut différer de celle de la session. La lecture
  seule repose sur la consigne donnée à l'instance, comme pour les profils
  Codex ; utiliser, quand il existe, un type de sous-agent sans outils
  d'écriture.
- **Consolider avant de corriger.** Attendre les huit verdicts, dédupliquer, puis
  faire un seul lot de corrections : les deux moteurs relèvent souvent des
  constats complémentaires.
- **Verdict.** Mêmes types que partout : `Bloquant`, `Important`, `Suggestion`.
  Un Bloquant ou un Important, d'un moteur ou de l'autre, empêche la fusion ;
  les Suggestions sont consignées. Un nouveau commit annule les huit rapports :
  tout repart sur le nouveau SHA.
- **Où consigner le moteur.** Le JSON de preuve n'accepte aucun champ `engine`
  (le bot refuse tout champ inconnu). Le moteur se consigne dans l'`instance_id`,
  préfixé `codex/` ou `claude/`, et sur la première ligne de `report_text`
  (`[codex]` ou `[claude]`). Ces deux champs sont dans le JSON : le condensat
  `reviews-v2:` attesté par le propriétaire les couvre. Exemple, pour la
  première passe (`k = 1`) du profil `pr_code_quality_reviewer` :

  ```json
  [
    {"cycle": 1, "iteration": 1, "instance_id": "codex/pr42/ab12cd34e/iter1/pr_code_quality_reviewer",
     "verdict": "PROPRE", "bloquant": 0, "important": 0, "report_text": "[codex]\n..."},
    {"cycle": 1, "iteration": 2, "instance_id": "claude/pr42/ab12cd34e/iter2/pr_code_quality_reviewer",
     "verdict": "PROPRE", "bloquant": 0, "important": 0, "report_text": "[claude]\n..."}
  ]
  ```
- **Statut.** `PR / Independent agent reviews` reste `pending` pendant les
  revues et les corrections ; il ne passe à `success` qu'une fois les huit
  verdicts propres sur le SHA de tête courant.

Limite connue : le bot vérifie huit rapports de quatre profils sur deux
itérations consécutives, pas le moteur qui les a produits. Que les rapports
`2k` viennent bien de Claude est tenu par l'orchestrateur et n'est pas appliqué
mécaniquement ; l'imposer dans `tool/approve_validated_pr.py` (et ses tests)
est une décision distincte, à suivre. Les instances Claude n'utilisent pas le
modèle indiqué dans le profil Codex.

## Conditions de fusion

La convergence des agents ne remplace jamais les garde-fous mécaniques. La
fusion exige, sur le commit final :

1. pour chacun des quatre relecteurs, un verdict propre sur Codex et un sur
   Claude, sur le même commit (voir « Revue Codex et Claude »), ou, pour une PR
   éligible au [chemin léger](#chemin-léger), un verdict propre du relecteur
   unique attesté `light-v1:` ;
2. toutes les validations CI obligatoires vertes ;
3. les conversations de PR résolues ;
4. une approbation GitHub admissible exigée par la protection de branche.

Décision utilisateur du 27 novembre 2026 : un bot GitHub Actions peut fournir
l'approbation formelle après les quatre profils indépendants et la CI. Il ne
fait pas de nouvelle analyse de code et ne prétend pas être Copilot. Le compte
utilisé n'est actuellement pas éligible à la revue Copilot ; aucune licence
n'est achetée et aucune approbation Copilot n'est simulée. Le bot vérifie le
SHA, la preuve de convergence attestée par le propriétaire et les huit checks
CI avant de publier une review `APPROVED`. Les approbations périmées sont
annulées au push ; le bot ne fusionne pas et ne modifie pas le code.

L'orchestrateur publie le statut requis `PR / Independent agent reviews` sur
le SHA de tête courant. Il reste `pending` pendant les revues/corrections et
ne passe à `success` qu'après les huit verdicts propres (quatre profils sur
Codex et sur Claude) sur ce même SHA, ou après le verdict propre du relecteur
unique pour une PR éligible au chemin léger. Les compteurs et rapports sont
consignés dans la PR.
Tout nouveau SHA repart en attente. Ce statut s'ajoute aux huit checks CI :
une CI verte et une approbation externe seules ne satisfont pas la convergence.

### Preuve vérifiée par le bot

Pour la seule exception d'intégration, utiliser un unique commentaire
`<!-- ponderin-integration-exception ... -->`, sans commentaire de convergence.
Son JSON contient exactement `head_sha`, `base_sha`, `decision`
(`2026-11-28-main-integration-exception`), `known_findings_commit`
(`46ec64202a4e88fda9f21c63167db7cf1232bdcf`), `known_findings_resolved`
(`true`), `review_cycle` (2), `completed_passes` (10) et `clean_rounds` (0).
Le statut requis conserve son nom GitHub mais son attestation distincte est
`integration-v1:` suivi du même SHA-256 canonique que ci-dessous. Le succès
atteste l'exception autorisée, jamais deux revues propres. Le bot exige la
PR nº 2, l'identifiant de dépôt 1126028257, sa base d'origine exacte et
l'ascendance du commit de corrections, puis les mêmes huit checks réels et
contrôles de propriétaire/SHA. Cette voie ne s'étend à aucune autre PR ou base.

Pour le protocole général, le corps de PR contient un commentaire HTML commençant par
`<!-- ponderin-review-evidence` et terminé par `-->`. Son objet JSON possède
exactement `head_sha`, `base_sha`, `review_cycle` et `reviewers`. `review_cycle`
est un entier strictement positif, identifiant le cycle explicitement autorisé.
L'objet `reviewers` associe les quatre
noms de profils `.codex/agents/` à deux rapports : `iteration` (1–20),
`cycle` (égal à `review_cycle`), `instance_id`, `verdict` (`PROPRE`),
`bloquant` (0), `important` (0), et
éventuellement `report_text`. Les deux itérations sont consécutives et communes
aux quatre profils dans le même cycle ; les huit identifiants d'instances sont
distincts. Les anciennes preuves sans cycle sont refusées ; l'identité du cycle
fait partie de l'attestation du propriétaire.

Le propriétaire atteste cette preuve avec le statut de convergence dont la
description est `reviews-v2:` suivi du SHA-256 du JSON canonique (clés triées,
séparateurs `,`/`:`, `ensure_ascii=True`, encodage UTF-8). Le bot refuse une
preuve altérée, un statut d'un autre auteur, une CI périmée ou issue d'une
autre application, un fork, un brouillon ou une nouvelle tête/base. Il relie
les sept checks de PR au workflow `.github/workflows/pr-validation.yml`, à
l'événement `pull_request`, au numéro de la PR et aux SHA exacts de tête et de
base. Le check `test` doit provenir d'un `push` sur la même tête dans
`.github/workflows/test.yml`. Le bot vérifie aussi que chaque check provient
de la suite associée à l'exécution GitHub Actions correspondante. Le titre
de l'exécution PR conserve les valeurs de l'événement d'origine, même si
GitHub affiche ensuite les références courantes dans `pull_requests`.

Dans `test.yml`, le nom requis `test` est réservé à l'événement `push`.
Une exécution manuelle publie `Manual / test` : son résultat ne remplace pas
celui du push pour la protection de branche ou l'approbation, même si elle
est plus récente et porte sur le même SHA. Les vérifications de provenance
du bot restent obligatoires.

Le workflow manuel [d'approbation](../.github/workflows/approve-validated-pr.yml)
s'exécute sur `main` à la demande du propriétaire et charge le script de ce
même commit.

### Chemin léger

Une PR est éligible lorsque **chaque** fichier de sa liste GitHub est :

- de la documentation : `README.md`, `PROJECT_STATUS.md` ou `TESTS.md` à la
  racine, ou un fichier sous `docs/`. Ajout, modification ou renommage sous
  `docs/` : seulement `.md`, `.png`, `.jpg`, `.jpeg`, `.gif` ou `.webp` ; les
  autres formats (HTML, SVG, scripts) seulement en suppression. Un renommage
  doit partir et arriver dans ce périmètre ;
- ou une suppression pure (`removed`) sous `lib/`, `test/` ou `test_data/`.
  `patrol_test/` en est exclu : ses suites sont câblées par `tool/e2e/` sans
  vérification en PR. Sont aussi exclus les tests de la barrière de validité des contenus seedés (`test/seed/`,
  `test/unit/grammar/`, `test/integration/seed_starter_lists_test.dart`, voir le
  skill seed-content), `test/fixtures/` et `test/helpers/`.

Sont toujours exclus, y compris en suppression et sans tenir compte de la
casse : `docs/decisions/`, `docs/runbooks/` et `docs/nightly-e2e.md`
(procédures de secrets et de déploiement), ce document, tout chemin non ASCII, tout fichier dont le nom commence par `agents`, `claude` ou `gemini`
(instructions d'agents) à n'importe quel niveau, `CODEOWNERS`, `CNAME` et tout
chemin dont un segment commence par `_` ou `.`.

Tout autre fichier rend la PR inéligible : elle suit alors la boucle générale.
Le bot recalcule ce périmètre à partir de `/pulls/{n}/files`, exige que la
liste soit complète (`changed_files`) et que la tête de PR n'ait pas bougé
pendant la lecture ; la PR ne déclare pas son éligibilité.

Un relecteur indépendant, lancé sur le commit final, rend un rapport au format
habituel : `pr_product_contract_reviewer` si la PR ne contient que de la
documentation, `pr_correctness_tests_reviewer` dès qu'elle supprime un fichier
sous `lib/`, `test/` ou `test_data/`. Dans ce second cas, il
vérifie aussi la documentation modifiée et confirme, pour chaque test supprimé,
que le comportement couvert a disparu ou reste couvert ailleurs. Dans les deux
cas, le relecteur rend un Important si un document que les profils ou les skills
citent comme référence (liste non exhaustive : `PROJECT_STATUS.md`,
`README.md`, `docs/README.md`, `docs/tests/writing-tests.md`,
`docs/seed-content-authoring.md`, `docs/content-roadmap.md`) change une règle
au lieu de mettre à jour un fait. Le garde de documentation de la CI ne relit
que les Markdown modifiés : le relecteur cherche donc dans tout le dépôt
(`git grep`), gouvernance comprise, les liens et chemins cités qui visent
chaque fichier supprimé ou renommé, et rend un Important s'il en reste. Une
référence dans un document exclu du chemin léger se corrige d'abord par une
PR au sas général. Le corps de PR
contient alors un unique commentaire `<!-- ponderin-light-review ... -->`, sans
autre preuve. Son JSON contient exactement `head_sha`, `base_sha` et
`reviewer`, ce dernier avec `profile` (le profil imposé ci-dessus ; le bot
refuse tout autre profil pour cette liste de fichiers), `instance_id`,
`verdict` (`PROPRE`), `bloquant` (0), `important` (0) et éventuellement
`report_text`. Le propriétaire publie le statut
requis avec la description `light-v1:` suivie du même SHA-256 canonique.

Les huit checks CI, les conversations résolues, les contrôles de propriétaire,
de SHA et de provenance restent identiques. Un constat Bloquant ou Important
est corrigé, puis une nouvelle relecture vierge est lancée sur le nouveau
commit. Le plafond de vingt relectures par cycle et l'arrêt pour décision
humaine s'appliquent ; chaque relecture non propre est citée dans le corps de
PR, hors du commentaire de preuve ; le bot ne vérifie pas ce plafond, qui
repose sur l'attestation du propriétaire. Le relecteur lit `AGENTS.md`,
`PROJECT_STATUS.md` et les documents de référence dans leur version de base
(`origin/main`), et rend un Important pour toute modification d'instructions
sur les secrets, les fichiers d'environnement, les identifiants ou le build
de release, quel que soit le fichier.

### Première activation

Avant la première fusion, le workflow permanent et son script revu sont absents
de `main`. Ce workflow exige `refs/heads/main` et charge le script de son propre
commit ; le lancer depuis l'intégration ne satisfait pas ce garde. Pour ce premier
passage uniquement, utiliser le chemin du
[workflow E2E existant](../.github/workflows/e2e.yml), déjà enregistré dans
GitHub Actions, sur une branche d'exploitation temporaire. Les étapes ci-dessous
bornent cette exception au commit d'exploitation explicitement vérifié.

1. Créer `ops/bootstrap-pr-approval` depuis le SHA exact de `main` attesté dans
   la preuve. Ce commit d'exploitation contient uniquement le script
   `tool/approve_validated_pr.py` revu et le remplacement temporaire de
   `.github/workflows/e2e.yml` par le workflow d'approbation revu adapté à cette
   référence. Vérifier le parent, le diff des deux fichiers et le SHA complet
   avant de publier cette branche.
2. Sur cette branche, activer uniquement `workflow_dispatch` avec `pull_number`,
   `expected_head` et `expected_ops_sha`. Reprendre les permissions limitées du
   workflow d'approbation. Restreindre le job à
   `refs/heads/ops/bootstrap-pr-approval`, au propriétaire en tant qu'acteur et
   acteur déclencheur, et à `github.sha == inputs.expected_ops_sha`. Vérifier le
   ref d'exploitation dans le job et charger le script au `github.sha` de ce job
   avec `persist-credentials: false`. Vérifier le SHA du checkout avant de lancer
   le script.
3. Une fois la convergence réelle attestée et la CI verte, le propriétaire
   vérifie que la branche publiée pointe vers le SHA d'exploitation revu et
   déclenche `e2e.yml` avec la branche et les trois valeurs exactes. La preuve,
   le statut de convergence et la CI font l'objet des mêmes contrôles que dans
   le workflow permanent. Après confirmation de l'approbation sur la tête de
   PR attendue, supprimer la branche temporaire.

## Garde-fous exécutables

Le hook local appelle `tool/check-pr-policy.ps1 -Staged`. Pour vérifier une
branche avant publication, utiliser :

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tool/check-pr-policy.ps1 -BaseRef origin/main
```

La CI `Pull request validation` est exécutée sur chaque PR vers `main`. Elle
exige :

- le formatage des seuls fichiers Dart internes modifiés, afin de durcir le
  dépôt progressivement sans reformater du code hors sujet ;
- la politique documentaire et l'interdiction des artefacts générés ou de la
  configuration privée, y compris les chemins accentués et les chemins avec
  retour à la ligne. Le fichier de déploiement local `supabase/.env.deploy`
  est interdit dans l'index et dans les diffs de PR. La CI vérifie aussi que
  Git lance le hook après son installation sous Ubuntu ;
- `flutter analyze`, les tests hôte et le seuil de couverture ;
- les diagnostics STT testés en debug avec et sans opt-in et une sonde Dart
  compilée en mode produit avec l'opt-in actif pour vérifier le refus ;
- une revue des dépendances, un scan de secrets et `actionlint` ;
- un audit `zizmor` de tous les workflows, avec actions épinglées par SHA ;
- une compilation Android intégrant le moteur natif Whisper épinglé et la
  résolution du manifeste Profile, dont le libellé est défini par défaut ;
  le contrôle des manifests fusionnés Debug/Profile confirme que seul
  `app_links` traite les URI personnalisées, avec le schéma existant préservé ;
- cinq scénarios JVM du vrai pont TTS Android, avec SDK/canal contrôlés :
  refus d'arrêt, absence de confirmation, relance, événements périmés,
  initialisation et propriétaire/moteur. Le lanceur
  [test-device-speech.ps1](../tool/test-device-speech.ps1) réutilise le
  compilateur de la distribution Gradle épinglée après le build Android ;
- une compilation debug pour le simulateur iOS sur macOS, sans signature, sans
  secrets de projet et sans publication de binaire ;
  l'Info.plist compilé confirme la même propriété exclusive des liens ;
- un contrôle de la frontière de licence Whisper et des tests des fonctions
  cloud/quota sur une base PostgreSQL jetable.
Ce dernier contrôle applique aussi les migrations de production de sécurité.
Il vérifie que `vocab-audio` reste fermé aux clients entre 007 et 012, puis
exerce les lectures publiques, la confidentialité et l'immuabilité des clips
malgré une règle Storage permissive préexistante. Les tests des outils admin
vérifient le refus de HTTP et des redirections avec des clés factices. Le
prévol Patrol et le reset exigent le contrat `study-catalog-v5`, disponible
après 029 : jours d'étude et identité catalogue des purges de 022/023,
protections Storage effectives, preuve d'upload et gardes d'upgrade 012/015
sont requis ensemble, avec consentement vrai pour les amis et RLS/politiques
effectives de l'historique privé.
Les suites SQL vérifient les vrais refus de reset avec données conservées
à 009 et de 012 à 022, l'acceptation historique v1 après 023, puis le contrat v2
après 025 sur les chemins neuf et historiques 012/015/017
et le refus quand un garde d'isolation, de suppression, de référence privée ou
d'écriture est désactivé. Après 027, le prévol et le reset restent refusés si
le nom de politique SELECT Storage est conservé mais sa commande, ses rôles ou son
prédicat changent. La sonde historique reproduit
le faux positif v2 avant cette réparation. Les reçus seed sont privés ; les
tests vérifient objets historiques non prouvés, version physique modifiée et
reprise après upload sans ACK, sans fournisseur réel. Les tests d'isolation
reproduisent aussi un v3 qui accepte `consent_verified IS NOT NULL` alors que
les lectures exposent une liste et une variante non consenties. Après 028,
les politiques SELECT/ALL du contenu sont vérifiées exactement et une
permissive supplémentaire fait refuser le prévol/reset avec données conservées.
Les triggers requis sont contrôlés aussi sur WHEN, UPDATE OF et arguments.
Le provisionnement audio prouve la version courante même sous service_role,
avec caches privés utilisables, versions archivées et erreurs avant paiement.
Les tests d'isolation E2E couvrent les écritures de relations et de progression
par le rôle authentifié. Les réservations 026 vérifient aussi les ACL,
namespaces, expiration, jetons périmés et une contention
réelle à deux connexions pour le catalogue audio. La
[sonde de bail seed](../supabase/tests/seed_audio_lease_concurrency.py), exécutée
dans `PR / Provider boundaries` après les migrations 026 à 028, maintient la
première transaction ouverte et observe la seconde dans `pg_blocking_pids` avant d'autoriser le
commit. La seconde doit alors recevoir une réservation vide. La sonde refuse
une base dont le nom ne finit pas par `_test`.
Deux connexions PostgreSQL vérifient qu'une
demande d'amitié concurrente attend la fin du reset, puis est refusée.
Une autre course réelle fait attendre le jour 25 derrière le jour 26 sous
verrou de profil, puis vérifie la même série et le même record que dans
l'ordre inverse. Les répétitions d'un jour n'augmentent pas les compteurs.
Elles vérifient aussi les droits effectifs de `review_events` dès 012, les
purges physiques et leurs rejeux concurrents, ainsi qu'une mise à niveau
depuis l'ancienne migration 017 contenant déjà un journal et des données.
Les relations d'amitié n'autorisent les listes réservées aux amis qu'après
un consentement authentifié du destinataire ; les anciens liens non prouvés
restent affichés mais exigent une nouvelle demande acceptée pour cet accès.

Le garde de chemins vérifie chaque commit introduit depuis la base de la PR,
en plus du diff final. Une capture ajoutée puis retirée reste interdite dans
l'historique, y compris dans une fusion. Le contrôle de l'index avant commit
reste actif ; les anciens objets GitHub purgés et explicitement acceptés par
l'utilisateur ne font pas partie des nouveaux commits à contrôler.

La version Flutter de ce check est figée à **3.44.9**, celle qui correspond à
la version validée du projet. Toute montée de SDK est une modification séparée
qui doit rendre la suite verte avant de devenir la nouvelle référence CI.

Le projet iOS utilise CocoaPods seul tant que des plugins nécessaires ne
gèrent pas Swift Package Manager. Le `ios/Podfile` est versionné et les
configurations Debug, Profile et Release de Runner chargent chacune les
réglages CocoaPods correspondants. Le build Flutter installe les pods avant
de lancer Xcode.

Le check du simulateur utilise le runner `macos-15-intel`. Runner et ses pods
excluent ARM64 pour le seul SDK `iphonesimulator`, car la caméra dépend de
GoogleMLKit BarcodeScanning 6.0. Sur un checkout neuf, Flutter 3.44.9 génère
ses réglages avant l'installation des pods et ne peut pas encore détecter
cette contrainte. Le SDK iPhone conserve sa configuration d'architecture.
[Podspec GoogleMLKit 6.0.0](https://github.com/CocoaPods/Specs/blob/master/Specs/b/e/b/GoogleMLKit/6.0.0/GoogleMLKit.podspec.json).

La revue de dépendances exige que le **Dependency Graph** soit activé dans les
réglages GitHub du dépôt. Tant que cette activation distante n'est pas faite,
le check échoue volontairement plutôt que de donner une validation trompeuse.
L'activation du graphe et des alertes Dependabot a été effectuée le 26 novembre
2026 via l'API GitHub ; la comparaison de dépendances est alors devenue
accessible. Le résultat du check reste à revérifier sur chaque commit final.

Les profils des quatre relecteurs sont versionnés dans `.codex/agents/` et le
skill d'orchestration dans `.agents/skills/pr-validation/`. Ils n'accordent
jamais eux-mêmes une fusion : l'approbation GitHub admissible, la convergence
publiée et les checks obligatoires restent le verrou effectif.

Copilot n'est pas une dépendance du sas. Son éventuelle activation future
nécessitera une licence éligible et les réglages décrits dans la
[configuration officielle](https://docs.github.com/en/copilot/how-tos/copilot-on-github/set-up-copilot/configure-code-review).

## Références

- [État actuel](../PROJECT_STATUS.md)
- [Tests et stratégie](../TESTS.md)
- [Documentation et commits](runbooks/documentation-et-commits.md)
- [Décision de convergence](decisions/2026-11-22-pr-validation-convergence.md)
- [Relectures ouvertes, corrections et cycles](decisions/2026-11-28-review-corrections-and-cycles.md)
- [Lot de correction de la revue d'intégration du 27 novembre](archive/reviews/2026-11-27-integration.md)
