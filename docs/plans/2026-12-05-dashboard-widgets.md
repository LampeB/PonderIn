# Plan — tableau de bord des tests modulaire

**Validé par Thomas le 5 décembre 2026** (choix « Widgets d'abord »). Suite du
[plan du tableau de bord](2026-12-04-test-dashboard.md), dont la page est
publiée chaque nuit. Thomas veut une page à widgets, comme un tableau de bord
Confluence, et un tableau de couverture par fonctionnalité et par niveau de la
pyramide. Il a fourni les fichiers de son propre tableau de bord (`board.js`,
`themes.css`), joints au fil du projet et non versés au dépôt : le lot A en
reprend ce qu'il garde.

Trois lots, une PR à la fois ; chaque lot ne démarre qu'après la fusion du
précédent. La session s'arrête et prévient Thomas si un lot échoue ou sort du
plan. Le code de l'app n'est pas touché.

## Lots

A. **Widgets et thèmes** — la vue d'ensemble devient un tableau de blocs. Le
   bouton « Personnaliser » permet d'ajouter et de retirer un bloc, de le
   déplacer (glisser, flèches de rangée et de colonne), de choisir sa largeur
   (⅓, ½, ⅔, pleine), de le renommer, d'ajouter un espace vide et de revenir à
   la disposition de départ. Les tuiles deviennent un bloc. Un menu choisit le
   thème de couleurs : système, clair, sombre, Solarized clair et sombre,
   GitHub clair et sombre, Monokai, Dracula, Nord, Gruvbox, One Dark et
   contraste élevé. Disposition et thème sont gardés dans le navigateur
   (`localStorage`). Sans JavaScript, la page reste lisible dans la
   disposition de départ et les couleurs du système. Laissés de côté : les
   thèmes secrets et les décorations des fichiers fournis. Livré :
   `tool/test_dashboard_board.js` (inclus dans la page par
   `tool/test_dashboard.py`), testé par `tool/test_test_dashboard_board.mjs`.
B. **Couverture fonctionnalité × niveau** — un bloc : une ligne par
   fonctionnalité du [catalogue](../tests/behaviours.md), une colonne par
   niveau (Unitaire, Widget, Intégration, Flow, E2E, Golden). Chaque case
   donne « n / N » et le pourcentage, avec la méthode dans l'en-tête : « par
   comportement » pour l'instant, « par ligne » le jour où une table fichiers
   → fonctionnalité existera. E2E et Golden restent à 0 tant que le catalogue
   ne cite pas ces tests. Une disposition déjà enregistrée ne montre pas
   d'elle-même un nouveau bloc : ce lot décide comment il y apparaît (par
   exemple ajouté en fin de tableau une seule fois). Livré : le bloc
   « Couverture par fonctionnalité et niveau » (bloc `matrix`, compté par
   `coverage` avec `MATRIX_LEVELS` dans `tool/test_dashboard.py`), avec une colonne « Tous niveaux » ; un
   comportement compte dans un niveau quand un test de ce niveau, cité par ses
   preuves, a tourné cette nuit (un test ignoré ne compte pas). Décision du
   lot : un bloc que le lecteur n'a jamais vu proposer rejoint une fois sa
   disposition enregistrée (sauf un tableau vidé exprès), sur une
   nouvelle rangée en fin de tableau ; un bloc retiré après l'avoir vu reste
   retiré (`arrive` dans `tool/test_dashboard_board.js`).
C. **Widgets réglables** — chaque bloc qui s'y prête a ses réglages : période
   de la tendance, nombre d'erreurs affichées, dimension d'une matrice ou d'une
   répartition, seuils des tests instables et chroniques. Livré : en mode
   « Personnaliser », chaque bloc qui s'y prête a ses menus, gardés avec sa
   place (`OPTIONS` dans `tool/test_dashboard.py`). Tuiles : seuil des
   instables (≥ 2, 3 ou 4 bascules) et des chroniques (≥ 3, 5 ou 7 nuits).
   Taux de réussite et comportements vérifiés : période de 7, 14 ou 30 nuits.
   Couverture fonctionnalité × niveau : lignes par fonctionnalité ou par
   risque (la « dimension » de ce tableau). Depuis la nuit d'avant : nombre
   affiché. Tests instables : seuil de bascules et nombre affiché. Nouveau
   bloc « Erreurs les plus fréquentes » (signatures d'échec, comme l'onglet
   Échecs) avec le nombre d'erreurs affichées. La page porte toutes les
   variantes et montre celle par défaut, donc elle reste lisible sans
   JavaScript. Le bloc « Pyramide » garde sa répartition fixe (niveau et
   plateforme) et ses 30 nuits : c'est le tableau de référence de la page.
