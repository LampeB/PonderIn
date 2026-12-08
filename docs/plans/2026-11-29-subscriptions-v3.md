# Plan de réalisation de Ponderin V3 abonnements

**Établi le 29 novembre 2026.** V3 ajoute les niveaux d'abonnement à la V2 ;
la livraison attend un [candidat V2 vérifié](2026-11-29-accounts-ai-v2.md).
Aucune offre ni paiement n'est activé par ce plan. La
[roadmap](../release-roadmap.md) et la
[décision des phases](../decisions/2026-11-28-offline-v1-and-release-phases.md)
fixent l'ordre des versions. V3 produit ne désigne pas la DA également nommée V3.

## Périmètre et décisions commerciales

Le retour des abonnements est décidé ; **noms, niveaux, prix, devises,
périodicités et plafonds restent à décider**. Les valeurs actuelles
free/student/premium et les anciens tickets de packs ne sont pas une décision
sur les offres futures. Les offres étudiantes, essais, promotions, packs et
canaux supplémentaires ne sont inclus que s'ils sont explicitement retenus.

Le vocabulaire et la progression V1/V2 sont conservés. Le sort des données
au-dessus d'un nouveau quota et l'accès hors ligne après expiration doivent
être définis avant d'appliquer une restriction. Aucun downgrade ne justifie
une suppression implicite. Le social ne rejoint pas V3 par l'ajout d'un paiement.

## Point de départ et frontières de confiance

PurchaseService et ses canaux natifs existent déjà, avec association SDK à la
session et sérialisation d'opérations. Le plan demande de les réutiliser et de
corriger les lacunes confirmées, plutôt que dupliquer l'accès aux Stores.

M06 concerne la reprise CustomerInfo après panne ; M08 le contournement des
quotas par import. M01 concerne des droits serveur auto-attribuables : sa
**correction unique appartient à V2-04**, avant toute consommation, et V3-03 en
vérifie la non-régression. Aucun écran paywall ni état premium local ne remplace
une autorisation serveur pour une opération protégée. Voir le
[tri d'audit](../audits/2026-11-28-release-triage.md).

La chaîne de confirmation Store/RevenueCat→serveur→client doit être spécifiée :
sources, priorité des attributions administrateur, version/expiration du cache,
événements et réconciliation. Le détail se décide en V3-03 ; le plan ne choisit
pas silencieusement une politique de grâce ou de transfert d'achat.

## Décisions avant implémentation

| Sujet | Décision à obtenir | Lot porteur |
| --- | --- | --- |
| Offres | Noms, prix, périodes, devises, fonctions, plafonds et éventuels essais/promotions | V3-02 |
| Droits | Source autorisée, priorité des grants, état inconnu, expiration/cache et fonctionnement hors ligne | V3-02, V3-03 |
| Données après restriction | Consultation/édition des données au-dessus du quota sans perte silencieuse | V3-02 puis V3-06/V3-09 |
| Compte Store/app | Règle de restauration, association et éventuel transfert entre comptes | V3-11 |
| Plateformes | Stores réellement visés, comptes développeur, IDs et environnement de test | V3-02, V3-08 |
| Coût à l'ouverture commerciale | Coûts observés, limites et budget global approuvés | V3-10 |
| Diffusion | Licence du code propre encore ouverte, notices, données et conditions réellement applicables | V3-14, avant diffusion |

Les exigences des plateformes et conditions fournisseurs devront être
vérifiées depuis leurs sources officielles au moment du lot ; ce plan ne
présente pas un ancien comportement Store comme une règle actuelle. Les
[20 EUR du budget mono-testeur](../runbooks/provider-budget.md) ne sont ni un
prix ni un budget de production automatiquement adopté.

## Ordre de réalisation

| Étape | Lots | Résultat attendu |
| --- | --- | --- |
| 1. Décider et définir les droits | V3-02, V3-03 | Matrice d'offres et chaîne de confiance |
| 2. Préparer configuration et identité | V3-08, V3-11 | Produits sandbox et association app/Store |
| 3. Relier client et serveur | V3-04, V3-05 | Achats/restauration et événements vérifiés |
| 4. Appliquer règles et transitions | V3-06, V3-07, V3-09, V3-10 | Quotas uniformes, UX, changement de niveau et coût maîtrisé |
| 5. Vérifier | V3-12 puis V3-13 | CI et recette sandbox physique |
| 6. Clore après V2 | V3-14 après V2-19 | Candidat documenté et préparation commerciale vérifiée |

Le cadrage et les tests de règles peuvent être préparés avant la sortie V2 ;
l'activation commerciale attend les preuves du candidat et les actions
autorisées. Aucun abonnement de production n'est créé ou acheté ici.

## Organisation et validation

Documentation dans le vault Obsidian à la racine du dépôt, Markdown versionné
dans Git ; tickets dans le tableau existant
[Notion VocabApp — Tasks](https://app.notion.com/p/f2af1e16ae5e41468d600fd8a98fa0b9) ;
code, PR et CI dans GitHub. Aucun ticket GitHub n'est créé.

Les fiches V2-01 et V3-01 déjà existantes sont conservées comme pilotages.
Leurs lots détaillés sont ajoutés sans recréer ces pilotages ni changer en
masse les anciens tickets. Priority High/Medium/Low exprime la priorité du
travail ; la criticité et la priorité d'audit restent séparées.

Tous les lots de ces phases futures sont initialement **OnHold** : ce n'est
ni un constat d'échec ni du travail démarré. Le cadrage peut être préparé avant
la fin de la phase précédente ; la livraison attend son jalon. Les dépendances
techniques ci-dessous n'exigent pas de finir toute une épopée avant chaque
sous-lot. Les décisions matérielles restent à obtenir avant le lot concerné ;
aucune offre, conservation de données ou capacité facultative n'est décidée
implicitement par ce plan.

Chaque lot met à jour son contrat et PROJECT_STATUS au même commit que le code.
Les PR suivent le [protocole normal](../pr-validation.md) : quatre relecteurs
indépendants aux missions ouvertes, lancés avec Claude et avec Codex (huit
verdicts par passe) avant corrections, deux passes consécutives sans Bloquant
ni Important sur la même tête, plafond de 10 passes par cycle selon le protocole. L'exception de rattrapage est close.

Les preuves identifient SHA, environnement, commande/scénario et résultat.
Mocks et CI ne prouvent pas les parcours physiques, SMTP ou Store. Préparer les
services n'autorise ni publication ni paiement réel. Les vérifications de
diffusion du [runbook de distribution](../runbooks/whisper-gpl-distribution.md)
s'appliquent avant diffusion externe du livrable concerné.

## Pilotage et fiches

Le [pilotage V3-01](https://app.notion.com/4277700fd0fb810ebb82efeb0e607aa3) est réutilisé.
**13 sous-lots créés dans Notion**, soit 14 fiches avec ce pilotage,
tous en attente à cette étape. Les critères et dépendances ont été vérifiés
après enregistrement. Aucun lot applicatif n'est déclaré livré.

| Lot | Priorité de travail | Prérequis techniques | Condition particulière |
| --- | --- | --- | --- |
| [V3-02 — Décider les offres et les règles d’abonnement](https://app.notion.com/p/4277700fd0fb81b79f89f64920bde00e?pvs=204) | High | Aucun lot technique | — |
| [V3-03 — Spécifier la source de vérité des droits et les attributions serveur](https://app.notion.com/p/4277700fd0fb819fbf06fd5efdf7f7c6?pvs=204) | High | V3-02, V2-04 | — |
| [V3-04 — Fiabiliser l’association RevenueCat et la reprise des droits](https://app.notion.com/p/4277700fd0fb8143b545fab6bd1f6acd?pvs=204) | High | V3-03, V3-11 | — |
| [V3-05 — Raccorder la confirmation serveur des achats et révocations](https://app.notion.com/p/4277700fd0fb81fdba9ce913b1c7d672?pvs=204) | High | V3-03 | — |
| [V3-06 — Appliquer les quotas commerciaux sur tous les chemins](https://app.notion.com/p/4277700fd0fb818da0fce53ca134dbe6?pvs=204) | High | V3-02, V3-03, V3-05 | — |
| [V3-07 — Construire les écrans d’offre et gérer les états d’achat](https://app.notion.com/p/4277700fd0fb8112b9fbfbef5b2a3a7d?pvs=204) | High | V3-02, V3-04 | — |
| [V3-08 — Préparer produits Store et environnements de test](https://app.notion.com/p/4277700fd0fb8108b9d3dfc866e68634?pvs=204) | High | V3-02, V3-03 | — |
| [V3-09 — Gérer changements de niveau et fin de droits sans perte](https://app.notion.com/p/4277700fd0fb81788e21f468ad8878fb?pvs=204) | High | V3-04, V3-05, V3-06 | — |
| [V3-10 — Relier offres, consommation IA et budget d’exploitation](https://app.notion.com/p/4277700fd0fb81f6b4dff7674aba6e1c?pvs=204) | High | V2-10, V3-03, V3-06 | — |
| [V3-11 — Sécuriser le lien entre compte applicatif et compte d’achat](https://app.notion.com/p/4277700fd0fb813e910ad2a120997559?pvs=204) | High | V2-06, V3-03 | — |
| [V3-12 — Couvrir les droits et achats dans la CI](https://app.notion.com/p/4277700fd0fb81eb9527fc400357ce84?pvs=204) | High | V3-04, V3-05, V3-06, V3-07, V3-09, V3-10 | — |
| [V3-13 — Recetter les achats et restaurations en sandbox sur appareil](https://app.notion.com/p/4277700fd0fb816a8dc6d7843e3750b5?pvs=204) | High | V3-08, V3-12 | — |
| [V3-14 — Clore la préparation commerciale et documentaire de V3](https://app.notion.com/p/4277700fd0fb81dbad96c6fc2686aea9?pvs=204) | High | V2-19, V3-13 | — |

### V3-02 Décider les offres et les règles d’abonnement

**Type :** Décision. **Catégorie Notion :** Design. **Priorité de travail :** High.

**Prérequis :** aucun lot technique.

Définir les niveaux d’abonnement sans transformer les anciennes valeurs du code en décision commerciale.

- [ ] Faire décider noms/niveaux, prix/devises/périodicités, fonctions incluses et quotas ; free/student/premium actuels sont un état historique.
- [ ] Décider le sort des données déjà créées après baisse de niveau, expiration, remboursement et dépassement ; pas de suppression implicite.
- [ ] Définir accès hors ligne, état de droit inconnu, grâce, annulation, essais/promotions et offres étudiantes uniquement si retenus.
- [ ] Décider plateformes/canaux de vente et relation compte d’application/compte Store ; ne pas supposer un domaine ou compte marchand existant.
- [ ] Conserver les limites techniques de coût indépendantes des offres et ne réintroduire aucun plafond commercial dans l’artefact V1.

**Validation :** Matrice offre×capacité×état avec cas concrets et décisions utilisateur consignées avant configuration Store.

**Tickets historiques liés :** [Packs payants historiques, non décidés pour V3](https://app.notion.com/3937700fd0fb8178840cd217d3faed6e). Leur statut n'est pas modifié par ce plan.

### V3-03 Spécifier la source de vérité des droits et les attributions serveur

**Type :** Architecture et sécurité. **Catégorie Notion :** Backend & Sync. **Priorité de travail :** High.

**Prérequis :** V3-02, V2-04. **Retours conservés :** M01 (Important / P1).

Faire reposer les droits payants sur une chaîne de confiance définie plutôt que sur un booléen éditable par le client.

- [ ] Réutiliser le correctif M01 de V2-04 et vérifier sa non-régression avant toute lecture des droits.
- [ ] Définir les sources autorisées Store/RevenueCat et les éventuelles attributions administrateur, leur priorité, durée et révocation.
- [ ] Définir états actif/expiré/inconnu/en attente selon les décisions ; cache, version et durée hors ligne sont explicites.
- [ ] Les API coûteuses et protégées vérifient côté serveur les droits pertinents, indépendamment de l’affichage client.
- [ ] Documenter contrat d’identité, événements, audit minimal et migration des anciens champs ; aucune attribution légitime supprimée sans règle.

**Validation :** Tests ACL/RLS et matrice de droits sur données réelles de test ; vérification de migrations/upgrades, pas uniquement de modèles Dart.

Ce lot ne recode pas M01 : la correction est portée par V2-04 même si l’ouverture commerciale attend V3.

### V3-04 Fiabiliser l’association RevenueCat et la reprise des droits

**Type :** Correction et implémentation. **Catégorie Notion :** Monetization. **Priorité de travail :** High.

**Prérequis :** V3-03, V3-11. **Retours conservés :** M06 (Important / P1).

Rendre achat, restauration et rafraîchissement cohérents avec la session et les erreurs réseau.

- [ ] Corriger M06 : relecture CustomerInfo échouée reprise dans la même session après retour réseau ou action, sans boucle ni droits périmés persistants.
- [ ] Retenir les signaux distincts reçus pendant une opération/relecture et absorber seulement les vrais échos.
- [ ] Sérialiser association/achat/restauration ; vérifier compte SDK et jeton de session avant publication.
- [ ] Gérer états inconnus selon V3-02/V3-03 ; ne pas transformer un échec de lecture en preuve de droit actif.
- [ ] Réutiliser le service existant et ses tests de canaux natifs ; ne pas créer une seconde source concurrente de droits.

**Validation :** Vrais canaux SDK simulés : callbacks distincts, échec/réussite, réseau, A/B/A, retour tardif et reprise ; sandbox confirme l’intégration native.

### V3-05 Raccorder la confirmation serveur des achats et révocations

**Type :** Implémentation serveur. **Catégorie Notion :** Backend & Sync. **Priorité de travail :** High.

**Prérequis :** V3-03.

Appliquer les changements de droits depuis une source fournisseur vérifiée et rejouable.

- [ ] Choisir l’adaptateur de confirmation selon V3-03, en réutilisant les services de validation fournis plutôt que réimplémenter inutilement les Stores.
- [ ] Vérifier authentification/signature/origine des événements selon le mécanisme retenu ; aucun événement client arbitraire ne donne accès.
- [ ] Gérer idempotence, événements en double/hors ordre, délais, renouvellement, expiration et révocation.
- [ ] Définir rapprochement après événement manqué et observation sans reçus/tokens privés dans les logs.
- [ ] Associer l’événement au bon compte avec la règle V3-11 ; environnement sandbox séparé de production.

**Validation :** Tests serveur avec événements factices autorisés/refusés, replay/ordre/perte et panne ; essais sandbox de bout en bout avant activation commerciale.

### V3-06 Appliquer les quotas commerciaux sur tous les chemins

**Type :** Correction et implémentation. **Catégorie Notion :** Backend & Sync. **Priorité de travail :** High.

**Prérequis :** V3-02, V3-03, V3-05. **Retours conservés :** M08 (Important / P1).

Fermer les contournements de quotas sans altérer les données acquises.

- [ ] Une même décision de quota couvre création, import fichier, import par lien si disponible, suggestions IA et autres chemins conservés.
- [ ] Contrôler atomiquement les limites distantes sous concurrence ; les restrictions client servent à l’UX, pas de frontière de sécurité.
- [ ] Traiter M08 avec tests d’import contournant le quota et coexistence origin=user/starter/import.
- [ ] Définir comportement hors ligne et rapprochement après dépassement selon V3-02 ; aucune liste ni progression effacée arbitrairement.
- [ ] Distinguer quotas d’offre des bornes de validation et du budget global fournisseur ; absence de droit n’ouvre pas de contournement.

**Validation :** Tests repository/SQLite et serveur concurrent : seuil-1/seuil/seuil+1, imports multi-chemins, reprise/annulation et changement de niveau.

### V3-07 Construire les écrans d’offre et gérer les états d’achat

**Type :** Expérience et implémentation. **Catégorie Notion :** UI. **Priorité de travail :** High.

**Prérequis :** V3-02, V3-04.

Présenter les offres réellement disponibles et les résultats d’achat sans fausse promesse.

- [ ] Utiliser prix/devise/périodicité des offres Store réelles ; aucun prix inventé ni offre indisponible affichée comme achetable.
- [ ] Gérer achat en attente, annulé, échoué, actif, expiré/inconnu et restauration selon la matrice décidée.
- [ ] Prévoir gestion de l’abonnement, retour depuis la page d’achat et continuité des données locales.
- [ ] Localiser les libellés, accessibilité, thèmes et grandes polices ; expliquer clairement quota technique versus offre commerciale.
- [ ] Ne pas ajouter de packs payants ni d’offre étudiante parce qu’un ancien ticket ou enum les mentionne.

**Validation :** Tests widgets/routes sur offres et états SDK contrôlés ; recette sandbox avec prix réels de test et navigation d’annulation.

### V3-08 Préparer produits Store et environnements de test

**Type :** Configuration. **Catégorie Notion :** Monetization. **Priorité de travail :** High.

**Prérequis :** V3-02, V3-03.

Préparer la configuration des produits et comptes de test correspondant aux offres décidées.

- [ ] Inventorier comptes développeur, identifiants app, produits et entitlement mappings réellement disponibles ; signaler ceux qui nécessitent le propriétaire.
- [ ] Configurer un environnement sandbox avec IDs vérifiés ; séparer secrets/clefs serveur des clés publiques SDK.
- [ ] Vérifier les exigences actuelles des plateformes et les variantes d’offre retenues depuis leurs sources officielles lors du lot.
- [ ] Documenter Android cible et iOS uniquement si inclus et validé ; aucun produit fantôme commun aux deux Stores.
- [ ] Préparer les réglages pour revue avant activation ; aucune soumission/publication ni changement tarifaire réel par ce plan.

**Validation :** Validation configuration/mapping et récupération des offres en sandbox sur l’artefact choisi, sans achat réel.

### V3-09 Gérer changements de niveau et fin de droits sans perte

**Type :** Implémentation. **Catégorie Notion :** Monetization. **Priorité de travail :** High.

**Prérequis :** V3-04, V3-05, V3-06.

Appliquer les transitions d’abonnement tout en préservant vocabulaire et progression.

- [ ] Implémenter upgrade/downgrade, annulation, expiration, remboursement et grâce selon les cas réellement choisis et supportés.
- [ ] Les événements hors ordre ou tardifs ne rétablissent pas un ancien droit révoqué.
- [ ] Traiter le contenu et les listes au-dessus du nouveau quota selon la décision ; aucune perte silencieuse de données.
- [ ] Reconnexion/hors ligne montrent un état fidèle à la politique de cache et de droits inconnus.
- [ ] Les opérations en cours respectent le droit validé au moment requis sans changer de compte en cours de traitement.

**Validation :** Tests de machine d’état + événements serveur et scénarios sandbox de transitions ; vérifier conservation réelle des données SQLite.

### V3-10 Relier offres, consommation IA et budget d’exploitation

**Type :** Exploitation. **Catégorie Notion :** Backend & Sync. **Priorité de travail :** High.

**Prérequis :** V2-10, V3-03, V3-06.

Faire évoluer les limites avec les offres sans confondre abonnement et budget illimité.

- [ ] Associer les capacités facturables aux offres décidées et aux limites techniques serveur de manière vérifiable.
- [ ] Conserver quota indisponible = pas d’appel, contrôle de concurrence, cache et coupure indépendante des droits payants.
- [ ] Recalculer coûts réels mono/multi-utilisateur et marge avant ouverture commerciale ; les 20 EUR de test ne deviennent pas un engagement de production.
- [ ] Définir alertes, restriction, interruption et communication aux utilisateurs si le budget global est atteint.
- [ ] Éviter les doubles débits sur retries, restauration d’achat et événements dupliqués ; mesurer sans journaliser les contenus privés.

**Validation :** SQL/Deno concurrence/idempotence, simulations de saturation et rapprochement consommation/coûts ; valider les nouveaux seuils seulement après décision.

### V3-11 Sécuriser le lien entre compte applicatif et compte d’achat

**Type :** Identité et restauration. **Catégorie Notion :** Backend & Sync. **Priorité de travail :** High.

**Prérequis :** V2-06, V3-03.

Empêcher une restauration ou un changement de compte d’attribuer les achats à la mauvaise personne.

- [ ] Faire décider les règles de transfert/association entre compte d’application et compte Store avant implémentation.
- [ ] Tester achats existants, nouvelle installation, compte A/B/A et restauration sous autre compte ; pas de fusion silencieuse.
- [ ] Vérifier l’identité utilisée par SDK et serveur sur chaque opération et réponse tardive.
- [ ] Préserver la progression locale V1/V2 lors de la restauration ou du refus de transfert.
- [ ] Documenter la récupération opérateur sans exposer reçu, jeton ni clé privilégiée au client.

**Validation :** Tests session/repository/serveur et scénarios sandbox multi-comptes ; aucun achat réel nécessaire.

### V3-12 Couvrir les droits et achats dans la CI

**Type :** Tests et sécurité. **Catégorie Notion :** Testing. **Priorité de travail :** High.

**Prérequis :** V3-04, V3-05, V3-06, V3-07, V3-09, V3-10.

Construire des preuves reproductibles des règles commerciales et de leur sécurité.

- [ ] Exécuter tests hôte/canaux natifs, PostgreSQL ACL/RLS, transports/Edge et builds sans secrets embarqués.
- [ ] Couvrir M01/M06/M08, événements non fiables, droits inconnus, quotas concurrents et association compte Store/app.
- [ ] Garder des tests déterministes sans faux mode premium ni skip remplaçant les assertions réelles.
- [ ] Isoler fixtures/test credentials et conserver les checks de licences, dépendances et sécurité des workflows.
- [ ] Définir clairement ce que les mocks prouvent et ce que la recette sandbox/appareil doit vérifier.

**Validation :** CI liée au commit et artefact ; suites SQL réelles et tests natifs contrôlés, avec provenance des checks.

### V3-13 Recetter les achats et restaurations en sandbox sur appareil

**Type :** Recette physique. **Catégorie Notion :** Testing. **Priorité de travail :** High.

**Prérequis :** V3-08, V3-12.

Valider le chemin Store réel sur un candidat identifié sans déclencher de paiement réel.

- [ ] Tester souscription, annulation, attente, restauration après réinstallation et association des comptes en sandbox.
- [ ] Exercer réseau interrompu, app fermée, reprise, expiration/révocation et changements de niveau supportés.
- [ ] Vérifier prix affichés, mapping produits/droits, quotas et conservation de progression sur appareil.
- [ ] Conserver le noyau local conforme à la politique hors ligne et les erreurs compréhensibles.
- [ ] Consigner compte de test anonymisé, Store/environnement, appareil, OS, SHA/artefact et limites ; ne pas déclarer iOS testé s’il ne l’est pas.

**Validation :** Matrice physique sandbox et rapprochement état Store/serveur/client ; ni mock SDK ni build CI seul ne remplace cette recette.

### V3-14 Clore la préparation commerciale et documentaire de V3

**Type :** Jalon. **Catégorie Notion :** Testing. **Priorité de travail :** High.

**Prérequis :** V2-19, V3-13.

Préparer une V3 commercialisable sans confondre préparation et publication.

- [ ] Décisions d’offre et tous les lots retenus validés ; aucun Important/Bloquant applicable laissé ouvert sur la tête finale.
- [ ] Mettre à jour contrats, PROJECT_STATUS, guides, politique de données et procédures de support/retour arrière.
- [ ] Vérifier exigences actuelles des Stores, conditions de vente/confidentialité et obligations applicables lors de la diffusion, avec sources officielles et revue appropriée.
- [ ] Vérifier licence du code propre encore à décider, inventaire de dépendances, modèles/notices et frontière Whisper si ce moteur est présent.
- [ ] Rassembler recette sandbox, CI, quatre revues et artefacts, avec coûts et monitoring opérationnels.
- [ ] Publication externe, activation commerciale et paiements réels restent des actions distinctes à autoriser ; aucune exécutée par ce plan.

**Validation :** Checklist de préparation liée aux décisions, preuves et SHA ; protocole normal de PR, aucune exception d’intégration réutilisée.

## Sources actives

- [État réellement livré](../../PROJECT_STATUS.md) et [roadmap](../release-roadmap.md).
- [Plan V1](2026-11-29-offline-v1.md) et [tri d'audit](../audits/2026-11-28-release-triage.md).
- [Synchronisation et sessions](../synchronization.md).
- [Architecture et limites audio/IA](../stt-improvement-plan.md).
- [Budget fournisseur](../runbooks/provider-budget.md), [environnement E2E](../runbooks/e2e-account.md).
- [Frontière de licence et diffusion](../runbooks/whisper-gpl-distribution.md).
