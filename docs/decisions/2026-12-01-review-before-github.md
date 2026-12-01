---
status: accepted
date: 2026-12-01
owners:
  - Thomas
supersedes:
  - 2026-11-22-pr-validation-convergence.md # en partie : statut de convergence et approbation du bot
  - 2026-11-29-light-review-path.md
---

# Décision — revue par agents avant GitHub, CI seule sur `main`

## Contexte

Depuis le 30 novembre, `main` exigeait, en plus des huit checks CI, le statut
`PR / Independent agent reviews`. Ce statut devait être publié par Thomas avec
son propre accès, puis un workflow manuel (`approve-validated-pr`) vérifiait
une preuve JSON et publiait une approbation. Les sessions d'agents ne peuvent
pas publier ce statut : chaque PR attendait donc une action de Thomas. Comme
la protection demande zéro approbation, l'approbation du bot ne bloquait rien.
Le chemin léger du 29 novembre reposait sur ce même bot et devait être retiré
(décision de Thomas du 30 novembre). Les PR #33 et #34, qui durcissaient ce
bot, sont fermées.

Codex et Claude ne peuvent pas relire une PR depuis GitHub sans y installer
des secrets et des workflows payants.

## Décision

Le 1er décembre 2026, Thomas décide :

- **La boucle des quatre relecteurs se fait avant GitHub**, dans la session
  qui prépare la PR, selon [la spécification](../pr-validation.md). Son
  résultat (profils, commit relu, verdicts, constats) est écrit dans le corps
  de la PR, en clair.
- **GitHub ne vérifie que la CI** : les huit checks, la branche à jour,
  les conversations résolues, les commits signés, sans force-push ni
  suppression de `main`. Le statut `PR / Independent agent reviews` n'est
  plus requis ; il a été retiré du ruleset de `main` le 1er décembre.
- **Le workflow `approve-validated-pr`, son script et ses tests sont
  supprimés**, avec le chemin léger et les attestations `reviews-v2:`,
  `light-v1:` et `integration-v1:`.
- Une session Claude seule ne peut pas lancer Codex : elle l'écrit dans la PR
  (« Codex non lancé »). La partie Codex est faite quand Thomas la lance.

## Conséquences

- Une PR fusionne dès que la CI est verte, sans action de Thomas, par
  l'auto-merge activé par la session.
- Rien ne vérifie mécaniquement que la revue a eu lieu : la garantie repose sur
  la session qui prépare la PR et sur le compte rendu écrit dans la PR.
- Les règles de la boucle (quatre profils, types de constats, passes, plafond
  par cycle) restent celles de la spécification.

## Références

- [Validation des pull requests](../pr-validation.md)
- [Revue Codex et Claude](2026-11-30-codex-and-claude-review.md)
- [Chemin léger, remplacé](2026-11-29-light-review-path.md)
