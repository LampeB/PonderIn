# Ponderin — roadmap de livraison

**Décision du 28 novembre 2026**, avec confirmation du maintien de FSRS.
Cette page décrit la cible produit ; elle ne déclare pas le découplage livré.
Voir la [décision](decisions/2026-11-28-offline-v1-and-release-phases.md) et
[l'état du code](../PROJECT_STATUS.md).
Les plans de réalisation [V1 hors ligne](plans/2026-11-29-offline-v1.md),
[V2 comptes et IA](plans/2026-11-29-accounts-ai-v2.md) et
[V3 abonnements](plans/2026-11-29-subscriptions-v3.md) détaillent les lots,
leurs prérequis et leurs critères de validation ; les tickets sont suivis dans
Notion et les contrats restent dans Obsidian/Git.

## Les trois livraisons

| Version | Périmètre décidé |
| --- | --- |
| **V1** | Application 100 % hors ligne ; mode quiz mains libres avec voix et reconnaissance sur l'appareil ; sans IA, TTS/STT distants, exercices adaptatifs, social, abonnement, compte ou connexion. Répétition espacée FSRS conservée. |
| **V2** | Retour des comptes et de l'IA, par ajouts au socle local. |
| **V3** | Ajout des niveaux d'abonnement. Prix, niveaux et plafonds à définir ultérieurement. |

Ces versions produit sont distinctes de la DA V3 et des noms des anciennes
maquettes. Le social reste hors V1 ; son éventuel retour n'est pas planifié.
Le mode quiz mains libres est retenu en V1 ([décision du 30 novembre](decisions/2026-11-30-v1-hands-free-quiz.md)). Le retour des services vocaux distants et des exercices adaptatifs est à cadrer.

## Socle local de la V1

Les listes et contenus embarqués, l'édition de vocabulaire, les flashcards,
la saisie écrite, les dates FSRS, l'historique et les statistiques constituent
le socle existant compatible avec cette cible. Les leçons préécrites peuvent
être lues sans IA. Les rappels locaux restent compatibles avec le hors ligne.

FSRS adapte les dates de révision localement ; cela reste autorisé. Les
exercices adaptatifs sont exclus, même s'ils ne font pas appel à un serveur.
Décision du 29 novembre : les drills de la V1 sont des **exercices fixes
rédigés à l'avance**, avec corrigés et variantes déclarées ; les drills générés
à partir du vocabulaire connu et tout exercice adaptatif arrivent en V2 avec
l'IA. La V1 couvre **six directions** (FR→KO, EN→KO, KO→FR, KO→EN, FR→EN,
EN→FR), le catalogue A1 actuel, des leçons rédigées pour toutes les règles et
le Niveau 0 hangul sans audio. Voir la
[décision de contenu V1](decisions/2026-11-29-v1-content-scope.md).

Les imports/exports par fichier sont compatibles avec V1. Le partage par lien,
la synchronisation distante et les téléchargements en cours d'usage ne le sont
pas. Les limites et portes associées aux offres commerciales n'ont pas de
fonction en V1 ; les bornes techniques de validation et de ressources restent
nécessaires.

## Ce que signifie 100 % hors ligne

La vérification doit couvrir une installation neuve puis un usage prolongé
avec le réseau indisponible :

- accès immédiat sans compte distant, connexion ou création de compte anonyme ;
- catalogue, traductions, polices et ressources requises embarqués ;
- seeding, création/import fichier, étude, FSRS, bilan et statistiques locaux ;
- conservation après fermeture et redémarrage, y compris sur échec d'écriture ;
- aucun SDK de compte, achat, IA ou voix distante initialisé par le parcours V1 ;
- aucune requête fournisseur ; capture micro seulement dans un quiz mains
  libres lancé, modèle Whisper téléchargé seulement après accord ;
- absence de menus, paywalls et quotas d'offre conduisant vers une fonction
  reportée, avec navigation et textes cohérents.

Le build et les outils de développement peuvent télécharger leurs dépendances.
La promesse concerne l'application installée et son utilisation, dès la
première ouverture. La simple absence d'un écran de connexion ne constitue
pas une preuve de cette promesse.

## Découplage à réaliser

Le code actuel initialise Supabase et RevenueCat au démarrage. Le routeur
dépend de la session Supabase et de nombreux providers lisent `currentUser` pour
identifier le propriétaire des listes et de la progression. Le seeding et les
rappels sont eux aussi reliés à l'identité authentifiée.

Le travail doit donc commencer par définir l'identité locale et la portée de
ses données, puis séparer le démarrage et les consommateurs du noyau local.
Les branches futures ne doivent pas réintroduire une dépendance cachée à Auth
pour consulter ou enregistrer la progression locale.

Il faut préserver les données actuelles. Le choix du jeu de données à reprendre
doit être établi avant migration ; des caches de plusieurs comptes ne sont pas
fusionnés implicitement. Le passage V1→V2 doit conserver une progression locale
associable à un compte sans repartir à zéro.

## Éléments à cadrer avant leurs lots d'implémentation

- Modèle d'identité locale et reprise des données existantes.
- Sauvegarde locale exportable incluant la progression : recommandée, mais
  format, restauration et périmètre restent à spécifier. L'export de vocabulaire
  existant n'est pas présenté comme une sauvegarde complète de l'application.
- Synchronisation et association d'un profil local au compte V2.
- Ordre de retour des fonctions IA/voix et limites de coût techniques en V2,
  même avant l'arrivée des abonnements V3.

Le retour des comptes et de l'IA ne décide pas à lui seul du retour de toute
la synchronisation, du partage par lien, de la voix ou des exercices adaptatifs.
Ces capacités ont des lots conditionnels dans le plan V2. Le budget actuel de
test reste de 20 EUR/mois selon le [runbook fournisseurs](runbooks/provider-budget.md),
jusqu'à une décision de révision ; ce n'est pas un tarif d'abonnement.
M01, l'auto-attribution de droits, a pour propriétaire V2-04 avant toute
consommation de ces droits ; V3-03 en vérifie la non-régression.

## Vérifications et priorités

Le [tri de l'audit](audits/2026-11-28-release-triage.md) rattache les 22 constats
à cette trajectoire sans changer leurs criticités originales. La priorité V1
porte sur la durabilité des notes, la notation écrite, les imports locaux,
la navigation, l'accessibilité, les statistiques et les rappels conservés.

Les risques reportés doivent être traités avant réactivation de leur fonction.
Une fonction exclue ne sera considérée absente de la V1 qu'après vérification
du parcours, de son démarrage, de ses dépendances et de ses permissions.

Les revues de PR restent ciblées et suivent le
[protocole de validation](pr-validation.md). Ce changement de périmètre ne
relance pas un audit global comme condition de chaque livraison.
