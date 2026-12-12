# Documentation Ponderin

Ce dossier est la base de connaissances active du projet. Chaque note doit
indiquer une décision applicable, une règle vérifiable ou une procédure
exécutable ; Git conserve l'historique des versions retirées.

## Commencer ici

1. [État actuel du projet](../PROJECT_STATUS.md) — périmètre livré, écarts
   connus et prochaines étapes, mis à jour après chaque lot significatif.
2. [V3 — Sentier de cartes](design/v3-sentier-de-cartes.md) — référence
   d'implémentation de la slice V3 et de ses limites actuelles.
3. [Carte des décisions](design/map/app-map.md) — les décisions produit
   validées, proposées ou encore ouvertes.
4. [Tests](tests/README.md) et [guide d'écriture](tests/writing-tests.md) — inventaire,
   commandes et règles de test. [`TESTS.md`](../TESTS.md) à la racine en est
   la synthèse pour les visiteurs ; ces pages font foi en cas d'écart.
5. [Installation et règles du dépôt](SETUP.md) — prérequis, commandes,
   visite du dépôt et règles de travail ; le [README](../README.md) racine
   présente le produit.

## Base de connaissances Obsidian

Le dépôt est aussi un vault Obsidian versionné : ouvrir sa racine dans Obsidian,
puis commencer par [la base de connaissances](knowledge-base/00-Accueil.md).
Elle organise les sources existantes sans créer une copie concurrente de la
documentation. Les décisions durables sont consignées dans
[`decisions/`](decisions/README.md) ; les procédures de poste et de livraison
dans [`runbooks/`](runbooks/README.md).

Les tickets et leur avancement restent dans le tableau
[Notion — VocabApp — Tasks](https://app.notion.com/p/f2af1e16ae5e41468d600fd8a98fa0b9).
Obsidian/Git portent les spécifications ; GitHub porte le code, les PR et la CI.
Les plans [V1](plans/2026-11-29-offline-v1.md),
[V2](plans/2026-11-29-accounts-ai-v2.md) et
[V3](plans/2026-11-29-subscriptions-v3.md) relient ces sources
et décrivent les lots à exécuter et les décisions encore ouvertes.

## Spécifications actives

| Sujet | Document |
| --- | --- |
| Périmètre des livraisons V1 hors ligne, V2 comptes/IA, V3 abonnements | [release-roadmap.md](release-roadmap.md) |
| Lots V1, dépendances, décisions ouvertes et critères de validation | [Plan de réalisation V1](plans/2026-11-29-offline-v1.md) |
| Retour des comptes et de l'IA, options de synchronisation/voix et coût | [Plan de réalisation V2](plans/2026-11-29-accounts-ai-v2.md) |
| Offres, droits, achats, quotas et recette sandbox | [Plan de réalisation V3](plans/2026-11-29-subscriptions-v3.md) |
| Tests mesurés par comportement, contrôle CI et lots à venir | [Plan de tests par comportement](plans/2026-12-02-tests-by-behaviour.md) · [90 % des comportements couverts](plans/2026-12-06-behaviour-coverage-90.md) · [revalidations](plans/2026-12-07-revalidations.md) · [pyramide, lots 0 à 3](plans/2026-11-30-test-pyramid.md) |
| Pyramides front + back, objectifs et planchers par étage | [Plan front + back](plans/2026-12-02-test-pyramid-front-back.md) |
| Tableau de bord des tests : rapport JSON par niveau, page, publication de nuit, widgets et thèmes | [Plan du tableau de bord](plans/2026-12-04-test-dashboard.md) · [widgets](plans/2026-12-05-dashboard-widgets.md) · [widgets génériques](plans/2026-12-05-dashboard-generic-widgets.md) · [comme l'exemple](plans/2026-12-05-dashboard-example-look.md) |
| Retours d'audit classés par livraison | [audit et tri](audits/2026-11-28-release-triage.md) |
| Boucle V0 complète et critères de sortie | [v0-daily-loop-plan.md](v0-daily-loop-plan.md) |
| Interaction : plongée, flashcards, popups, scroll | [interaction-language.md](design/map/interaction-language.md) |
| Prérequis de leçons | [flux Leçons](design/map/grammar-flow.md) · [flux vocabulaire](design/map/vocab-flow.md) |
| Contenu et génération | [content-roadmap.md](content-roadmap.md) · [seed-content-authoring.md](seed-content-authoring.md) |
| Architecture voix/audio | [stt-improvement-plan.md](stt-improvement-plan.md) |
| Persistance et synchronisation | [synchronization.md](synchronization.md) |
| Comportements V1 et leurs tests | [behaviours.md](tests/behaviours.md) · [test-scenarios.md](tests/test-scenarios.md) |
| Validation des pull requests | [pr-validation.md](pr-validation.md) |
| Écran admin caché des builds de test (debug, recette) | [test-tools.md](test-tools.md) |

## Règle d'entretien

Un changement qui modifie une règle produit, une route de la slice V3, une
source de vérité design, une architecture voix/audio ou la CI doit mettre à
jour le document canonique concerné, et `PROJECT_STATUS.md` lorsqu'il modifie
l'état réellement livré ou les priorités, dans le même commit.

Le hook versionné décrit dans [Documentation et commits](runbooks/documentation-et-commits.md)
vérifie automatiquement qu'un changement applicatif/configuration est accompagné
d'une mise à jour documentaire et que les liens Markdown préparés sont valides.
