---
status: accepted
date: 2026-11-30
owners:
  - Thomas
supersedes: []
---

# Décision — chaque PR est relue par Codex et par Claude

> **Remplacée en partie** le 8 décembre 2026 par la
> [décision des deux passes propres](2026-12-08-two-clean-passes.md) : deux passes
> propres de suite sur la tête, huit verdicts chacune, vérifiées par le script.

> **Remplacée en partie** le 1er décembre 2026 par la
> [revue avant GitHub](2026-12-01-review-before-github.md) : le statut `pending` et le bot
> d'approbation sont retirés, et une PR peut fusionner sur une relecture Claude
> seule quand Codex n'est pas lancé. Le suivi « imposer le moteur dans le bot »
> est sans objet.

## Contexte

Le protocole de validation exigeait quatre relecteurs Codex et **deux verdicts
propres consécutifs** de chacun sur le même commit. Thomas veut que les PR
passent après une validation croisée par deux moteurs, Codex et Claude, plutôt
que par deux lectures successives du même moteur. Les deux moteurs relèvent des
constats complémentaires, et les lectures parallèles raccourcissent la durée
d'une passe et répartissent la consommation entre deux abonnements.

## Décision

Pour toute PR du protocole général, une **passe** comporte huit verdicts sur le
même commit, lancés en parallèle : les quatre profils de `.codex/agents/` sur
Codex, puis les mêmes quatre profils sur Claude. La seconde lecture indépendante
exigée par la décision du 28 novembre est celle du second moteur ; cette
décision **remplace**, pour le protocole général seulement, la règle « deux
verdicts propres consécutifs par relecteur sur le même moteur » de
[2026-11-28-review-corrections-and-cycles.md](2026-11-28-review-corrections-and-cycles.md).
Les autres règles de cette décision (cycles numérotés, plafond de 20 itérations,
correction unique et renforcée) restent en vigueur.

- Les huit verdicts sont consolidés avant tout correctif, puis un seul lot de
  corrections est fait ; un nouveau commit relance une passe complète.
- Pour rester compatible avec la preuve vérifiée par le bot, la passe `k`
  enregistre l'itération `2k-1` pour Codex et `2k` pour Claude. Le plafond de 20
  itérations correspond donc à 10 passes.
- Le moteur se consigne dans l'`instance_id` (`codex/` ou `claude/`) et dans
  `report_text`, jamais dans un champ propre : le bot refuse les champs inconnus.
- La partie Claude exige un orchestrateur capable de lancer des sous-agents
  Claude. Sinon le statut reste `pending`.
- La voie d'exception de la PR nº 2 reste régie par sa propre décision.

## Conséquences

- `docs/pr-validation.md` et le skill `pr-validation` décrivent ce protocole.
- Le bot d'approbation vérifie huit rapports sur deux itérations consécutives,
  pas le moteur : l'exigence Claude est tenue par l'orchestrateur et n'est pas
  appliquée mécaniquement. L'imposer dans `tool/approve_validated_pr.py` (supprimé le 1er décembre 2026, voir [la revue avant GitHub](2026-12-01-review-before-github.md)), avec
  ses tests, est un suivi à décider séparément.
- Les instances Claude ne reprennent pas le modèle indiqué dans le profil Codex ;
  leur lecture seule repose sur la consigne.
- Le chemin léger de la PR nº 9 n'est pas fusionné et n'est pas utilisé.

## Références

- [Validation des pull requests](../pr-validation.md), section « Revue Codex et
  Claude ».
- [Skill de validation](../../.agents/skills/pr-validation/SKILL.md).
- [Décision du 28 novembre](2026-11-28-review-corrections-and-cycles.md).
