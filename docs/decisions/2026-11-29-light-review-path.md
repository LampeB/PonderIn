---
status: superseded
date: 2026-11-29
owners:
  - Thomas
supersedes:
  - 2026-11-22-pr-validation-convergence.md # en partie : PR éligibles au chemin léger
  - 2026-11-28-review-corrections-and-cycles.md # en partie : PR éligibles au chemin léger
---

# Décision — chemin léger pour les PR de documentation et de suppression

> **Historique.** Cette décision est remplacée par la
> [revue avant GitHub](2026-12-01-review-before-github.md) du 1er décembre :
> le chemin léger et le bot qui le vérifiait sont retirés. Elle ne s'applique
> plus à aucune PR.

## Contexte

Le nettoyage du dépôt avant la V1 se découpe en petites PR : documentation
déplacée ou marquée historique, maquettes et journaux de revue retirés,
fichiers Dart morts supprimés. Le sas général de
[validation des PR](../pr-validation.md) exige quatre relecteurs et deux
passes propres consécutives sur le même commit. La PR nº 2 n'a pas convergé en
trente passes (deux cycles, le second clos après dix passes). Appliquer ce sas à chaque PR de ménage coûte beaucoup pour un
risque faible, que la CI couvre en partie : analyse, tests, politique de
chemins et liens des seuls fichiers Markdown modifiés.

## Décision

Le 29 novembre 2026, Thomas choisit un **chemin léger** pour les PR dont
chaque fichier modifié est :

- de la documentation : `README.md`, `PROJECT_STATUS.md` ou `TESTS.md` à la
  racine, ou un fichier sous `docs/`. Un ajout ou une modification sous `docs/`
  n'est éligible que pour du Markdown ou une image (`.md`, `.png`, `.jpg`,
  `.jpeg`, `.gif`, `.webp`) ; les autres formats (HTML, SVG, scripts) ne le sont
  qu'en suppression. Restent exclus, y compris en suppression et sans tenir
  compte de la casse : `docs/decisions/`, `docs/runbooks/`, `docs/nightly-e2e.md`,
  `docs/pr-validation.md`, tout chemin non ASCII, tout fichier d'instructions
  d'agent où qu'il soit (tout nom commençant par `agents`, `claude` ou
  `gemini`, ce qui écarte aussi par prudence des noms voisins), `CODEOWNERS`,
  `CNAME` et tout chemin dont un segment commence par `_` ou `.` (configuration
  Jekyll et Pages) ;
- ou une suppression pure sous `lib/`, `test/` ou `test_data/`. `patrol_test/`
  reste au sas général, car ses suites sont câblées par `tool/e2e/` sans
  vérification en PR ; les tests de la barrière de validité des contenus seedés (`test/seed/`,
  `test/unit/grammar/`, `test/integration/seed_starter_lists_test.dart`, voir le
  skill seed-content), `test/fixtures/` et `test/helpers/` aussi.

Une telle PR demande **une seule relecture indépendante propre** au lieu de
quatre profils et deux passes. Les huit checks CI obligatoires, les
conversations résolues, le statut du propriétaire et l'approbation du bot
restent exigés. Le bot vérifie lui-même la liste des fichiers ; la PR ne
déclare pas son éligibilité.

Le relecteur unique est `pr_product_contract_reviewer` pour une PR qui ne
contient que de la documentation, et `pr_correctness_tests_reviewer` dès
qu'une suppression sous `lib/`, `test/` ou `test_data/` est
présente ; il vérifie alors aussi la vérité de la documentation modifiée. Le
profil employé est inscrit dans la preuve, et le bot refuse un profil qui ne
correspond pas à la liste des fichiers. Quel que soit son profil, il cherche
dans tout le dépôt (`git grep`), y compris dans les documents de gouvernance,
les liens et chemins cités qui visent chaque fichier supprimé ou renommé, et
rend un Important s'il en reste ; une référence dans un document exclu du
chemin léger se corrige d'abord par une PR au sas général. Le plafond de
vingt relectures par cycle et l'arrêt pour décision humaine s'appliquent
aussi ; chaque relecture non propre est citée dans le corps de PR, hors du
commentaire de preuve ; le bot ne vérifie pas ce plafond, qui repose sur
l'attestation du propriétaire. Le relecteur lit `AGENTS.md`, `PROJECT_STATUS.md`
et les documents de référence dans leur version de base (`origin/main`) ; leur
version de tête n'est que le diff sous revue. Il rend un Important pour toute
modification d'instructions sur les secrets, les fichiers d'environnement, les
identifiants ou le build de release, quel que soit le fichier. Ces missions sont écrites dans les
profils versionnés `.codex/agents/pr-correctness-tests-reviewer.toml` et
`.codex/agents/pr-product-contract-reviewer.toml`.

Cette décision remplace partiellement la
[décision de convergence du 22 novembre](2026-11-22-pr-validation-convergence.md)
et la [décision du 28 novembre sur les corrections et cycles](2026-11-28-review-corrections-and-cycles.md) :
la règle des quatre verdicts sur le même SHA et des deux passes propres
consécutives ne s'applique plus aux PR éligibles au chemin léger. Elle reste
entière pour toutes les autres.

Tout autre changement (code modifié ou ajouté, configuration, CI, outillage,
migrations, contenus seedés, profils d'agents, gouvernance) suit le sas
général.

## Conséquences

- `tool/approve_validated_pr.py` (supprimé le 1er décembre 2026, voir [la revue avant GitHub](2026-12-01-review-before-github.md)) accepte une preuve `ponderin-light-review`
  attestée par un statut `light-v1:` et refuse toute PR dont un fichier sort
  du périmètre.
- Une PR de ménage qui doit aussi modifier une ligne de code (un import, une
  route) n'est pas éligible : la séparer, ou passer par le sas général.
- Cette PR, qui change l'outillage du sas, suit elle-même le sas général.
- Risque accepté : supprimer un test sous `test/` ne casse
  la CI que si un workflow le cite ou si la couverture passe sous son plancher.
  Le relecteur correction et tests doit donc confirmer, pour chaque test
  supprimé, que le comportement couvert a disparu avec le code supprimé ou
  reste couvert ailleurs ; sinon il rend un constat Important.
- Risque accepté : des documents sous `docs/` que les profils de relecteurs ou
  les skills citent comme référence (liste non exhaustive : `PROJECT_STATUS.md`,
  `README.md`, `docs/README.md`, `docs/tests/writing-tests.md`,
  `docs/seed-content-authoring.md`, `docs/content-roadmap.md`) restent
  éligibles. Une PR légère qui les modifie change donc les critères de revue
  futurs ; le relecteur unique, quel que soit son profil, le signale comme
  Important s'il y voit un changement de règle plutôt qu'une mise à jour
  factuelle.
- Risque accepté : le garde de documentation de la CI ne relit que les
  Markdown modifiés ; un lien entrant vers un fichier supprimé ou renommé,
  depuis un document inchangé, ne casse aucun check. Seule la recherche du
  relecteur unique le détecte.

## Références

- [Validation des pull requests](../pr-validation.md)
- [Convergence des revues](2026-11-22-pr-validation-convergence.md)
- [Corrections et cycles de revue](2026-11-28-review-corrections-and-cycles.md)
- `tool/approve_validated_pr.py`, `tool/test_approve_validated_pr.py` (supprimé le 1er décembre 2026, voir [la revue avant GitHub](2026-12-01-review-before-github.md))
