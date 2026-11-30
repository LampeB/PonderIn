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

- `tool/approve_validated_pr.py` et ses tests ne connaissent plus la preuve
  `ponderin-light-review` ni l'attestation `light-v1:` : une telle preuve est
  refusée.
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
