# Plan — widgets génériques du tableau de bord des tests

**Validé par Thomas le 5 décembre 2026** (choix « Valider les 3 PR »). Suite
du [plan du tableau de bord modulaire](2026-12-05-dashboard-widgets.md), dont
les trois lots sont fusionnés. Thomas veut des widgets génériques : on choisit
dans les réglages ce qu'un widget affiche, au lieu d'un bloc par contenu.

Trois lots, une PR à la fois ; chaque lot ne démarre qu'après la fusion du
précédent. La session s'arrête et prévient Thomas si un lot échoue ou sort du
plan. Le code de l'app n'est pas touché.

Règles communes :

- un widget générique peut être ajouté plusieurs fois, chacun avec ses
  réglages ;
- les blocs d'aujourd'hui deviennent des préréglages de ces widgets : la
  disposition de départ et la page lue sans JavaScript ne changent pas ;
- une disposition déjà enregistrée passe aux nouveaux widgets sans rien
  perdre (place, largeur, titre, réglages), et un bloc déjà vu ne revient pas
  de lui-même.

## Lots

1. **Chiffre et Graphique** — un widget « Chiffre » : on choisit l'indicateur
   (tous les chiffres de la nuit, taux de réussite, passés, échoués, ignorés,
   instables, chroniques, comportements vérifiés, risque élevé sans test),
   avec les seuils des instables et des chroniques. Un widget « Graphique » :
   on choisit l'indicateur (taux de réussite, comportements vérifiés), la
   période (7, 14 ou 30 nuits) et, pour le taux, un filtre par niveau ou par
   plateforme. Les tuiles et les deux courbes deviennent des préréglages.
   Livré : blocs `number` et `chart` (`MULTI`, `BLOCK_TITLES` dans
   `tool/test_dashboard.py`) ; les blocs `tiles`, `rate` et `verified` d'une
   disposition enregistrée deviennent ces blocs (`RENAMED`). Chaque bloc
   générique a un modèle (`<template>`) qui porte toutes ses variantes ; les
   cartes de la disposition de départ ne portent que les leurs.
2. **Tableau** — on choisit les lignes (fonctionnalité, risque, niveau,
   plateforme), les colonnes (niveaux, plateformes) et la mesure
   (comportements testés, tests, taux, durée). La Pyramide et le tableau
   fonctionnalité × niveau deviennent des préréglages : la Pyramide devient
   donc réglable. Livré : bloc `table` (dans `MULTI`) ; les blocs `pyramid`
   et `matrix` d'une disposition enregistrée deviennent ce bloc (`RENAMED`).
   Les tests qui ne prouvent aucun comportement ont leur ligne. La liste des
   blocs vus garde le préréglage d'un bloc générique (`preset` dans
   `DEFAULT_LAYOUT`), pour qu'un nouveau préréglage arrive une fois avec ses
   réglages. Validé par Thomas le 2026-12-05 : un menu ne
   s'affiche que s'il change le bloc (`when`, « Filtre du taux » devient
   « Filtre ») ; ajouts pour que la Pyramide reste un préréglage identique : les lignes « Niveau
   et plateforme » et les colonnes « Mesures » (tests, échoués, taux, temps
   total et moyen) ; la mesure « Échecs » reprend la colonne « Échoués » de
   la Pyramide. Coût, validé aussi : le modèle porte les 55 variantes du Tableau, la page
   de démo passe d'environ 266 à 491 Ko (environ 44 Ko compressée). Le
   lot 3 ne doit pas la faire grossir d'autant ; sinon, construire les
   variantes dans le script à partir des agrégats.
3. **Liste** — on choisit la source (nouveaux échecs, rétablis, instables,
   chroniques, erreurs fréquentes), le nombre et le seuil. Les trois listes
   d'aujourd'hui deviennent des préréglages. Livré : bloc `list` (dans
   `MULTI`) ; les blocs `changes`, `errors` et `flaky` d'une disposition
   enregistrée deviennent ce bloc (`RENAMED`), avec leur ancien nombre affiché
   par défaut quand le lecteur n'en avait pas choisi (`defaults`). Le seuil
   est celui de la source : bascules pour les instables, nuits rouges pour
   les chroniques (`when`). Validé par Thomas le 2026-12-05 : pour que
   « Depuis la nuit d'avant » reste un préréglage identique, une source
   réunit les nouveaux échecs et les rétablis ; c'est la source d'une Liste
   ajoutée. La page de démo gagne environ 8 Ko.
