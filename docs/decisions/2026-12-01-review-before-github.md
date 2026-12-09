---
status: accepted
date: 2026-12-01
owners:
  - Thomas
supersedes:
  - 2026-11-22-pr-validation-convergence.md # en partie : statut de convergence et approbation du bot
  - 2026-11-29-light-review-path.md
  - 2026-11-28-review-corrections-and-cycles.md # en partie : approbation admissible
  - 2026-11-30-codex-and-claude-review.md # en partie : statut pending, Codex obligatoire
  - 2026-11-28-main-integration-exception.md # en partie : approbation des PR suivantes
---

# Décision — revue par agents avant GitHub, CI seule sur `main`

> **Remplacée en partie** le 8 décembre 2026 par la
> [décision des deux passes propres](2026-12-08-two-clean-passes.md) : deux passes
> propres de suite sur la tête, huit verdicts chacune, vérifiées par le script.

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
  (« Codex non lancé ») et la PR peut fusionner sur les quatre verdicts Claude
  propres, comme la PR #32. Cette passe renonce à la seconde lecture par un
  autre moteur. Thomas lance la partie Codex quand il le souhaite : s'il
  l'annonce avant la fusion, l'auto-merge attend ses verdicts ; des constats
  Codex arrivés après la fusion donnent une PR de correction ciblée.

## Conséquences

- Une PR fusionne dès que la CI est verte, sans action de Thomas, par
  l'auto-merge activé par la session.
- Rien ne vérifie mécaniquement que la revue a eu lieu : la garantie repose sur
  la session qui prépare la PR et sur le compte rendu écrit dans la PR.
- Les checks requis viennent de `pr-validation.yml` et des scripts `tool/` tels
  que la PR les modifie. Sans approbation requise, tout compte ou jeton en
  écriture peut donc fusionner une PR qui affaiblit ses propres checks en les
  gardant verts. Seul LampeB a l'accès en écriture ; avant de l'étendre,
  Thomas doit rétablir une séparation (approbation requise ou CODEOWNERS sur
  `.github/`, `tool/`, `.codex/` et `.agents/`, par exemple).
- Les règles de la boucle (quatre profils, types de constats, passes, plafond
  par cycle) restent celles de la spécification. La numérotation `2k-1`/`2k`
  est gardée, itération Codex vide comprise, pour garder le plafond de dix
  passes par cycle.
- L'auto-merge est désactivé avant de pousser tout nouveau commit, mise à jour
  depuis `main` comprise, et réactivé seulement après convergence sur la
  nouvelle tête.

## Références

- [Validation des pull requests](../pr-validation.md)
- [Revue Codex et Claude](2026-11-30-codex-and-claude-review.md)
- [Chemin léger, remplacé](2026-11-29-light-review-path.md)
