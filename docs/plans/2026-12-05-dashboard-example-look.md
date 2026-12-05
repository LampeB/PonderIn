# Plan — le tableau de bord des tests comme l'exemple de Thomas

**Lot 1 validé par Thomas le 5 décembre 2026** (choix « Lot 1 seulement
d'abord »). Thomas a fourni un tableau de bord d'exemple (« Nightly QA
Health » : HTML, `dashboard.css`, `themes.css`, `dashboard.js`, `board.js`,
`trend.js`, `seasons.js` et sa recette). La page de
[`tool/test_dashboard.py`](../../tool/test_dashboard.py) doit s'en
rapprocher. Il juge le résultat de chaque lot avant le suivant.

Une PR à la fois, revue par quatre relecteurs. Le texte reste en français, la
page reste lisible sans JavaScript, les messages d'échec E2E ne sont jamais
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
