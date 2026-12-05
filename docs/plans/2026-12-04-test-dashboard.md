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
   La base de données (B3) et Supabase local (B4) tournent en CI sans sortie
   par test ; les mesurer demande de toucher à leurs scripts (une entrée par
   script SQL, un cas par vérification de `local_stack.py`). Décision de
   Thomas du 5 décembre : ce travail est confié à un fil à part, hors de ce
   plan. L'E2E iOS n'a aucun lancement en CI, donc rien à mesurer tant qu'il
   n'existe pas. Décision de Thomas du 5 décembre : les suites Patrol Android
   (à comptes Supabase, lancées seulement sur `main` avec
   `PATROL_E2E_ACTIVATION`, posée depuis le 5 décembre) comptent comme l'E2E de l'app (niveau `e2e`).
2. **Page** — une seule page statique, adaptée des fichiers fournis, pour la
   seule équipe PonderIn. Dimensions : plateforme, niveau de test et
   comportement du [catalogue](../tests/behaviours.md) (ids comme `DATA-01`).
   Blocs « Pyramide » (tests, taux de réussite, temps total et moyen par
   niveau, évolution) et « Couverture » (comportements par fonctionnalité
   d'après le catalogue et `tool/check-behaviours.ps1`, tests liés, taux,
   comportements à risque élevé sans test en rouge, courbe nuit après nuit).
   Gardés : tuiles, échecs groupés, tests instables, archive. Laissés de côté :
   thèmes secrets et décorations. Livré : `tool/test_dashboard.py`, page lisible
   sans JavaScript, détaillée dans [docs/tests/README.md, « Test dashboard page »](../tests/README.md#test-dashboard-page).
   Aussi laissé de côté pour rester simple : le bouton d'aide par IA. La mise
   en page de blocs personnalisable et les thèmes au choix, laissés de côté
   ici, sont repris par le [plan du 5 décembre](2026-12-05-dashboard-widgets.md).
3. **Publication** — un lancement de nuit sur `main` réunit les rapports
   (`tool/test_report.py merge`), garde l'historique compact et publie la page
   sur GitHub Pages, dans un sous-dossier de la branche `gh-pages` existante.
   Il ne réunit que les rapports de nuit (E2E lancé avec la cible `all`) et
   ne touche pas aux autres pages de `gh-pages`. Le lot 1 ne produit les
   rapports Flutter qu'au push (`test.yml`) et serveur qu'en PR
   (`pr-validation.yml`) : ce lancement de nuit doit donc aussi faire tourner
   ces tests sur `main`. Avant de publier, ce lot décide ce qui
   sort des messages d'échec E2E : une page Pages est plus durable et plus
   visible que les artefacts de 7 jours d'où ils viennent. Livré :
   `.github/workflows/test-dashboard-nightly.yml` et
   `tool/test_dashboard_reports.sh`, détaillés dans
   [docs/tests/README.md, « Nightly publication »](../tests/README.md#nightly-publication).
   Décision : les messages d'échec E2E ne sont jamais publiés (seule leur
   signature, sans e-mail, URL ni jeton) ; les autres messages perdent leurs
   e-mails, URL et jetons.
