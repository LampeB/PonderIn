---
tags:
  - knowledge-base
  - entrypoint
---

# Ponderin — base de connaissances

Cette page est le point d'entrée Obsidian du projet. Le vault est la racine du
dépôt Git : les Markdown restent donc relus, versionnés et utilisables sans
Obsidian.

## Lire selon son besoin

| Besoin | Commencer par |
| --- | --- |
| Délimiter V1 hors ligne, V2 comptes/IA et V3 abonnements | [Roadmap de livraison](../release-roadmap.md) |
| Exécuter les lots V1 et connaître leurs dépendances | [Plan de réalisation V1](../plans/2026-11-29-offline-v1.md) |
| Préparer le retour des comptes et de l'IA | [Plan de réalisation V2](../plans/2026-11-29-accounts-ai-v2.md) |
| Préparer les abonnements et leurs validations | [Plan de réalisation V3](../plans/2026-11-29-subscriptions-v3.md) |
| Suivre les tickets et leur avancement | [Notion — VocabApp — Tasks](https://app.notion.com/p/f2af1e16ae5e41468d600fd8a98fa0b9) |
| Savoir ce qui est réellement livré | [État du projet](../../PROJECT_STATUS.md) |
| Comprendre le design à implémenter | [V3 — Sentier de cartes](../design/v3-sentier-de-cartes.md) |
| Vérifier une décision produit | [Carte des décisions](../design/map/app-map.md) |
| Connaître la boucle V0 attendue | [Plan de boucle quotidienne](../v0-daily-loop-plan.md) |
| Travailler sur audio ou reconnaissance vocale | [Architecture STT/audio](../stt-improvement-plan.md) |
| Ajouter du contenu pédagogique | [Roadmap de contenu](../content-roadmap.md) |
| Écrire ou lancer des tests | [Inventaire des tests](../tests/README.md) |
| Installer et utiliser le projet | [Runbooks](../runbooks/README.md) |

## Navigation par domaine

- [Produit et décisions](01-produit-et-decisions.md)
- [Architecture et exploitation](02-architecture-et-exploitation.md)
- [Pédagogie et contenu](03-pedagogie-et-contenu.md)
- [Qualité et livraison](04-qualite-et-livraison.md)
- [Exception de rattrapage de main et audits séparés](../decisions/2026-11-28-main-integration-exception.md)
- [Revue par agents avant GitHub, CI seule sur main](../decisions/2026-12-01-review-before-github.md)
- [Tableau de revue vérifié par la CI sur chaque PR](../decisions/2026-12-05-review-table-gate.md)
- [Check du tableau de revue sur `pull_request`](../decisions/2026-12-05-review-table-pull-request.md)
- [Deux passes propres de suite sur 8, vérifiées par le script](../decisions/2026-12-08-two-clean-passes.md)
- [Périmètre de contenu V1 : six directions, exercices fixes, Niveau 0](../decisions/2026-11-29-v1-content-scope.md)
- [Mode quiz mains libres réintégré en V1](../decisions/2026-11-30-v1-hands-free-quiz.md)

## Règle de vérité

Une note historique peut expliquer *pourquoi* un choix a existé, mais seule une
spécification active et datée peut dire *quoi faire maintenant*. En cas de
manque ou de contradiction, arrêter l'interprétation et demander la décision
au propriétaire du produit ; puis consigner la réponse.
