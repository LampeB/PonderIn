---
status: accepted
date: 2026-12-09
owners: [Thomas]
supersedes: [2026-12-08-two-clean-passes.md] # en partie : les huit verdicts par passe deviennent les relecteurs exigés par les fichiers de la PR, sur Claude et Codex
---

# Décision — revue allégée : relecteurs selon la PR, rapports courts, Claude sur Sonnet

## Contexte

Le 9 décembre, Thomas avait presque épuisé ses tokens de la semaine. Le relevé
de la semaine du 5 au 9 décembre (environ 436 relectures Claude et 104 Codex
sur 22 PR, jusqu'à 15 passes pour la PR 112) montre que la plus grosse
dépense vient des fils très longs, qui relisent tout leur historique (260 000
à 330 000 tokens) à chaque action. Chaque passe ajoute huit rapports complets
à ce fil.

Thomas, le 9 décembre, sur les économies proposées : « 1 2, 3 et 5 mais pour
le 3 je propose qu'on adapte les relecteurs en fonction de ce que fait la PR,
si y a pas besoin de review de code alors pas de reviewer code ».

## Décision

1. **Relecteurs selon les fichiers de la PR.** Le script du check
   `PR / Review report` déduit les profils exigés des fichiers changés (noms
   avant et après un renommage), première règle qui s'applique :
   - `.github/`, `tool/`, `.codex/`, `.agents/`, `.claude/` : Qualité code,
     Correction/tests et Sécurité/livraison ;
   - `test/`, `patrol_test/`, `test_data/`, `integration_test/` : Qualité code et
     Correction/tests ;
   - `docs/` et tout autre fichier `.md` : Produit/contrat ;
   - tout autre fichier (code de l'app, données, configuration) : les quatre.

   La PR exige l'union de ces profils, chacun sur Claude **et** sur Codex.
   Sans liste de fichiers (ou si GitHub ne la donne pas en entier), les quatre
   sont exigés. La règle des deux passes propres de suite sur la tête, le
   plafond de dix passes et le cycle unique ne changent pas. La session lance
   les profils qu'affiche `python3 tool/check_review_report.py --required-for
   <liste>` ; avec `--short`, la même commande donne le troisième argument du
   lanceur Codex (`pc,cq,ct,sd`). Un profil ajouté par un commit suivant
   porte `n/a` dans les passes antérieures, jamais dans les deux dernières.
2. **Rapports courts.** Chaque relecteur rend seulement le format de verdict,
   resserré : Bloquants et Importants en entier, une ligne par Suggestion, une
   ligne pour les zones examinées et une pour les limites, sans résumé du
   diff. La session Remote Control ne renvoie que le décompte, le verdict et
   le texte des Bloquants et Importants.
3. **Relecteurs Claude sur Sonnet.** Les sous-agents de relecture Claude
   tournent sur le modèle Sonnet ; la session qui écrit le code garde son
   modèle.
4. **Un fil neuf par PR** (côté coordinateur, sans code) : après chaque
   fusion, le fil se ferme et la PR suivante part d'un fil neuf avec une note
   de passage courte.

## Conséquences

- Une PR de docs seules se relit avec deux relecteurs (Produit/contrat sur
  Claude et Codex) au lieu de huit ; une PR d'outils avec six.
- Un relecteur présent dans le tableau sans être exigé est vérifié comme les
  autres : un Bloquant ou un Important y bloque aussi la fusion.
- Limite connue : les étapes du workflow viennent de la PR (voir
  [la décision du 5 décembre](2026-12-05-review-table-pull-request.md)) ; une
  PR qui toucherait l'étape qui liste les fichiers passe de toute façon par
  `.github/`, donc par trois relecteurs.
- La règle n° 6 des instructions du projet (« 8 verdicts ») est reformulée
  après la fusion.
