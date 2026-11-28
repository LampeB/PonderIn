---
status: accepted
date: 2026-11-28
owners:
  - Thomas
supersedes: []
---

# Livraison progressive : V1 hors ligne, V2 comptes/IA, V3 abonnements

## Décision utilisateur

La première version vise une application **100 % hors ligne**, sans IA, TTS,
STT, exercices adaptatifs, système social, abonnement, compte ou connexion.
Thomas précise que **FSRS est conservé pour la répétition espacée** : son
adaptation locale des dates de révision ne constitue pas l'exercice adaptatif
exclu de cette version.

La V2 réintroduit les comptes et l'IA. La V3 ajoute les niveaux d'abonnement.
Le retour du social n'est pas décidé. Le détail du retour TTS/STT et des
exercices adaptatifs doit être cadré par lots, sans réactiver automatiquement
tout l'ancien périmètre.

La [roadmap de livraison](../release-roadmap.md) porte le nouveau contrat de
périmètre. Elle remplace l'ancienne boucle V0 comme liste des conditions de
sortie de la première version. Les spécifications pédagogiques et techniques
existantes restent les références du comportement conservé ou du code actuel.
Les noms V1/V2/V3 désignent ici les livraisons produit, indépendamment de la
direction artistique également appelée V3.

## Conséquences

La V1 doit fonctionner dès sa première ouverture sans réseau et sans identité
distante. Il faut découpler les données locales, le seeding et la progression
des providers Auth, pas seulement masquer des commandes. Les ressources
requises doivent être disponibles localement et les fonctionnalités exclues
ne doivent pas démarrer de SDK, de téléchargement ou de demande de microphone.

Les listes et la progression existantes doivent être préservées pendant ce
découplage. L'association ultérieure à un compte V2 demande une migration
explicite, sans fusion automatique de données appartenant à des comptes
différents. La forme de l'identité locale et cette migration restent à
spécifier avant leur implémentation.

Les retours d'audit ne sont pas effacés ni déclarés corrigés : les problèmes
des fonctions reportées sont rattachés à leur réintroduction. Les corrections
du noyau local restent à traiter pour la V1. Aucun code applicatif n'est
modifié par cette décision.

## Références

- [Roadmap de livraison](../release-roadmap.md)
- [Tri des retours d'audit](../audits/2026-11-28-release-triage.md)
- [État actuel](../../PROJECT_STATUS.md)
- [Ancienne cible de boucle V0](../v0-daily-loop-plan.md)
