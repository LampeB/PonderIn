---
status: accepted
date: 2026-11-30
owners:
  - Thomas
supersedes:
  - 2026-11-29-light-review-path.md
---

# Décision — retrait du chemin léger de revue

## Contexte

Le chemin léger du 29 novembre permettait une relecture unique pour une PR de
documentation ou de suppression pure. Thomas le voulait **temporaire**, pour le
nettoyage avant la V1. Il est arrivé sur `main` avec la PR nº 9 sans aucune date
de fin : le bot l'acceptait pour toute PR éligible.

## Décision

Le chemin léger est retiré dès maintenant. Toute PR suit la boucle générale :
huit verdicts propres (les quatre profils sur Codex et sur Claude), sauf
contre-indication explicite de Thomas, consignée par une nouvelle décision.
L'exception propre à la PR nº 2 reste régie par sa décision.

## Conséquences

- `tool/approve_validated_pr.py` ne connaît plus la preuve
  `ponderin-light-review` ni l'attestation `light-v1:` : elles ne peuvent plus
  autoriser une approbation, et un test le vérifie.
- Le bot refuse de s'exécuter si le commit de son script n'est plus la tête de
  `main`, et ne réutilise une approbation que si elle porte l'empreinte de la
  preuve courante.
- **Transition, vérifiée le 30 novembre avant fusion :** aucune PR ouverte ne
  portait de statut `light-v1:` ni d'approbation. Les deux seules exécutions
  existantes du workflow d'approbation visaient les PR nº 20 et nº 22, déjà
  fusionnées : les relancer échoue, la PR n'étant plus ouverte.
- La consigne de classer Important toute modification d'instructions sur les
  secrets, les fichiers d'environnement, les identifiants ou le build de release
  était propre au relecteur unique, qui couvrait seul tous les sujets. Dans la
  boucle générale, le profil `pr_security_delivery_reviewer` couvre les secrets,
  les permissions, le build et la livraison, avec la sévérité que justifie le
  risque.
- La spécification, le skill `pr-validation` et les deux profils de relecteurs
  concernés ne décrivent plus ce chemin.
- Les règles des 22 et 28 novembre que cette décision de chemin léger
  remplaçait en partie s'appliquent de nouveau à toutes les PR, telles que
  complétées par la
  [relecture Codex et Claude](2026-11-30-codex-and-claude-review.md). La mention
  de cette dernière selon laquelle la PR nº 9 n'était pas fusionnée décrit
  l'état au moment de sa rédaction.
- Pour le réintroduire, il faudra une nouvelle décision, qui traite aussi les
  suppressions de code utilisé par les suites E2E, que la CI de PR ne lance pas,
  et la liste des documents de référence protégés.

## Références

- [Validation des pull requests](../pr-validation.md)
- [Décision remplacée](2026-11-29-light-review-path.md)
