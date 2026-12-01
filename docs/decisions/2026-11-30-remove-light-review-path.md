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
- Le nouveau script compare son SHA à la tête de `main` au début de la
  validation et revérifie la tête avant de publier une approbation. Il ne
  réutilise qu'une approbation Actions liée au même SHA et à l'empreinte de la
  preuve courante, après les contrôles finaux de fraîcheur. Une relance charge
  le script de son lancement initial, même après la bascule.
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

## Vérification de transition pour PON-1

Inventaire contrôlé le 1er décembre 2026 via l'API GitHub sur `main` à
`193a77dfd45146a0dd838b22e708c3ce52def616`. À actualiser juste avant la
bascule, puis consigner la date et les résultats dans la PR de remplacement.

- Les PR ouvertes vers `main` étaient les nº 4 (`a856900`), 32 (`97ab44e`),
  33 (`c67b403`) et 34 (`5f9021c`). Leur description ne
  portait aucun marqueur de preuve reconnu. Aucune revue GitHub ni aucun
  statut de commit n'était présent sur leurs têtes. Aucun statut n'était
  présent non plus sur le premier SHA de la PR nº 33, `6db3fb4`.
- Le [lancement 46324868222](https://github.com/LampeB/PonderIn/actions/runs/46324868222)
  visait la PR nº 22 à `6f78d11f0310ec10adeb3de69d30c82e53929101`.
  Le [lancement 46327378748](https://github.com/LampeB/PonderIn/actions/runs/46327378748)
  visait la PR nº 20 à `d8de7509c7bae173f88434c88e096421e63b75f5`.
  Les deux PR sont fusionnées. Pour chacune, le statut réussi `reviews-v2:`
  et l'approbation Actions portent la même empreinte. Ce sont les deux seuls
  lancements du workflow permanent. Leurs scripts précèdent le chemin léger.
- Le [bootstrap 46167058677](https://github.com/LampeB/PonderIn/actions/runs/46167058677)
  visait la PR nº 2 à `45115d9e85842c6c5d2454cffced2bf5a524bf82`. Elle
  est fusionnée, son statut réussi `integration-v1:` et son approbation
  concordent et son ref de bootstrap a été supprimé.
- Si l'un de ces trois lancements est relancé, le contrôle d'ouverture de la PR du
  script d'origine reste applicable. Le nouveau garde est exécuté seulement
  lorsque le nouveau script est chargé. Les anciens statuts et approbations
  restent dans l'historique GitHub.

Avant la fusion de la PR nº 34, le workflow permanent charge le script de
l'ancien `main`. Consigner l'identifiant et la tentative du lancement qui
l'approuve, les SHA complets de tête et de base et l'empreinte `reviews-v2:`
de la preuve complète. Vérifier que le lancement a réussi et que son
approbation correspond à cette tête et à cette empreinte.

Suspendre la bascule si un autre lancement ancien, y compris en file ou en
cours, vise une PR ouverte, ou si une PR ouverte conserve une preuve ou une
approbation allégée. Faire retirer la preuve ou annuler l'approbation par le
propriétaire, puis consigner le traitement. Pour chaque PR ouverte, relever
aussi le dernier statut `PR / Independent agent reviews` sur le SHA courant.
Si ce statut est un succès `light-v1:`, suspendre la bascule même si la preuve
a disparu. Le propriétaire publie un `pending` dans le même contexte sur ce
SHA. Relire le statut effectif et consigner le traitement avant de reprendre.
Après fusion, confirmer que la PR nº 34 est fusionnée et répéter l'inventaire
des anciens lancements, preuves, statuts et approbations des PR ouvertes.

## Protection de main et approbation automatisée

Le 1er décembre 2026, pour la reprise de PON-1, Thomas a retenu un circuit sans
approbation humaine puisque le mainteneur unique ne peut pas approuver sa
propre PR. Cette décision précise la règle d'approbation du 27 novembre :
la fusion exige la revue Codex et Claude, la CI, l'attestation de convergence
et l'approbation automatisée sur la tête courante. Le seuil distant constaté
est zéro. Le format `reviews-v2:` du bot vérifie huit rapports et
l'attestation du propriétaire.

Le ruleset actif `28388365` exige le contexte `PR / Independent agent reviews`
avec `integration_id: null`. GitHub accepte donc ce contexte de toute source
autorisée à écrire des statuts. Le seuil d'approbations n'oblige pas GitHub à
attendre la revue du bot.

### Modification distante proposée

Cette proposition reste à valider séparément. Le propriétaire atteste
dans `PR / Independent agent reviews`, que lit le bot. Une GitHub App dédiée
publie dans un contexte distinct, `PR / Validated agent reviews`, après avoir
vérifié la preuve, la CI et l'approbation du workflow permanent pour la tête
et la base courantes. Remplacer dans le ruleset l'entrée du premier contexte
par le second, avec l'identifiant numérique de l'App comme `integration_id`.
L'identité de publication doit rester hors de portée des workflows de PR. Pour
prouver la provenance de l'approbation, l'App doit la relier à une exécution
réussie du workflow permanent, déclenchée par le propriétaire sur `main`
pour le numéro de PR et le SHA examinés, avec le validateur de la base
courante. L'auteur GitHub Actions et le corps de la revue seuls sont
insuffisants.

Avant activation, vérifier sur une branche de validation qu'un succès homonyme
d'une autre identité laisse la fusion bloquée et que le succès de l'App la
débloque après l'approbation. Vérifier aussi qu'une revue homonyme d'un autre
workflow ne permet pas de publier le succès de l'App. Vérifier la relance du bot, le retrait
du succès si la preuve change ou si l'approbation est annulée, et le blocage
quand la tête ou la base avance. Voir les
[règles GitHub de statut requis](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/available-rules-for-rulesets).

## Références

- [Validation des pull requests](../pr-validation.md)
- [Décision remplacée](2026-11-29-light-review-path.md)
