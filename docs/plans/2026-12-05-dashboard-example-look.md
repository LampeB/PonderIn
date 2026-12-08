# Plan — le tableau de bord des tests comme l'exemple de Thomas

**Lot 1 validé par Thomas le 5 décembre 2026** (choix « Lot 1 seulement
d'abord »). Thomas a fourni un tableau de bord d'exemple (« Nightly QA
Health » : HTML, `dashboard.css`, `themes.css`, `dashboard.js`, `board.js`,
`trend.js`, `seasons.js` et sa recette). La page de
[`tool/test_dashboard.py`](../../tool/test_dashboard.py) doit s'en
rapprocher. Il juge le résultat de chaque lot avant le suivant.

Une PR à la fois, revue par quatre relecteurs. La page est en anglais (lot
« Anglais » ci-dessous), elle reste lisible sans JavaScript, les messages d'échec E2E ne sont jamais
publiés. Le code de l'app n'est pas touché.

## Lots

1. **Socle visuel** — les feuilles de l'exemple reprises telles quelles
   (`tool/test_dashboard_example.css` = `dashboard.css`,
   `tool/test_dashboard_themes.css` = `themes.css` sans les thèmes secrets),
   l'en-tête de l'exemple (sur-titre, titre, nuit, lancement, heure de
   génération, « Personnaliser » et menu « Affichage » avec les thèmes par
   groupes), les tuiles KPI au-dessus des onglets (taux de réussite avec sa
   barre et son écart, passés, échoués, ignorés, chroniques, comportements
   vérifiés, risque élevé sans test) et les onglets en pastilles avec le lien
   vers le lancement CI. Comme dans l'exemple, clair et sombre passent par
   `data-theme`, un thème nommé par `data-palette` sur sa base. Nos propres
   variables (`OWN_VARS`) gardent un contraste de 4,5:1 pour le texte. Les
   tuiles quittent la disposition de départ (`RETIRED`) : une disposition
   enregistrée garde les siennes, un bloc « Chiffre » en remet. **Livré.**
2. **Tendance** — reprendre `trend.js` (survol, périodes, plage libre,
   empilement).
3. **Tableau de blocs** — reprendre `board.js` avec les nuits en JSON dans la
   page ; ses blocs, plus les nôtres (Pyramide, couverture). Une disposition
   enregistrée est reprise.
4. **Échecs et non exécutés** — pastilles, bande des 7 nuits, commande de
   relance, « Analyser avec Claude » (sans publier les messages E2E), section
   Non exécutés.
5. **Confort** — thèmes secrets et décorations saisonnières (`seasons.js`).

**Lot « Anglais »**, entre les lots 1 et 2 — validé par Thomas le 5 décembre
2026 (choix « Lot à part, juste après PR 95 ») : la page sert à postuler à des
offres internationales, donc tout son texte passe en anglais (en-tête, tuiles,
onglets, blocs, réglages, notes, nombres et dates à l'anglaise, script de
personnalisation). Les noms des fonctionnalités et des comportements viennent
du catalogue `docs/tests/behaviours.md` et restent en français, marqués
`lang="fr"`. Un test vérifie qu'aucun mot français ne reste ailleurs. Les lots
suivants écrivent leur texte en anglais. **Livré.**

**Lot « Barre empilée »**, après le lot « Anglais » — demandé et validé par
Thomas le 6 décembre 2026 (choix « Le plus bas de la pyramide ») : le tableau
« Coverage by feature and level » montre une seule barre par ligne, ses
segments empilés dans l'ordre de la pyramide (Unit en jaune, Integration en
vert, etc., avec une légende), puis « n / N ». Un comportement compte une
seule fois, au niveau le plus bas qui le teste : un test plus haut ne fait que
revalider ce qu'on ne peut pas valider plus bas, et une revalidation ne compte
pas dans les mesures (règle de Thomas). Le marquage de ces revalidations
dans le catalogue suit le [plan des revalidations](2026-12-07-revalidations.md).
Précisé le 8 décembre : un test plus haut qui prouve une autre partie compte. **Livré.**
