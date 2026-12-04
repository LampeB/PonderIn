# Plan — tableau de bord des tests

**Validé par Thomas le 4 décembre 2026**, à partir des fichiers d'un tableau de
bord de tests nocturnes qu'il a fournis (recette, page d'équipe, tendance),
joints au fil du projet et non versés au dépôt : le lot 2 reprend dans sa PR
ce qu'il en garde.
Trois lots, une PR à la fois ; chaque lot ne démarre qu'après la fusion du
précédent. La session s'arrête et prévient Thomas si un lot échoue ou sort du
plan. Le code de l'app n'est pas touché.

## Lots

1. **Mesure** — chaque niveau de test écrit dans la CI un rapport JSON :
   nombre de tests, résultat et temps. Format et sources :
   [docs/tests/README.md, « Test report »](../tests/README.md#test-report).
   Livré pour l'app sur l'hôte (unit, widget, data, flow ; golden dès que
   l'étage aura des tests), le serveur Deno (B1, B2) et l'E2E Android.
   **Point ouvert soumis à Thomas** : la base de données (B3) et Supabase
   local (B4) tournent en CI sans sortie par test ; les mesurer demande de
   toucher à leurs scripts (une entrée par script SQL, un cas par vérification
   de `local_stack.py`). L'E2E iOS n'a aucun lancement en CI, donc rien à
   mesurer tant qu'il n'existe pas. Les suites Patrol Android mesurées
   dépendent de comptes Supabase (étage B6, en pause, lancées seulement sur
   `main` avec `PATROL_E2E_ACTIVATION`) : la page les montre-t-elle sous
   l'E2E de l'app, qui doit être hors ligne et n'a pas encore de suite, ou
   sous le backend ?
2. **Page** — une seule page statique, adaptée des fichiers fournis, pour la
   seule équipe PonderIn. Dimensions : plateforme, niveau de test et
   comportement du [catalogue](../tests/behaviours.md) (ids comme `DATA-01`).
   Blocs « Pyramide » (tests, taux de réussite, temps total et moyen par
   niveau, évolution) et « Couverture » (comportements par fonctionnalité
   d'après le catalogue et `tool/check-behaviours.ps1`, tests liés, taux,
   comportements à risque élevé sans test en rouge, courbe nuit après nuit).
   Gardés : tuiles, échecs groupés, tests instables, archive. Laissés de côté :
   thèmes secrets et décorations.
3. **Publication** — un lancement de nuit sur `main` réunit les rapports
   (`tool/test_report.py merge`), garde l'historique compact et publie la page
   sur GitHub Pages, dans un sous-dossier de la branche `gh-pages` existante.
   Il ne réunit que les rapports de nuit (E2E lancé avec la cible `all`) et
   ne touche pas aux autres pages de `gh-pages`. Le lot 1 ne produit les
   rapports Flutter qu'au push (`test.yml`) et serveur qu'en PR
   (`pr-validation.yml`) : ce lancement de nuit doit donc aussi faire tourner
   ces tests sur `main`. Avant de publier, ce lot décide ce qui
   sort des messages d'échec E2E : une page Pages est plus durable et plus
   visible que les artefacts de 7 jours d'où ils viennent.
