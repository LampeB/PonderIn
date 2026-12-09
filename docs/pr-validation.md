# Validation des pull requests

Cette spécification définit le sas obligatoire avant une fusion dans `main`.
Les contrôles mécaniques (CI) restent la source de vérité pour ce qui est
déterministe ; les relecteurs agents recherchent les défauts de jugement que
ces contrôles ne peuvent pas exprimer.

**Exception décidée le 28 novembre :** la seule PR nº 2 de rattrapage suit
la [décision d'intégration](decisions/2026-11-28-main-integration-exception.md).
Son cycle 2 est clos après dix passes sans convergence. Les constats importants
connus ont été corrigés et elle a été fusionnée avec la CI, les conversations
résolues et l'approbation du bot de l'époque, retiré depuis. Les PR suivantes
suivent les règles générales ci-dessous.

**Revue avant GitHub, décidée le 1er décembre :** la boucle des relecteurs
se fait dans la session qui prépare la PR, avant GitHub ; GitHub ne vérifie
que la CI. Le statut de convergence, le bot d'approbation et le chemin léger
sont retirés. Voir [Conditions de fusion](#conditions-de-fusion) et la
[décision](decisions/2026-12-01-review-before-github.md).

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

### Relecteurs exigés selon la PR

Décision de Thomas du 9 décembre
([décision](decisions/2026-12-09-review-by-changed-files.md)) : les relecteurs
suivent ce que fait la PR ; pas de relecteur de code s'il n'y a pas de code à
relire. Le script du check `PR / Review report` déduit les profils exigés des
fichiers changés (noms avant et après un renommage), première règle qui
s'applique :

| Fichiers changés | Profils exigés |
| --- | --- |
| `.github/`, `tool/`, `.codex/`, `.agents/`, `.claude/` | Qualité code, Correction/tests, Sécurité/livraison |
| `test/`, `patrol_test/`, `test_data/`, `integration_test/` | Qualité code, Correction/tests |
| `docs/` et tout autre fichier `.md` | Produit/contrat |
| tout autre fichier (code de l'app, données, configuration) | les quatre |

La PR exige l'union des profils de ses fichiers, chacun sur Claude **et** sur
Codex. Sans liste de fichiers, ou si GitHub ne la donne pas en entier, les
quatre sont exigés. Avant la passe 1, la session écrit la liste
(`git diff --name-only origin/main...HEAD`, plus les anciens noms des
fichiers renommés) et lance les profils qu'affiche
`python3 tool/check_review_report.py --required-for <liste>` (lignes du
tableau) ; `--required-for <liste> --short` donne les mêmes profils en noms
courts (`pc,cq,ct,sd`), à passer tels quels au lanceur Codex. Si un commit
ajoute un fichier qui exige un profil de plus, la passe suivante l'inclut, et
les cellules de ce profil dans les passes antérieures portent `n/a` (profil pas
encore exigé), sur les deux moteurs.

Les missions restent ouvertes : chaque profil peut suivre une piste inattendue
et signaler tout défaut concret relevant de sa spécialité. Les points
d'attention issus des analyses sont indicatifs et non exhaustifs. Ils peuvent
évoluer entre deux itérations, sans changer les critères de preuve ou de
sévérité pour obtenir un verdict propre. Les consignes restent identiques
pendant la collecte des verdicts d'une itération.

## Format de verdict

Chaque observation porte obligatoirement **un type unique** : `Bloquant`,
`Important` ou `Suggestion`. Aucun autre libellé (`mineur`, `nit`, `à voir`,
etc.) ne remplace ces types. Elle donne aussi la preuve (fichier et ligne ou
scénario reproductible), le risque et la correction attendue.

- **Bloquant** : défaut à corriger avant fusion.
- **Important** : défaut ou absence de validation à corriger avant fusion.
- **Suggestion** : amélioration non bloquante, conservée pour décision humaine.
- **Aucun constat** : aucun bloquant ni important trouvé.

**Comment classer** (demande de Thomas du 9 décembre, après le relevé des 87
Bloquants et Importants Codex des PR 111 à 114, dont 56 ne méritaient pas de
bloquer) :

- Les PR de ce dépôt sont écrites de bonne foi par les sessions de Thomas : ne
  suppose pas un auteur de PR qui cherche à tromper un contrôle. Un code ou un
  contenu tiers (dépendance, service, donnée reçue) reste à traiter comme non
  fiable.
- **Bloquant** : le changement ne fait pas ce qui a été demandé, casse un
  usage normal de l'app ou d'un outil, perd ou abîme des données, ou expose un
  secret ou une donnée réelle.
- **Important** : un bug réel dans un usage normal, avec un scénario concret
  (qui fait quoi, et ce qui se passe mal) ; une régression ; une doc active,
  modifiée par la PR, qui ferait faire une mauvaise action.
- **Suggestion**, jamais bloquante : un scénario qui suppose de tromper
  volontairement un contrôle (HTML caché, caractères invisibles, réglages ou
  attributs git, course entre processus, workflow réécrit) ; un test manquant
  pour une branche qui marche ; une formulation imprécise sans mauvaise action
  à la clé ; un document que la PR ne modifie pas ; un durcissement
  (permissions minimales, outils de confiance du poste comme git-lfs).
- Avant d'écrire Bloquant ou Important, donner le scénario concret et vérifier
  le fait dans le code. Sans scénario réaliste ou sans vérification, c'est une
  Suggestion.
- Ne pas signaler ce qui figure dans les limites écrites de la PR ou d'une
  décision, ni l'inverse d'une correction demandée par une passe précédente.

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

**Rapport court** (décision du 9 décembre) : un rapport tient en une
quarantaine de lignes. Les Bloquants et Importants gardent le format complet ;
chaque Suggestion tient sur une ligne (emplacement et phrase) ; « Zones
examinées » et « Limites » tiennent sur une ligne chacune ; pas de résumé du
diff ni de rappel de la consigne. C'est le texte que le sous-agent Claude
renvoie à la session, et la consigne de chaque passe Codex le demande.

Les observations de style sans conséquence ne sont pas rapportées : le
formatage et les règles mécaniques appartiennent à la CI.

Le relecteur de qualité du code ne remplace pas le linter : le linter impose
formatage, analyse statique et règles mesurables ; ce relecteur juge la qualité
que ces outils ne peuvent pas inférer du diff.

## Boucle de revue

Une **passe** est atomique : les relecteurs exigés par la PR (voir
[Relecteurs exigés selon la PR](#relecteurs-exigés-selon-la-pr)) examinent
**le même commit** sur les deux moteurs, en parallèle (voir « Revue Codex et
Claude » plus bas) : un verdict par profil exigé et par moteur, soit **huit
verdicts** au plus. Aucun correctif n'est fait avant que tous les
verdicts de la passe soient réunis. L'orchestrateur déduplique les
observations, puis l'auteur traite tous les bloquants et importants de la passe,
quel que soit le moteur qui les a relevés, en une seule modification. La PR
passe ensuite à la passe suivante sur son nouveau commit.

```text
commit de PR
  → verdicts indépendants (profils exigés × Codex et Claude, huit au plus)
  → consolidation de toutes les remontées
  → correction unique de tous les bloquants/importants
  → passe suivante sur le nouveau commit
  (passe propre : aucun code modifié, seconde passe complète sur le même commit ;
   convergence après deux passes propres de suite)
```

Si les verdicts de la passe ne contiennent aucun bloquant ni important, aucun
code n'est modifié et une **seconde passe complète** (de nouveaux verdicts, mêmes profils)
relit le même commit. Les deux moteurs et la seconde passe compensent le
caractère non déterministe de l'analyse par agent.

La convergence est atteinte après **deux passes propres de suite sur le même
commit final**, chacune avec les verdicts de tous les profils exigés : aucun Bloquant ni Important,
ni sur Claude ni sur Codex, dans l'une comme dans l'autre (décision de Thomas
du [8 décembre](decisions/2026-12-08-two-clean-passes.md)). Une première passe
propre ne suffit pas : la passe suivante relit le même commit sans s'appuyer
sur ce verdict. Un Bloquant ou un Important relevé sur le commit final se
corrige par un nouveau commit ; relancer les relecteurs sur le même commit
jusqu'à obtenir deux passes propres est interdit. Tout nouveau commit remet ce compte à zéro : un correctif
local peut avoir un effet de bord hors de sa zone apparente. Le check
`PR / Review report` le vérifie dans le [tableau de revue](#tableau-de-revue).

**Numérotation.** Une passe consomme deux itérations de la PR, dans cet ordre :
la passe `k` (k ≥ 1) attribue l'itération `2k-1` aux rapports Codex et `2k` aux
rapports Claude, avec les mêmes numéros pour tous les profils de la passe. Une passe qui
comporte un constat consomme ses deux itérations. Une passe sans Codex (avant
le 8 décembre, ou depuis, une passe intermédiaire où le lanceur Codex a échoué :
voir « Tableau de revue ») consomme aussi les deux : l'itération `2k-1` reste vide
(« Codex non lancé », `-` dans le tableau) et les rapports Claude portent `2k`.
Une telle passe ne peut plus être l'une des deux dernières avant fusion. Les numéros ne repartent pas à 1 sur un
nouveau commit ; ils continuent dans la PR.

**Un seul cycle par PR** (décision de Thomas du 9 décembre) : chaque relecteur
a au plus **20 itérations**, soit **10 passes**, numérotées `P1` à `P10`. Si
cette limite est atteinte sans deux passes propres de suite, la boucle
s'arrête : la PR est fermée sans fusion, avec un rapport, et Thomas décide de
la suite (par exemple une nouvelle PR, qui repart à `P1`). Aucune PR ne repart
à `P1` : les sessions agissent sur GitHub avec le compte de Thomas, donc rien
dans une PR ne pourrait prouver qu'il a autorisé un nouveau cycle. Le check
`PR / Review report` refuse un second `P1`. Historique : le 28 novembre 2026,
après les vingt passes du premier cycle de la seule PR nº 2 de rattrapage
(ancien plafond), l'utilisateur avait autorisé son cycle 2.
Voir la [décision](decisions/2026-11-28-review-corrections-and-cycles.md).

## Traitement des corrections

L'orchestrateur attribue un identifiant stable à chaque constat consolidé
(par exemple `P1-01`), conserve les références des doublons et leur sévérité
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
fait un commit commun et relance une passe complète (sur les deux moteurs, profils exigés,
relecteurs vierges) sur le nouveau commit.

## Revue Codex et Claude

Décision de Thomas du 30 novembre 2026 (voir la
[décision](decisions/2026-11-30-codex-and-claude-review.md)) : **chaque PR du
protocole général est relue par Codex et par Claude**, et l'orchestrateur
demande explicitement la partie Claude ; elle n'est jamais implicite. Depuis
le 1er décembre et jusqu'au 8 décembre, une session Claude seule pouvait faire
fusionner sur la partie Claude ([décision](decisions/2026-12-01-review-before-github.md)). La PR nº 2 a été fusionnée selon sa décision d'exception.

- **Une passe = les verdicts des profils exigés sur le même SHA, lancés
  ensemble.** Les profils exigés sur Codex et les mêmes profils sur Claude tournent en
  parallèle (le lanceur espace les départs Codex de 5 secondes) ; seule la
  numérotation les ordonne (rapports d'itération `2k-1` pour Codex, `2k`
  pour Claude, voir « Numérotation » plus haut). Les
  instances Claude sont des instances vierges, une par profil exigé, lancées
  sur le modèle **Sonnet** (décision du 9 décembre ; la session qui écrit le
  code garde son modèle), chacune recevant, sans les
  reformuler, les `developer_instructions` du profil lues sur le **commit de
  base** (jamais celui de la PR). Aucun code ne change entre les deux moteurs,
  et les instances de la passe sont distinctes.
- **Prérequis de l'orchestrateur.** La partie Claude exige une session capable de
  lancer des sous-agents Claude (une session Claude Code). Une session Codex
  n'en lance pas : elle confie la partie Claude à une session Claude. Une
  session Claude dans le cloud lance la partie Codex sur le PC de Thomas
  (voir [Codex depuis le PC de Thomas](#codex-depuis-le-pc-de-thomas)). Elle
  n'écrit jamais « Codex non lancé » sans avoir essayé ; si Codex ne peut
  vraiment pas tourner, la PR ne fusionne pas et Thomas décide
  ([décision du 8 décembre](decisions/2026-12-08-two-clean-passes.md)).
  Aucune session ne fabrique un rapport ni ne compte deux fois le même moteur.
- **Dans la session.** Les instances Claude tournent avec les outils de la
  session (sous-agents). Ne pas lancer un processus `claude` séparé depuis un
  shell : son authentification peut différer de celle de la session. La lecture
  seule des instances Claude repose sur la consigne donnée à l'instance ;
  utiliser, quand il existe, un type de sous-agent sans outils d'écriture.
  Codex, lui, relit dans un bac à sable en lecture seule et sans réseau.
- **Consolider avant de corriger.** Attendre tous les verdicts de la passe, dédupliquer, puis
  faire un seul lot de corrections : les deux moteurs relèvent souvent des
  constats complémentaires.
- **Verdict.** Mêmes types que partout : `Bloquant`, `Important`, `Suggestion`.
  Un Bloquant ou un Important, d'un moteur ou de l'autre, empêche la fusion ;
  les Suggestions sont consignées. Un nouveau commit annule les rapports :
  tout repart sur le nouveau SHA.
- **Où consigner le moteur.** Dans le [tableau de revue](#tableau-de-revue)
  de la PR : la ligne donne le profil et le moteur, la colonne `P<k>` le commit
  relu et l'itération (`2k-1` pour Codex, `2k` pour Claude).

### Codex depuis le PC de Thomas

Codex est installé sur le PC Windows de Thomas, pas dans les conteneurs du
cloud. Une session Claude du cloud le lance par une session **Remote Control**
ouverte sur le dossier `E:\Projects`, que Thomas a approuvé une fois pour
toutes le 8 décembre : pas besoin de son accord à chaque passe. Seules des
branches du dépôt sont relues, jamais un fork. Le script de lancement,
[`tool/codex-review.sh`](../tool/codex-review.sh), est versionné : il lit les
profils `.codex/agents/*.toml` sur la pointe de `origin/main` (jamais la
branche relue ; une branche à jour a les mêmes profils que sa base, le script
le vérifie) et les met dans l'invite. Le script lui-même est toujours
pris sur `origin/main`, jamais dans la branche relue. **Codex relit sans
rien lancer** (décision de Thomas du 9 décembre) : bac à sable en lecture
seule (`-s read-only`, sans écriture ni réseau ; Codex écrit lui-même le
rapport avec `-o`), et l'invite interdit de lancer `flutter`, `dart` ou un
test ou script du dépôt. La CI lance `flutter analyze`, `flutter test` et
les tests des outils sur chaque PR, et la fusion exige qu'elle soit verte.
Seule l'invite interdit de lancer le code de la PR : le bac à sable (lecture
seule, sans réseau) borne l'effet d'un manquement sans l'empêcher. Il n'y a
ni SDK Flutter, ni cache pub, ni `pub get` à préparer, et chaque constat se
prouve par la lecture du code. Le script coupe hooks et fsmonitor et vide
tout filtre git configuré sur le PC (git-lfs), pour ses commandes et pour le
git des relecteurs (`GIT_CONFIG_PARAMETERS`, que Codex passe à leurs
commandes ; l'essai témoin le vérifie). Avec git 2.40 ou plus, les attributs
viennent en plus de la pointe de `origin/main` (`GIT_ATTR_SOURCE`). Limite
écrite : un pilote de diff configuré sur le PC (astextplain de Git for
Windows) peut tourner sur un fichier de la PR quand un relecteur lit un diff ;
c'est un outil de Git, que la PR ne choisit pas, borné par le bac à sable. Codex lit aussi une
configuration de projet dans le dossier relu (serveurs, commandes qu'il
lance lui-même hors du bac à sable) : le script refuse la passe si le commit
relu ajoute, change, supprime ou renomme quoi que ce soit sous `.codex/`,
profils compris, quelle que soit la casse du nom (`.CODEX/` arrive dans
`.codex/` sous Windows) : une telle PR attend, et Thomas décide (règle
« Codex ne peut pas tourner »). Si c'est
`main` qui a changé `.codex/` depuis le départ de la branche, le script le dit :
mettre la branche à jour depuis `main`, puis relire la nouvelle tête. Le script
crée ensuite une copie du commit par relecteur (`wt-<nom>-ct`, `-pc`, `-cq`,
`-sd`) : chaque relecteur Codex démarre dans la sienne. Le dossier `wt-<nom>`
ne sert qu'aux contrôles. Le script vérifie, avant chaque relecteur et à la
fin, que chaque copie est propre, sur le commit relu, sans fichier nouveau
sous `.codex/` et, à la fin, sans aucun fichier écrit, même ignoré par git. Si le script s'arrête pendant que
des relecteurs tournent encore, le verrou reste en place : l'enlever une fois
ces relecteurs terminés. Les commandes git du script sur le dossier relu tournent sans hooks
ni fsmonitor, et le script vérifie que son `.git` pointe toujours vers le
clone principal. Une seule passe Codex tourne à la fois sur le PC (verrou
`E:\tmp\review\.codex-review.lock`, partagé par tous les fils). Le bac à
sable protège l'écriture et coupe le réseau, pas la lecture des fichiers de
Thomas ni ses processus. Le modèle et l'effort sont ceux de la configuration
Codex du PC, pas ceux écrits dans les profils. Le
script demande à Codex de traiter le dossier relu comme non fiable
(`projects.<dossier>.trust_level`), de ne pas lire son `AGENTS.md`
(`project_doc_max_bytes=0`) ni son catalogue de skills
(`skills.include_instructions=false`) : l'invite renvoie à `AGENTS.md` de
`origin/main`, que le relecteur lit avec `git show`. Un essai témoin, dans
un dossier jetable, vérifie ces réglages sur le PC quand la version de Codex
change : un `AGENTS.md` et un `SKILL.md` marqués ne sont pas lus, et une
commande du relecteur voit `GIT_CONFIG_PARAMETERS`,
ne peut pas écrire hors du dossier et n'a pas de réseau. Pour `.codex/`, la
garantie reste le refus du script. Une passe prend environ 5 à 7 minutes,
le temps de lecture des relecteurs. Pour chaque
passe :

1. dans `E:\Projects\PonderIn`,
   `git fetch origin <branche> +refs/heads/main:refs/remotes/origin/main` ;
2. créer un dossier neuf pour cette passe, `wt-<nom>` valant
   `wt-pr<numéro>-p<passe>` :
   `git -c core.hooksPath=NUL -c filter.lfs.smudge= -c filter.lfs.clean= -c filter.lfs.process= -c filter.lfs.required=false worktree add --detach E:/tmp/review/wt-<nom> <SHA>`
   (vider aussi chaque autre filtre que liste
   `git config --get-regexp '^filter\.'`, aujourd'hui git-lfs seul. Le
   script crée lui-même les copies par relecteur de la même façon). `<SHA>` est l'identifiant
   complet du commit (40 caractères) : le script refuse un préfixe ;
3. écrire la consigne de la passe dans `E:\tmp\review\wt-<nom>-out\consigne.txt`
   (contexte du lot, commit relu, numéro de passe, résultats attendus des
   contrôles de la CI), en partant de la consigne d'une passe précédente ;
4. depuis `E:\Projects\PonderIn`, lancer la version de `origin/main` :
   `MSYS_NO_PATHCONV=1 git show origin/main:tool/codex-review.sh | bash -s -- wt-<nom> <SHA> [profils]`,
   où `[profils]` donne les profils exigés en noms courts séparés par des
   virgules (`pc` Produit/contrat, `cq` Qualité code, `ct` Correction/tests,
   `sd` Sécurité/livraison) ; sans lui, les quatre.
   Seule exception, l'amorçage : la PR qui apporte le lanceur, tant qu'il
   n'est pas sur `main`, prend celui du commit relu
   (`MSYS_NO_PATHCONV=1 git show <SHA>:tool/codex-review.sh | bash -s -- wt-<nom> <SHA>`), comme le dit la
   [décision du 8 décembre](decisions/2026-12-08-two-clean-passes.md).
   Les profils de la passe tournent ensemble, toujours (5 à 7 minutes en tout) et écrivent
   leurs rapports dans `E:\tmp\review\wt-<nom>-out\<profil>.md`. Le script
   refuse de démarrer si le dossier relu n'est pas neuf (fichiers ignorés
   par git compris) ou si le dossier de
   sortie contient autre chose que `consigne.txt`, et sort en erreur
   si un profil manque, si le dossier relu n'est pas propre ou pas sur
   `<SHA>`, si Codex échoue, si un rapport n'a
   pas exactement une ligne `Verdict final : PROPRE` ou `Verdict final : BLOQUÉ`,
   ou si un dossier relu a changé : **une passe
   dont le script ne sort pas à 0 ne compte pas** comme passe propre, et se
   relance en entier (étape 6), jamais profil par profil. Mais **un Bloquant
   ou un Important d'un rapport rendu reste acquis**, même si le script a
   échoué : il se corrige par un nouveau commit, comme dans une passe
   comptée. On ne relance sur le même commit qu'une exécution qui n'a rendu
   aucun Bloquant ni Important ;
5. la session Remote Control renvoie le code de sortie du script, le SHA
   qu'il affiche (comparé à l'en-tête de la colonne) et, pour
   chaque profil, le décompte `X,Y,Z`, le verdict et le texte de chaque
   Bloquant et Important, rien d'autre (pas les Suggestions ni le reste des
   rapports, qui restent sur le PC). Elle ne modifie ni ne pousse rien ;
   Les relecteurs n'arrêtent aucun processus et ne lancent rien du dépôt :
   le bac à sable protège les fichiers, pas les processus de Thomas ;
6. une passe relancée (script en échec) repart d'un dossier et d'un dossier
   de sortie neufs, nommés `wt-pr<numéro>-p<passe>-r<k>`. Après la fusion ou la fermeture de la PR, retirer ses dossiers
   avec `git worktree remove E:/tmp/review/wt-<nom>` (et `-ct`, `-pc`,
   `-cq`, `-sd`), puis `git worktree prune`.

Les relecteurs Codex ne lancent rien sur ce PC : la CI fait les contrôles du
catalogue et les tests.

## Conditions de fusion

La convergence des agents ne remplace jamais les garde-fous mécaniques. La
fusion exige, sur le commit final :

1. deux passes propres de suite sur ce commit, chacune avec les verdicts de
   tous les profils exigés, sur Claude et Codex, écrites dans le tableau de
   revue de la PR ;
2. toutes les validations CI obligatoires vertes, sur une branche à jour ;
3. les conversations de PR résolues.

La protection de `main` exige les checks CI, une branche à jour, des commits
signés et des conversations résolues ; elle interdit le force-push et la
suppression. Aucune approbation n'est requise. Depuis le
[5 décembre](decisions/2026-12-05-review-table-gate.md), le check
`PR / Review report` lit le [tableau de revue](#tableau-de-revue) de la PR. Il fait
partie des checks obligatoires de `main` (constaté le 8 décembre), et la
session vérifie aussi qu'il est vert avant d'activer l'auto-merge. La session qui prépare la PR
n'ouvre la PR pour fusion (ou n'active l'auto-merge) qu'une fois la boucle
convergée sur le commit final. Tout nouveau commit relance la boucle : la
session désactive l'auto-merge avant de pousser un commit, mise à jour depuis
`main` comprise, et ne le réactive qu'après convergence sur la nouvelle tête.

### Compte rendu dans la PR

Le corps de la PR contient, en clair :

- le commit relu (SHA complet) et sa base ;
- le [tableau de revue](#tableau-de-revue), qui donne pour chaque profil et
  chaque moteur le décompte de chaque passe ;
- les constats Bloquants et Importants des passes précédentes et leur
  correction, puis les Suggestions conservées pour décision humaine.

### Tableau de revue

Décision de Thomas du 5 décembre ([décision](decisions/2026-12-05-review-table-gate.md)) :
aucune PR ne part sans ce tableau renseigné et autorisant la fusion.

```text
| Relecteur | P1 (37b8e504c1d0e2f3a4b5c6d7e8f9a0b1c2d3e4f5) | P2 (d9cc2271a2b3c4d5e6f7a8b9c0d1e2f3a4b5c6d7) | P3 (d9cc2271a2b3c4d5e6f7a8b9c0d1e2f3a4b5c6d7) |
|---|---|---|---|
| Produit/contrat (Claude) | 1,2,0 | 0,0,1 | 0,0,0 |
| Qualité code (Claude) | 0,1,1 | 0,0,0 | 0,0,2 |
| Correction/tests (Claude) | 0,1,3 | 0,0,0 | 0,0,0 |
| Sécurité/livraison (Claude) | 0,0,1 | 0,0,0 | 0,0,0 |
| Produit/contrat (Codex) | - | 0,0,0 | 0,0,0 |
| Qualité code (Codex) | - | 0,0,0 | 0,0,0 |
| Correction/tests (Codex) | - | 0,0,0 | 0,0,0 |
| Sécurité/livraison (Codex) | - | 0,0,0 | 0,0,0 |
```

- **Une ligne par profil et par moteur**, nommée « Profil (Moteur) » :
  `Produit/contrat`, `Qualité code`, `Correction/tests`, `Sécurité/livraison`,
  suivis de `(Claude)` ou `(Codex)`. Les lignes des profils exigés par la PR
  sont toujours présentes, sur les deux moteurs ; une ligne d'un profil non
  exigé est permise et vérifiée comme les autres.
- **Une colonne par passe**, titrée `P<n> (<commit>)` avec le SHA complet (40
  caractères) du commit relu, comparé exactement à la tête : un préfixe est
  refusé. Les passes se suivent à partir de `P1`, dix au plus ; un second
  `P1` (nouveau cycle) est refusé.
- **`n/a`** marque un profil pas encore exigé à cette passe (un commit
  suivant a ajouté un fichier qui l'exige), sur n'importe quelle ligne, jamais
  dans les deux dernières passes ; il ne compte pas dans la règle « lignes
  Codex toutes renseignées ou toutes à `-` ».
- **Une cellule `X,Y,Z` par rapport** : X Bloquants, Y Importants, Z commentaires
  non bloquants (Suggestions), en clair ou en gras équilibré (`**0,0,0**` ou
  `__0,0,0__`) ; tout autre marquage est refusé. `-` marque une passe où Codex n'a pas
  tourné : avant le 8 décembre, ou depuis, une passe intermédiaire où le
  lanceur a échoué ou n'a pas pu démarrer (la PR dit pourquoi, et donne en
  texte les Bloquants et Importants des rapports rendus, qui restent
  acquis) : les lignes Codex d'une colonne sont toutes renseignées ou
  toutes à `-`. Le script ne connaît pas les dates : il accepte `-` sur toute
  passe sauf les deux dernières, et les verdicts des passes
  intermédiaires restent de la responsabilité de la session. Les lignes Claude sont toujours renseignées.
- **Fusion possible** seulement si les deux dernières colonnes sont deux passes
  de suite (`P<n>` puis `P<n+1>`), portent toutes deux le SHA
  de la tête de la PR et ne contiennent que des cellules `0,0,Z`, Codex compris
  (pas de `-`), et si aucune passe antérieure sur ce même SHA ne
  porte de Bloquant ou d'Important : un constat sur la tête se corrige par un
  nouveau commit, pas en relançant les relecteurs
  ([décision du 8 décembre](decisions/2026-12-08-two-clean-passes.md)).
- La colonne `P<k>` regroupe les itérations `2k-1` (lignes Codex) et `2k`
  (lignes Claude) de la [numérotation](#boucle-de-revue).
- **Le tableau ouvre la description.** Avant lui, seules des lignes vides
  (espaces et tabulations seulement) et des commentaires HTML seuls sur leur
  ligne (`<!-- … -->`, comme celui d'attribution, en retrait de 0 à 3 espaces
  au plus : GitHub les lit encore comme un commentaire, alors qu'à 4 espaces
  ils deviennent un bloc de code, refusé) sont permis ; la ligne
  « _Requested by …_ » et tout autre texte viennent après le tableau ; chaque ligne du tableau commence par `|` en
  première colonne, sans HTML ni commentaire, et une ligne vide ou la fin de
  la description le suit. Le
  script ne cherche pas à interpréter le Markdown ou le HTML : tout ce qui
  précède le tableau et pourrait le cacher (titre, texte, bloc de code,
  liste, citation, `<details>`, commentaire sur plusieurs lignes…) le fait
  refuser. Après lui, tout est permis, sauf une autre ligne qui contient
  « Relecteur » et `|` (un second tableau, même en citation, en code ou en
  HTML) : elle fait refuser la description.

Le check `PR / Review report` ([`review-report.yml`](../.github/workflows/review-report.yml),
script [`tool/check_review_report.py`](../tool/check_review_report.py)) le
vérifie à chaque ouverture, push et modification de la description. « Re-run »
relit l'ancienne description : après avoir corrigé le tableau, modifier la
description suffit à relancer le check, sauf si la PR est en conflit avec
`main` : GitHub ne le lance alors pas. Il tourne sur `pull_request` ; le script
et ses tests viennent de la tête de `main`, mais les étapes du workflow
viennent de la PR ([décision](decisions/2026-12-05-review-table-pull-request.md)).
Une PR peut donc modifier ce workflow ou ajouter un job du même nom, d'où la
relecture de tout changement sous `.github/workflows/`. Il vérifie que le compte rendu existe, est à
jour et autorise la fusion ; il ne prouve pas que les agents ont tourné. Il
ne remplace ni la CI, ni les conversations résolues.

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
- l'écran des outils de test absent d'une build produit : une sonde Dart
  compilée en mode produit sans drapeau, avec `TEST_TOOLS` et un autre
  serveur, puis avec le relais staging ([outils de test](test-tools.md)) ;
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
  cloud/quota sur une base PostgreSQL jetable ;
- quand la PR touche `supabase/`, `lib/data/` ou l'outillage de la pile, la
  couche B4 : la vraie pile Supabase locale (CLI 3.2.0 épinglée par SHA-256)
  avec toutes les migrations et fonctions Edge, et ses parcours de compte,
  buckets, fonctions et règles REST, listes des buckets et des fonctions
  vérifiées à l'exécution (voir [docs/tests/README.md](tests/README.md)).
Le contrôle sur base PostgreSQL jetable applique aussi les migrations de production de sécurité.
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
jamais eux-mêmes une fusion : les checks obligatoires de GitHub restent le
seul verrou mécanique.

Copilot n'est pas une dépendance du sas. Son éventuelle activation future
nécessitera une licence éligible et les réglages décrits dans la
[configuration officielle](https://docs.github.com/en/copilot/how-tos/copilot-on-github/set-up-copilot/configure-code-review).

## Références

- [État actuel](../PROJECT_STATUS.md)
- [Tests et stratégie](../TESTS.md)
- [Documentation et commits](runbooks/documentation-et-commits.md)
- [Décision de convergence](decisions/2026-11-22-pr-validation-convergence.md)
- [Revue avant GitHub](decisions/2026-12-01-review-before-github.md)
- [Tableau de revue vérifié par la CI](decisions/2026-12-05-review-table-gate.md)
- [Check du tableau de revue sur `pull_request`](decisions/2026-12-05-review-table-pull-request.md)
- [Deux passes propres de suite sur 8, vérifiées par le script](decisions/2026-12-08-two-clean-passes.md)
- [Revue allégée : relecteurs selon les fichiers de la PR, rapports courts, Claude sur Sonnet](decisions/2026-12-09-review-by-changed-files.md)
- [Relectures ouvertes, corrections et cycles](decisions/2026-11-28-review-corrections-and-cycles.md)
- [Lot de correction de la revue d'intégration du 27 novembre](archive/reviews/2026-11-27-integration.md)
