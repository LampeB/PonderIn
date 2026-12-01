---
status: accepted
date: 2026-11-28
owners:
  - Thomas
supersedes:
  - 2026-11-28-review-corrections-and-cycles.md
---

# Exception de rattrapage de main et audits séparés

> **Remplacée en partie** le 1er décembre 2026 par la
> [revue avant GitHub](2026-12-01-review-before-github.md) : la PR nº 2 est
> fusionnée ; l'attestation integration-v1, le bot et l'approbation exigée
> pour les PR suivantes sont retirés.

## Contexte

La PR nº 2 contient presque toute l'évolution de l'application depuis main.
Relire son diff revient à auditer l'ensemble du produit. Le premier cycle de
vingt passes puis dix passes du deuxième n'ont pas convergé ; leurs rapports
et corrections restent conservés. La passe 10 trouve treize Important,
traités ensemble dans `46ec64202a4e88fda9f21c63167db7cf1232bdcf`.

## Décision utilisateur

Thomas accepte explicitement : « Oui, exception pour cette intégration puis
audits séparés ». Pour cette seule PR, remplacer l'exigence de deux passes
propres par le traitement des constats Bloquant/Important connus et une CI
verte sur la tête finale. Le cycle 2 est clos à dix passes, **sans convergence
(0/2)**. Aucun verdict PROPRE n'est inventé et aucune sévérité n'est rétrogradée.

Les huit contrôles CI avec leur provenance, la résolution des conversations,
l'approbation admissible du bot et la fusion protégée restent obligatoires.
Le bot vérifie une attestation distincte de l'exception, liée au SHA de tête,
à la base d'origine et au commit de corrections. Son texte décrit l'exception
et l'absence de convergence. Les protections de main ne sont pas diminuées.

L'exception est limitée à la PR nº 2 du dépôt GitHub d'identifiant 1126028257,
sur la base `179f9ae0b34fe7c469b73d59ee4d25ef61515f9e`, avec le commit de
corrections ci-dessus comme ancêtre. Elle devient inutilisable après la
fusion ou dès que cette base change. Le bootstrap d'approbation existant
reste borné aux deux fichiers, au propriétaire et au SHA d'exploitation exacts.

Après cette remise à niveau, les audits généraux ont leur propre liste de
travaux. Leurs constats sont corrigés dans des PR ciblées, soumises au protocole
normal : quatre missions ouvertes, corrections des constats puis deux passes
propres sur le même SHA, CI et approbation. Il n'y a pas de troisième cycle
d'intégration implicite. Les limites avant bêta restent dans PROJECT_STATUS.

Cette décision remplace seulement la condition de convergence et la poursuite
du cycle de cette intégration ; les règles générales des futures PR restent.

## Références

- [Protocole de validation](../pr-validation.md)
- [Cycle 2 et corrections](../archive/reviews/2026-11-28-integration-cycle2.md)
- [État du projet](../../PROJECT_STATUS.md)
