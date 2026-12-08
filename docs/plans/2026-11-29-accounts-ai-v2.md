# Plan de réalisation de Ponderin V2 comptes et IA

**Établi le 29 novembre 2026.** V2 ajoute les comptes et l'IA au socle local
V1. Ce plan prépare leur retour ; aucune fonction n'est réactivée par sa
rédaction. Le périmètre découle de la [roadmap](../release-roadmap.md) et de la
[décision des phases](../decisions/2026-11-28-offline-v1-and-release-phases.md).
La livraison attend le candidat [V1 vérifié](2026-11-29-offline-v1.md).

## Périmètre et continuité avec V1

Le noyau local, les listes et la progression FSRS sont conservés. La forme du
mode sans compte, l'association au compte et la politique de panne Auth sont
à préciser en V2-02/V2-03 avant leur implémentation. Le retour des comptes ne
justifie jamais une fusion implicite de données appartenant à plusieurs comptes.

Le retour des **comptes et de l'IA est décidé**. Le détail des méthodes de
connexion et des fonctions IA est à cadrer. Synchronisation, partage par lien,
TTS, STT/Whisper et exercices adaptatifs sont **conditionnels à un choix
explicite de périmètre V2**. Le souhait de conserver Whisper local demeure ;
sa date de retour et son périmètre ne sont pas fixés. Les options non retenues
restent désactivées et leur ticket est reporté sans bloquer la livraison.

V2 n'introduit pas d'abonnement. Les limites de coût techniques restent
nécessaires et indépendantes des futures offres V3. Le social, les classements
et les avatars publics n'ont pas de retour planifié.

## Point de départ technique

Le code audité sur main possède déjà Auth Supabase, repositories locaux,
PushSync, checkpoints, tombstones, fonctions Edge et garde-fous fournisseurs.
Ces mécanismes doivent être repris derrière les frontières définies pour V1 ;
le plan ne demande pas de recréer un second moteur de synchronisation ni un
second client fournisseur. La base de départ réelle sera celle issue des PR V1,
à comparer à ces contrats avant chaque lot.

Les lacunes établies restent M07 (récupération de mot de passe), M21 (relecture
inutile des enfants après renommage) et M05 (import par lien incomplet sous
plafond), ce dernier seulement avant retour du partage. **M01 est porté par
V2-04 avant réactivation des droits et services concernés**, avec contrôle de
non-régression en V3-03 ; attendre les abonnements V3 ne constitue pas une
dérogation. Les [criticités d'origine](../audits/2026-11-28-release-triage.md)
ne sont pas rétrogradées.

## Décisions avant implémentation

| Sujet | Décision à obtenir | Lot porteur |
| --- | --- | --- |
| Compte | Méthodes de connexion, confirmation, récupération, place du mode sans compte et liens de retour | V2-02 puis V2-05 |
| Données | Rapprochement local/distant, conflits, données non choisies, déconnexion et suppression | V2-03, V2-08 |
| Synchronisation | Inclusion et domaines réellement synchronisés ; ne pas promettre une sauvegarde cloud complète sans preuve | V2-02 puis V2-07 |
| IA | Usages textuels, langues, critères pédagogiques, données transmises et refus | V2-02, V2-11, V2-12 |
| TTS, STT/Whisper, exercices adaptatifs, partage par lien | Inclusion en V2 ou report ; moteurs/formats et critères si inclus | V2-13 à V2-16 |
| Hébergement et activation | Projet/environnement, URLs, fournisseur d'e-mail, observation et retour arrière | V2-05, V2-17 |
| Coûts à l'ouverture multi-utilisateur | Nouvelle politique approuvée à partir des coûts observés | V2-10 |

Le [contrat IA actuel](../stt-improvement-plan.md) et le
[runbook budget](../runbooks/provider-budget.md) fixent déjà **20 EUR/mois**
pour un testeur, alerte 12 EUR, restriction 16 EUR et arrêt 20 EUR. Ces seuils
sont conservés tant qu'une décision ne les change pas ; leur configuration et
leur efficacité réelle restent à vérifier. Un plafond de 20 EUR chez chacun
des fournisseurs ne démontre pas un plafond global de 20 EUR. Les limites
actuelles par capacité doivent être revalidées pour les capacités retenues ;
elles ne sont pas des quotas d'abonnement ni une politique de production.

## Ordre de réalisation

| Étape | Lots | Résultat attendu |
| --- | --- | --- |
| 1. Décider et spécifier | V2-02, V2-03 | Fonctions et modèle de rapprochement explicités |
| 2. Sécuriser et rétablir l'identité | V2-04, V2-05, V2-06, V2-08 | Serveur protégé, comptes, données conservées et cycle de vie clair |
| 3. Ajouter l'IA retenue | V2-09, V2-10, V2-12 puis V2-11 | Services authentifiés, coût maîtrisé, information avant envoi |
| 4. Réintroduire les options décidées | V2-07, V2-13 à V2-16 | Seulement les capacités explicitement retenues et vérifiées |
| 5. Activer en environnement maîtrisé | V2-17 | Configuration et coupure testables |
| 6. Valider et clore | V2-18, V2-19 après V1-22 | Candidat V2 et preuves sur parcours réels |

Les étapes regroupent des résultats, pas des durées. Les dépendances précises
des fiches priment sur l'ordre du tableau ; les essais cloud n'attendent pas
la recette finale pour découvrir un problème de quota ou d'identité.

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

Le [pilotage V2-01](https://app.notion.com/4277700fd0fb81a8919ae4308c982718) est réutilisé.
**18 sous-lots créés dans Notion**, soit 19 fiches avec ce pilotage,
tous en attente à cette étape. Les critères et dépendances ont été vérifiés
après enregistrement. Aucun lot applicatif n'est déclaré livré.

| Lot | Priorité de travail | Prérequis techniques | Condition particulière |
| --- | --- | --- | --- |
| [V2-02 — Décider le périmètre minimal des comptes et de l’IA V2](https://app.notion.com/p/4277700fd0fb8192bc6edf80c096ccd7?pvs=204) | High | Aucun lot technique | — |
| [V2-03 — Spécifier l’association du profil local et les conflits de données](https://app.notion.com/p/4277700fd0fb813a9581d881ce709f9f?pvs=204) | High | V2-02, V1-02, V1-03 | — |
| [V2-04 — Fermer M01 et préparer le socle serveur privé](https://app.notion.com/p/4277700fd0fb8185ba28c58773fb49bc?pvs=204) | High | V2-02 | — |
| [V2-05 — Rétablir les comptes et terminer la récupération de mot de passe](https://app.notion.com/p/4277700fd0fb8100971bfc1a137e4294?pvs=204) | High | V2-02, V2-04 | — |
| [V2-06 — Implémenter le rattachement des données V1 au compte choisi](https://app.notion.com/p/4277700fd0fb818789fac3c6b725eeeb?pvs=204) | High | V2-03, V2-04, V2-05 | — |
| [V2-07 — Réintroduire la synchronisation si son périmètre V2 est retenu](https://app.notion.com/p/4277700fd0fb81cda388eaf41b7b1752?pvs=204) | High | V2-03, V2-04, V2-06 | Inclusion explicite, sinon report |
| [V2-08 — Définir puis implémenter déconnexion et cycle de vie des données](https://app.notion.com/p/4277700fd0fb81448a3fc55bd3010c19?pvs=204) | High | V2-03, V2-05, V2-06 | — |
| [V2-09 — Raccorder l’IA retenue à une frontière serveur authentifiée](https://app.notion.com/p/4277700fd0fb81e59d59faa60eea0ef0?pvs=204) | High | V2-02, V2-04 | — |
| [V2-10 — Réactiver les limites techniques et maîtriser le coût mono-testeur](https://app.notion.com/p/4277700fd0fb81dbbbf6fbe590717169?pvs=204) | High | V2-02, V2-09 | — |
| [V2-11 — Livrer les fonctions IA textuelles sélectionnées](https://app.notion.com/p/4277700fd0fb810c9777ebf632b945e0?pvs=204) | High | V2-09, V2-10, V2-12 | — |
| [V2-12 — Préparer l’information sur les données et les traces cloud](https://app.notion.com/p/4277700fd0fb8182891cef18adab0637?pvs=204) | High | V2-02, V2-09 | — |
| [V2-13 — Cadrer et réintroduire le TTS seulement s’il est retenu](https://app.notion.com/p/4277700fd0fb819ab6d5ec02998468ad?pvs=204) | Medium | V2-02, V2-09, V2-10, V2-12 | Inclusion explicite, sinon report |
| [V2-14 — Cadrer et réintroduire STT et Whisper local sans wrapper GPL](https://app.notion.com/p/4277700fd0fb818eb539d31f138ed2c2?pvs=204) | Medium | V2-02, V2-09, V2-10, V2-12 | Inclusion explicite, sinon report |
| [V2-15 — Décider puis réintroduire les exercices adaptatifs éventuels](https://app.notion.com/p/4277700fd0fb81cfbe5af86e80841688?pvs=204) | Medium | V2-02, V2-06 | Dépendances conditionnelles : V2-09, V2-10, V2-12 |
| [V2-16 — Fiabiliser le partage par lien s’il revient en V2](https://app.notion.com/p/4277700fd0fb81739481d9973fc53b81?pvs=204) | Medium | V2-02, V2-06, V2-07 | Inclusion explicite, sinon report |
| [V2-17 — Préparer l’activation contrôlée et le retour arrière des services](https://app.notion.com/p/4277700fd0fb818b9681e5af4cbacb90?pvs=204) | High | V2-04, V2-05, V2-09, V2-10, V2-12 | — |
| [V2-18 — Valider V1 vers V2 et les frontières compte-cloud](https://app.notion.com/p/4277700fd0fb81429468e2bbf4db427a?pvs=204) | High | V2-06, V2-08, V2-11, V2-17 | Dépendances conditionnelles : V2-07, V2-13, V2-14, V2-15, V2-16 |
| [V2-19 — Recetter et clore la préparation de V2](https://app.notion.com/p/4277700fd0fb81c792f6c8a512108187?pvs=204) | High | V1-22, V2-18 | — |

### V2-02 Décider le périmètre minimal des comptes et de l’IA V2

**Type :** Décision. **Catégorie Notion :** Design. **Priorité de travail :** High.

**Prérequis :** aucun lot technique.

Obtenir les décisions produit nécessaires sans réactiver tout le périmètre historique.

- [ ] Choisir les méthodes de connexion réellement livrées, le parcours de confirmation/récupération et la place du mode sans compte ; le noyau local reste la base.
- [ ] Décider si la synchronisation fait partie de V2 et quelles données elle couvre : vocabulaire, FSRS, événements, jours d’étude, historique et réglages.
- [ ] Choisir les fonctions IA textuelles utiles, leurs langues, les données envoyées et les critères d’acceptation pédagogique.
- [ ] Classer explicitement TTS, STT/Whisper, exercices adaptatifs et partage par lien : inclus en V2 avec périmètre précis ou reportés ; le social reste non planifié.
- [ ] Trancher les choix d’association de données, de déconnexion/suppression et d’information/consentement avant cloud ; préparer des options avant de demander la décision.
- [ ] Conserver V2 sans abonnements ; préciser cible Android et éventuelle extension iOS sans la promettre.

**Validation :** Matrice de décisions reliée à la roadmap et aux contrats concernés ; aucune option n’est incluse par défaut.

### V2-03 Spécifier l’association du profil local et les conflits de données

**Type :** Architecture et décision. **Catégorie Notion :** Backend & Sync. **Priorité de travail :** High.

**Prérequis :** V2-02, V1-02, V1-03.

Définir le passage de la progression locale V1 à un compte sans perte ni fusion implicite.

- [ ] Décrire compte neuf, compte déjà rempli, plusieurs profils locaux et changement de compte ; faire choisir la règle de rapprochement visible.
- [ ] Définir identités, correspondances de clés, seed_id, propriété des variantes et traitement des données non choisies.
- [ ] Si sync retenue, spécifier les conflits FSRS, événements, suppressions et horloges ; réutiliser le protocole durable existant plutôt qu’un second moteur.
- [ ] Spécifier transactions, idempotence, migration interrompue, récupération et retour arrière ; ne pas convertir arbitrairement les anciens jours civils.
- [ ] Définir la disponibilité du noyau local lors d’une panne Auth et la portée des resets/export/suppression.

**Validation :** Revue du contrat contre schémas SQLite/PostgreSQL et scénarios multi-propriétaires ; choix produit consignés avant migration réelle.

### V2-04 Fermer M01 et préparer le socle serveur privé

**Type :** Sécurité et migrations. **Catégorie Notion :** Backend & Sync. **Priorité de travail :** High.

**Prérequis :** V2-02. **Retours conservés :** M01 (Important / P1).

Sécuriser profils, rôles et services avant de réactiver des comptes ou des capacités facturables.

- [ ] Interdire aux rôles client l’INSERT/UPDATE des champs d’abonnement et tout autre champ de droit serveur ; tester aussi les anciennes politiques permissives.
- [ ] Maintenir une voie d’attribution administrateur légitime, limitée et vérifiable sans clé privilégiée dans l’app.
- [ ] Vérifier RLS, fonctions SECURITY DEFINER, Storage, JWT, autorisations et frontières multi-comptes des seules capacités retenues.
- [ ] Définir migrations/compatibilité client et validation sur base jetable avant projet hébergé ; ne pas supposer l’état réel des tableaux de bord.
- [ ] V3 réutilise cette correction unique de M01 ; aucune attente du chantier abonnements pour sécuriser V2.

**Validation :** Vraies migrations PostgreSQL, tests SQL ACL/RLS en rôles anon/authenticated/service_role, tentatives d’auto-attribution INSERT et UPDATE et opérations multi-comptes.

M01 conserve Important/P1 de l’audit. Son correctif a ce propriétaire unique ; V3-03 en vérifie la non-régression.

### V2-05 Rétablir les comptes et terminer la récupération de mot de passe

**Type :** Implémentation et correction. **Catégorie Notion :** UI. **Priorité de travail :** High.

**Prérequis :** V2-02, V2-04. **Retours conservés :** M07 (Important / P1).

Livrer les parcours de compte choisis avec récupération complète et erreurs compréhensibles.

- [ ] Inscription/confirmation/connexion fonctionnent selon les méthodes décidées ; ne pas présenter OAuth non configuré comme disponible.
- [ ] Le lien de récupération conduit à une saisie et une mise à jour effective du nouveau mot de passe ; gérer lien expiré, déjà utilisé et annulation.
- [ ] Définir et vérifier URLs de retour/liens profonds, démarrage à froid et application déjà ouverte ; aucun domaine n’est supposé acquis.
- [ ] Une panne de profil ou renouvellement ne rétablit pas l’identité d’une ancienne session ; A→B→A est couvert.
- [ ] Localiser les erreurs et conserver les données locales lors d’un échec de connexion.

**Validation :** Tests repository/routes et session, puis scénario SMTP/liens profonds réel sur environnement de test ; un mock ne prouve pas la réception du mail.

Réutiliser le ticket historique Clean login error handling pour ses éléments encore applicables ; ne pas clore cet ancien ticket sans preuve.

**Tickets historiques liés :** [Erreurs de connexion](https://app.notion.com/3967700fd0fb818e962cc1a9313a1e91). Leur statut n'est pas modifié par ce plan.

### V2-06 Implémenter le rattachement des données V1 au compte choisi

**Type :** Migration. **Catégorie Notion :** Backend & Sync. **Priorité de travail :** High.

**Prérequis :** V2-03, V2-04, V2-05.

Appliquer le contrat d’association sans changer silencieusement le propriétaire des données.

- [ ] Présenter les données locales et distantes à rapprocher selon la décision ; aucune fusion implicite de comptes.
- [ ] Conserver listes, relations, progression FSRS, événements et historique inclus, avec leurs identités et correspondances stables.
- [ ] Rendre l’opération atomique/rejouable et récupérable après panne, fermeture ou seconde tentative.
- [ ] Changement de compte pendant l’opération n’envoie ni n’adopte les données sous le mauvais compte.
- [ ] Valider sur copie récupérable avant toute migration du jeu de données réel.

**Validation :** Vraie SQLite plus PostgreSQL jetable : compte neuf/rempli, IDs en collision, interruption, reprise, double association et changement A/B/A.

### V2-07 Réintroduire la synchronisation si son périmètre V2 est retenu

**Type :** Option conditionnelle et correction. **Catégorie Notion :** Backend & Sync. **Priorité de travail :** High.

**Prérequis :** V2-03, V2-04, V2-06. **Retours conservés :** M21 (Suggestion / P3).

Raccorder les capacités synchronisées choisies au moteur durable existant, sans dégrader les lectures locales.

- [ ] Avant développement, décision explicite sur données synchronisées et politique de conflits ; sinon marquer le lot reporté.
- [ ] Préserver file durable, accusés conditionnels, tombstones, pagination, checkpoints et isolation propriétaire/session du protocole actuel.
- [ ] Couvrir les domaines réellement retenus ; ne pas annoncer historique/réglages synchronisés si seuls les mots le sont.
- [ ] Corriger M21 : un renommage de métadonnées ne recharge pas tous les enfants sans nécessité.
- [ ] Pannes et reprise réseau ne bloquent pas le noyau local ; un changement de compte ne rejoue pas les opérations sous une autre identité.

**Validation :** Tests de file/pull sur vraie SQLite/PostgreSQL et scénarios à deux appareils pour conflits, suppression, déconnexion, réseau intermittent et reprise après redémarrage.

La synchronisation n’est pas déduite du seul retour des comptes ; elle reste conditionnelle à V2-02.

**Tickets historiques liés :** [File de synchronisation historique](https://app.notion.com/3927700fd0fb8184ae5bec55b675bf50). Leur statut n'est pas modifié par ce plan.

### V2-08 Définir puis implémenter déconnexion et cycle de vie des données

**Type :** Données et expérience. **Catégorie Notion :** Backend & Sync. **Priorité de travail :** High.

**Prérequis :** V2-03, V2-05, V2-06.

Rendre explicite ce qui arrive aux données locales/distantes à la déconnexion, au changement ou à la suppression du compte.

- [ ] Faire valider rétention locale, retour éventuel sans compte et portée d’export/suppression avant opérations destructives.
- [ ] Annuler transports et réponses tardives ; aucune donnée du compte A affichée ou envoyée sous B.
- [ ] Séparer déconnexion, effacement local et suppression distante ; confirmation contextualisée pour une suppression réelle.
- [ ] Définir traitement des écritures en attente et conséquence sur une éventuelle restauration ; ne pas ressusciter des données supprimées.
- [ ] Documenter les capacités d’export effectivement disponibles sans présenter l’export vocabulaire comme sauvegarde complète.

**Validation :** Tests multi-comptes et interruptions sur bases jetables ; suppression distante réelle uniquement sur comptes de test dédiés.

### V2-09 Raccorder l’IA retenue à une frontière serveur authentifiée

**Type :** Architecture et implémentation. **Catégorie Notion :** Backend & Sync. **Priorité de travail :** High.

**Prérequis :** V2-02, V2-04.

Réutiliser les Edge Functions et frontières existantes pour les fonctions IA choisies, sans exposer de secrets.

- [ ] Inventorier les endpoints retenus et laisser désactivés les anciens proxies/fonctions exclus ; pas de déploiement global du manifeste par défaut.
- [ ] Valider identité réelle, taille/corps/langues, délais et autorisations avant tout appel facturable.
- [ ] Les clés fournisseurs restent serveur ; refuser les redirections transportant clés ou corps privés.
- [ ] Capturer la session avant les opérations asynchrones ; une réponse tardive n’est adoptée que par sa session propriétaire.
- [ ] Prévoir erreurs, annulation et absence de réseau sans réintroduire un verrou serveur sur l’étude locale.

**Validation :** Tests Deno/transport et sécurité avec clés factices ; tests de sessions et réponses tardives ; aucune requête facturable nécessaire à ces tests.

### V2-10 Réactiver les limites techniques et maîtriser le coût mono-testeur

**Type :** Exploitation et coût. **Catégorie Notion :** Backend & Sync. **Priorité de travail :** High.

**Prérequis :** V2-02, V2-09.

Rendre opérationnels les garde-fous déjà décidés avant toute consommation cloud.

- [ ] Conserver la référence existante : 20 EUR/mois, alerte 12 EUR, restriction 16 EUR, arrêt 20 EUR ; tout changement exige une décision documentée.
- [ ] Vérifier l’application de ce budget à l’ensemble des fournisseurs : plusieurs plafonds fournisseur à 20 EUR ne prouvent pas un plafond global de 20 EUR.
- [ ] Revalider les limites par utilisateur et capacité uniquement pour celles retenues ; distinguer ces bornes techniques des quotas commerciaux V3.
- [ ] Vérifier coût réel, réservations/cache, concurrence et absence de double facturation sur reprise ; quota indisponible interdit l’appel.
- [ ] Définir mesure, alerte, restriction et coupure effectivement vérifiables ; signaler le délai de mesure et la marge, sans prétendre à un hard cap non garanti.
- [ ] Faire réviser budget global et limites avant une ouverture multi-utilisateur, plutôt que reprendre une politique mono-testeur en production.

**Validation :** SQL/Deno pour réservations et concurrence, simulation seuils/coupure et preuve de configuration des tableaux de bord ; réconcilier mesures avec consommation fournisseur.

Les 20 EUR sont une décision antérieure du runbook, pas un tarif d’abonnement ni une nouvelle allocation par fournisseur.

### V2-11 Livrer les fonctions IA textuelles sélectionnées

**Type :** Implémentation. **Catégorie Notion :** Quiz. **Priorité de travail :** High.

**Prérequis :** V2-09, V2-10, V2-12.

Réintroduire les usages IA retenus avec des sorties validées et une reprise compréhensible.

- [ ] Implémenter uniquement traductions/suggestions ou autres usages explicitement choisis dans V2-02, sans réactiver le générateur adaptatif par défaut.
- [ ] Valider schéma, langue, longueur et contenu utile des réponses avant toute insertion ; une réponse fournisseur est une donnée non fiable.
- [ ] L’utilisateur maîtrise l’adoption des suggestions et les erreurs partielles ; conserver les validations locales et les seed_id.
- [ ] Vérifier qualité pédagogique sur les paires ciblées et erreurs/annulation/quota/réseau ; préserver l’étude locale sans IA.
- [ ] Éviter de remplacer le catalogue relu par du contenu runtime non vérifié ou d’ajouter des langues sans cadrage.

**Validation :** Tests déterministes sur sorties valides/invalides et parcours d’adoption ; évaluation ciblée avec appels réels bornés au budget après activation autorisée.

### V2-12 Préparer l’information sur les données et les traces cloud

**Type :** Décision et implémentation. **Catégorie Notion :** Design. **Priorité de travail :** High.

**Prérequis :** V2-02, V2-09.

Définir les données transmises et informer l’utilisateur avant leur premier envoi.

- [ ] Documenter données, fournisseurs, finalité, conservation et traces pour chaque capacité activée ; vérifier les conditions applicables lors de l’implémentation.
- [ ] Faire trancher les choix d’information/consentement et le refus ; aucun audio envoyé par surprise si la voix revient.
- [ ] Minimiser contextes et journaux ; exclure secrets, WAV/transcriptions et données personnelles brutes des logs de livraison par défaut.
- [ ] Prévoir effacement et diagnostic sans corpus public ; maintenir les garde-fous de laboratoire réservés aux builds autorisés.
- [ ] Localiser les textes et relier la politique à ce qui est réellement déployé, sans inventer une durée de conservation.

**Validation :** Tests des parcours avant premier envoi/refus, inspection payload/logs et revue des réglages fournisseur ; vérification juridique distincte si diffusion envisagée.

### V2-13 Cadrer et réintroduire le TTS seulement s’il est retenu

**Type :** Option conditionnelle. **Catégorie Notion :** Audio & STT. **Priorité de travail :** Medium.

**Prérequis :** V2-02, V2-09, V2-10, V2-12. **Retours conservés :** H02 (Limite historique / P2).

Préparer puis livrer le TTS choisi sans réactiver l’ensemble de l’ancienne chaîne audio.

- [ ] Avant implémentation, préciser moteurs local/cloud, langues, disponibilité hors réseau, cache et critères de latence ; sinon reporter explicitement.
- [ ] Utiliser AudioDirector et les contrats d’arrêt natif, sans appels audio ad hoc dans les écrans.
- [ ] Provisionner/réutiliser les clips selon le contrat choisi ; aucune génération cloud répétée à chaque carte.
- [ ] Traiter ou conserver explicitement la limite H02 du clip facultatif en erreur tardive selon le périmètre retenu.
- [ ] Vérifier frontières de contenu, Storage, session et notices des seules dépendances réintroduites.

**Validation :** Tests d’orchestration/canaux natifs et essais physiques sortie/arrêt/interruption ; qualité et latence mesurées sur les langues retenues.

### V2-14 Cadrer et réintroduire STT et Whisper local sans wrapper GPL

**Type :** Option conditionnelle. **Catégorie Notion :** Audio & STT. **Priorité de travail :** Medium.

**Prérequis :** V2-02, V2-09, V2-10, V2-12.

Conserver l’option Whisper local et réintroduire la reconnaissance seulement dans un lot explicitement choisi.

- [ ] Faire décider place du STT dans V2, moteurs, modèles/langues, taille, fallback et seuils mesurables ; le souhait de conserver Whisper ne fixe pas sa date de retour.
- [ ] Réutiliser VoiceTurnMachine/SttRace et le pont propre MIT vers whisper.cpp ; ne jamais réintroduire whisper_flutter_new.
- [ ] Vérifier permission micro, téléchargement de modèle épinglé/empreinte, annulation et nettoyage après inférence.
- [ ] Informer avant envoi audio cloud et respecter session, quota et arrêt d’envoi après succès local selon le contrat retenu.
- [ ] Maintenir corpus/diagnostics privés et verrouillés ; ne pas annoncer Whisper local iOS avant pont et tests physiques dédiés.

**Validation :** Contrôle de licence, tests machine/canaux natifs et modèle, puis exactitude/latence/ressources sur appareil ; pas de simple preuve par mock.

Le ticket historique STT engine routing reste le contexte du routage ; ses notions premium ne fixent pas les offres V3.

**Tickets historiques liés :** [Routage STT historique](https://app.notion.com/3967700fd0fb8166a050da2eb2844622). Leur statut n'est pas modifié par ce plan.

### V2-15 Décider puis réintroduire les exercices adaptatifs éventuels

**Type :** Option conditionnelle. **Catégorie Notion :** Quiz. **Priorité de travail :** Medium.

**Prérequis :** V2-02, V2-06. **Prérequis conditionnels :** V2-09, V2-10, V2-12 selon les capacités retenues.

Isoler le retour éventuel d’exercices adaptatifs de la répétition espacée FSRS déjà conservée.

- [ ] Décider si cette capacité revient en V2 ou plus tard, quels formats, quelles langues et quelles données guident l’adaptation.
- [ ] Formaliser objectifs pédagogiques, règles de progression/distracteurs et critères de justesse ; le ticket historique des drills ne suffit pas à revalider le périmètre.
- [ ] Distinguer génération IA, banque auteurée, adaptation locale et planification FSRS dans les contrats.
- [ ] Valider les exercices avant présentation, prévoir erreurs/cache/repli selon décision et éviter les écritures automatiques invalides.
- [ ] Conserver un parcours d’étude local utilisable et vérifier les prérequis sur le contenu effectivement livré.

**Validation :** Tests des règles/vecteurs, validation pédagogique des exemples et parcours d’échec ; skill seed-content si le catalogue est modifié.

Si aucun exercice adaptatif n’est retenu en V2, reporter le ticket sans bloquer la sortie. Toute génération ou adaptation qui appelle un fournisseur attend aussi V2-09/V2-10/V2-12 ; les gabarits locaux ne nécessitent pas de nouvel appel IA.

**Tickets historiques liés :** [Drills historiques](https://app.notion.com/3b67700fd0fb81f69b38d42f9edbdf40) ; [Progression multimodale historique](https://app.notion.com/39d7700fd0fb81409a1fe9d1248c9b90). Leur statut n'est pas modifié par ce plan.

### V2-16 Fiabiliser le partage par lien s’il revient en V2

**Type :** Option conditionnelle et correction. **Catégorie Notion :** Backend & Sync. **Priorité de travail :** Medium.

**Prérequis :** V2-02, V2-06, V2-07. **Retours conservés :** M05 (Important / P1).

Fermer le risque d’import incomplet avant un éventuel retour du partage en ligne.

- [ ] Obtenir une décision explicite de retour et de visibilité ; sinon maintenir cette capacité désactivée.
- [ ] Paginer réellement listes/concepts/variantes au lieu de supposer une lecture imbriquée exhaustive sous plafond PostgREST.
- [ ] Vérifier complétude avant d’annoncer le succès et permettre une reprise/déduplication après un import historiquement tronqué.
- [ ] Préserver propriété, provenance d’import, modifications locales et garde de session lors du partage natif.
- [ ] Valider les frontières de contenu public sans ouvrir social/classement/avatars.

**Validation :** Cas de plus de 1 000 lignes avec cap explicite, vraie SQLite, panne/reprise et changement de compte ; vérifier séparément la configuration du projet hébergé.

M05 est Important/P1 ; le cap hébergé réel n’était pas vérifié par l’audit. Ce ticket dépend d’une synchronisation retenue ou d’un contrat d’envoi ciblé explicitement ajouté à V2-03.

### V2-17 Préparer l’activation contrôlée et le retour arrière des services

**Type :** Exploitation. **Catégorie Notion :** Testing. **Priorité de travail :** High.

**Prérequis :** V2-04, V2-05, V2-09, V2-10, V2-12.

Rendre l’environnement en ligne observable et récupérable avant activation réelle.

- [ ] Identifier environnement/projet cible, migrations et fonctions réellement nécessaires ; séparer test et données réelles.
- [ ] Vérifier clés, URLs/Auth/SMTP, flags, anciennes fonctions/proxies et limites fournisseur ; ne pas supposer qu’une CI verte les configure.
- [ ] Définir métriques minimales sans contenu privé, alertes et procédure de désactivation IA ; garder le noyau local disponible.
- [ ] Préparer sauvegarde/migration/rollback compatibles avec les données, sans commande destructive sur le projet réel pendant la préparation.
- [ ] L’activation ou publication ne découle pas de ce ticket de planification ; suivre les autorisations du lot effectif et le runbook sur un SHA validé.

**Validation :** Exercice sur environnement de test : panne fournisseur, quota indisponible, clés absentes, arrêt cloud et reprise ; journal de configuration sans secrets.

### V2-18 Valider V1 vers V2 et les frontières compte-cloud

**Type :** Tests et validation. **Catégorie Notion :** Testing. **Priorité de travail :** High.

**Prérequis :** V2-06, V2-08, V2-11, V2-17. **Prérequis conditionnels :** V2-07, V2-13, V2-14, V2-15, V2-16 selon les capacités retenues.

Consolider les preuves d’intégration sans transformer le retour en ligne en régression du socle local.

- [ ] CI avec tests hôte, migrations SQL, Edge/transport et builds réels ; jeux de test isolés et sans secrets dans Git.
- [ ] Couvrir association V1→V2, compte neuf/rempli, récupération M07, accès inter-compte interdit et non-régression M01.
- [ ] Vérifier sessions A/B/A, requêtes tardives, réseau intermittent, redémarrage et reprise des écritures dans le périmètre retenu.
- [ ] Tester sur deux appareils si sync incluse ; tester physiquement les seules capacités TTS/STT retenues.
- [ ] Vérifier qualité/coût IA et absence de données privées dans les traces ; aucun scénario SMTP/Store/appareil non exécuté déclaré réussi.

**Validation :** Matrice liée au SHA et aux environnements ; exécuter les lots optionnels seulement s’ils sont inclus.

### V2-19 Recetter et clore la préparation de V2

**Type :** Jalon. **Catégorie Notion :** Testing. **Priorité de travail :** High.

**Prérequis :** V1-22, V2-18.

Rassembler un candidat V2 vérifié et une documentation qui distingue clairement les capacités réellement revenues.

- [ ] Lots obligatoires terminés ; chaque option V2-07/V2-13 à V2-16 explicitement incluse et validée, ou reportée avec décision.
- [ ] Recette physique Android : données V1 conservées, comptes/IA, erreurs cloud et noyau local ; autres plateformes seulement si validées.
- [ ] Budget/configuration et contrôles de sécurité réellement vérifiés ; aucune souscription activée pour compléter V2.
- [ ] Mettre à jour PROJECT_STATUS, roadmap, contrats, tests et guides avec les mêmes commits que les lots ; contrôle de cohérence final.
- [ ] CI et quatre revues ciblées convergées sur la tête finale, artefact/notices et procédure de retour arrière liés.
- [ ] Une éventuelle diffusion demande ses vérifications de licence/confidentialité et autorisation propre ; aucune publication automatique.

**Validation :** Checklist liée aux PR/SHA, artefact, décisions et preuves ; appliquer le protocole normal à 10 passes maximum par cycle.

## Sources actives

- [État réellement livré](../../PROJECT_STATUS.md) et [roadmap](../release-roadmap.md).
- [Plan V1](2026-11-29-offline-v1.md) et [tri d'audit](../audits/2026-11-28-release-triage.md).
- [Synchronisation et sessions](../synchronization.md).
- [Architecture et limites audio/IA](../stt-improvement-plan.md).
- [Budget fournisseur](../runbooks/provider-budget.md), [environnement E2E](../runbooks/e2e-account.md).
- [Frontière de licence et diffusion](../runbooks/whisper-gpl-distribution.md).
