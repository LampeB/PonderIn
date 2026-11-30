# Audit de main — tri selon les livraisons V1/V2/V3

Audit en lecture seule du 28 novembre sur
`fe881fcdbda62717d0fa2aedb344d86085b75166`, après fusion et renommage PonderIn.
Quatre agents indépendants ont rendu 25 signalements bruts, regroupés en
**22 constats : 17 Important et 5 Suggestions, aucun Bloquant relevé**.

Le double comptage de maîtrise et sa lecture détaillée partagent M14 ; les
totaux limités à 100 séances partagent M15. Chaque regroupement conserve la
criticité maximale. La priorité initiale est celle de l'audit avant la nouvelle
décision produit. Le rattachement de version ci-dessous n'est ni une correction,
ni une rétrogradation. La [roadmap](../release-roadmap.md) est la référence.

## Noyau local à traiter pour V1

| ID | Type | Priorité initiale | Retour |
| --- | --- | --- | --- |
| M02 | Important | P1 | Note FSRS perdue malgré un bilan réussi. |
| M03 | Important | P1 | Réponses changeant le sens acceptées comme bonnes ; la saisie reste concernée sans STT. |
| M04 | Important | P1 | Tags JSON mal formés acceptés, puis liste illisible. |
| M09 | Important | P1 | Détail d'une liste inaccessible au clavier. |
| M10 | Important | P1 | Retour de Progrès levant une exception depuis l'onglet racine. |
| M14 | Important | P2 | Maîtrise doublée pour les deux sens et lecture de toutes les progressions pour compter. |
| M15 | Important | P2 | Totaux limités aux 100 dernières séances sans l'indiquer. |
| M16 | Important | P2 | Contraste Nouvelle liste à 2,97:1. |
| M17 | Important | P2 | Exception du sélecteur de fichier non récupérée. |
| M20 | Suggestion | P3 | Unité de série « j » non localisée. |
| M22 | Suggestion | P3 | Empreinte de distribution Gradle absente. |

M02/M03 relèvent de deux causes et de deux preuves distinctes : enregistrer une
note correctement ne corrige pas un verdict faux, et inversement. M14 demande
aussi de décider comment présenter les anciennes mesures déjà enregistrées.

## Rappels locaux compatibles avec V1

| ID | Type | Priorité initiale | Retour |
| --- | --- | --- | --- |
| M11 | Important | P1 | Notification de test remplaçant le rappel récurrent et calcul erroné à la minute 59. |
| M12 | Important | P1 | Refus d'alarme exacte présenté comme succès. |
| M18 | Suggestion | P2 | Pas d'avertissement du lendemain lorsque l'app reste fermée. Extension du comportement à décider. |

## Avant le retour des services en ligne ou des comptes

| ID | Type | Priorité initiale | Rattachement |
| --- | --- | --- | --- |
| M05 | Important | P1 | Import de partage tronqué sous plafond PostgREST ; avant un éventuel retour du partage par lien. |
| M07 | Important | P1 | Réinitialisation sans étape de nouveau mot de passe ; comptes V2. |
| M21 | Suggestion | P3 | Renommage déclenchant une relecture des enfants ; avant optimisation de la synchronisation distante. |

Le retour de ces capacités ne se déduit pas de leur présence dans le code
actuel. La V1 utilise des fichiers locaux pour les échanges qu'elle conserve.

## Avant le retour des droits commerciaux en V3

| ID | Type | Priorité initiale | Retour |
| --- | --- | --- | --- |
| M01 | Important | P1 | Profil autorisant l'auto-attribution de champs d'abonnement. À fermer avant toute consommation de ces droits distants, même si elle revenait dès V2. |
| M06 | Important | P1 | Relecture RevenueCat en panne laissant des droits périmés après reconnexion. |
| M08 | Important | P1 | Import contournant le quota de listes gratuites. Les plafonds d'offre sortent du parcours V1. |

## Social : retour non planifié

| ID | Type | Priorité initiale | Retour |
| --- | --- | --- | --- |
| M13 | Important | P1 | Avatar social pouvant contacter un serveur choisi par un autre compte. |
| M19 | Suggestion | P2 | Score du classement éditable et sans producteur fiable identifié. |

Les décisions sur les champs de profil publics et l'origine des avatars restent
à prendre avant un retour social. L'information avant un envoi vocal cloud
reste à cadrer avant le retour de cette capacité en ligne.

## Reliquats et limites

- Verrou CocoaPods non versionné : Suggestion historique, toujours pertinente
  pour la reproductibilité d'un build iOS, même hors ligne.
- Erreur tardive d'un clip facultatif sans secours : limite audio documentée,
  à reprendre lors du retour de l'audio concerné.
- Accord féminin espagnol : relecture native historique à effectuer selon les
  langues réellement livrées ; pas de nouveau défaut confirmé dans cet audit.
- Les essais micro, TTS, Store et synchronisation à deux appareils ne sont
  plus des conditions de la V1 excluant ces capacités. Ils restent nécessaires
  avant leur réintroduction. Les essais physiques du noyau hors ligne restent.

Les tests hôte et sondes locales du passage ont été complétés par six suites
PostgreSQL, 66 tests Edge, sept bundles, 53 tests Python du dépôt et dix E2E
Python. Ils ne prouvent ni livraison physique ni configuration hébergée.
Les sondes ont établi les défauts ; elles n'en constituent pas les correctifs.

## Première séquence proposée

Les plans [V2](../plans/2026-11-29-accounts-ai-v2.md) et
[V3](../plans/2026-11-29-subscriptions-v3.md) précisent désormais les porteurs :
M01 → V2-04, avec non-régression V3-03 ; M07 → V2-05 ; M21 → V2-07
si synchronisation retenue ; M05 → V2-16 avant retour du partage ;
M06 → V3-04 ; M08 → V3-06. Ces rattachements ne déclarent aucune correction.

1. Spécifier identité locale et reprise des données, puis découpler le démarrage.
2. Isoler la V1 des capacités reportées et vérifier le premier lancement sans
   réseau, avec toutes les ressources nécessaires embarquées.
3. Traiter M02/M03 puis les imports locaux et les parcours d'interface.
4. Corriger agrégats et rappels conservés, et valider la persistance hors ligne.
5. Réactiver ensuite les capacités des versions suivantes dans des PR ciblées.

## Sources

- [État actuel](../../PROJECT_STATUS.md)
- [Décision des trois versions](../decisions/2026-11-28-offline-v1-and-release-phases.md)
- [Registres d'intégration](../archive/reviews/2026-11-28-integration-cycle2.md)
- [Notation et persistance du quiz](../../lib/presentation/providers/quiz/quiz_provider.dart)
- [Import et données](../../lib/data/repositories/vocabulary_repository_impl.dart)
- [Notifications](../../lib/services/notifications/notification_service.dart)
- [Profils serveur](../../supabase/migrations/000_complete_setup.sql)
