# Plan — pyramides de tests front + back, objectifs par étage

**Validé par Thomas le 2 décembre 2026.** Suite du
[plan de tests à 90 %](2026-11-30-test-pyramid.md), dont les lots 0 à 3 sont
livrés. Une PR par lot, dans l'ordre ; chaque lot ne démarre qu'après la
fusion du précédent. Règle de projet de Thomas : une fois ce plan validé, les
lots s'enchaînent sans nouvel accord à chaque lot ; la session s'arrête et le
prévient si un lot échoue ou sort du plan. Chaque lot qui change une cible, un
plancher ou un chiffre d'état met à jour dans la même PR `writing-tests.md`
§1, `docs/tests/README.md`, `PROJECT_STATUS.md` et, pour le backend,
[`backend-inventory.md`](../tests/backend-inventory.md), seul endroit qui
détaille l'état des listes B2 et B3. Les étages, objectifs et planchers font foi dans
[writing-tests.md §1](../tests/writing-tests.md#1-the-test-pyramids).

## Décisions de Thomas (2 décembre)

- Deux pyramides : l'app Flutter et le backend Supabase.
- Aucun objectif sous 90 % ; plancher CI global de l'app à 90 %.
- Étages du haut mesurés en listes (parcours, écrans, tables, fonctions,
  méthodes de contrat) : objectif et plancher CI à 100 %.
- Fichiers critiques : objectif 100 %, plancher CI 95 % par fichier.
- Les tests backend (lots S1 et S2) sont avancés **avant la V2**, dans l'ordre
  ci-dessous : Thomas a validé cet ordre, Supabase local compris, plutôt que
  d'attendre le retour des comptes. Cela remplace, pour ces tests seulement, le
  « Hors plan » et la recommandation A du plan du 30 novembre. Restent en V2 :
  les suites Patrol avec comptes (étage B6) et les nouveaux tests côté app de
  la synchro, des achats, du social et du STT.
- Le lot 5 du plan du 30 novembre (5 captures) est remplacé par les lots 5a
  et 5b (repris au lot F du plan « tests par comportement », voir le
  recentrage du 3 décembre).

## État au départ (`main` à `12953cb`)

- App : U, W, D et F tournent sur chaque PR, 90,2 % hors code généré en CI.
  Pas de mesure par dossier. E2E à l'arrêt, aucun golden.
- Backend : `supabase/tests/` (29 fichiers SQL, dont l'amorçage et les
  préparations, 3 scripts shell, 1 script Python et `fixtures/`) tourne sur
  PostgreSQL jetable, et 9 fichiers de tests Deno tournent sur chaque PR
  (`PR / Provider boundaries`). 6 fonctions Edge sur 7 sont touchées par un
  test, mais seule `seed-audio-publish` vérifie aussi le refus sans
  identifiant, au niveau de sa décision d'autorisation et pas jusqu'au handler
  (liste B2 à 0/7, voir l'[inventaire backend](../tests/backend-inventory.md)) : `vocab-assistant` seulement sur le refus de redirection,
  `elevenlabs-proxy` (point d'entrée retiré, réponse 410) pas du tout. Pas de
  couverture Deno ni SQL ; aucun test sur une vraie pile Supabase ni de contrat
  avec l'app.

## Recentrage du 3 décembre

Le [plan « tests par comportement »](2026-12-02-tests-by-behaviour.md), validé
le même jour, a livré au lot A (PR nº 39) le
[catalogue des comportements V1](../tests/behaviours.md) avec son contrôle CI.
Il fait foi pour l'app. Thomas a choisi le 3 décembre de ramener ce plan-ci au
backend :

- l'inventaire de l'app prévu au lot P2 est abandonné (PR nº 40 fermée) ; P2
  ne livre que l'[inventaire backend](../tests/backend-inventory.md) et la
  liste des fichiers critiques ;
- la mesure par dossier de l'app (ancien P3) attend la décision de Thomas sur
  les planchers de lignes, dans le plan « tests par comportement » ; la
  couverture Deno passe au lot S1 ;
- les lots app (4 E2E Android, 5a et 5b golden, iOS, 6 doc) sont repris par
  les lots E, F et G du plan « tests par comportement ». Thomas avait validé
  ici les golden de tous les écrans des parcours V1 (3 tailles, clair et
  sombre) et l'E2E iOS chaque semaine : ces extensions sont à rediscuter avec
  ces lots.

## Les lots

| Lot | Contenu | Fin |
|---|---|---|
| **P1 — Pyramides dans la doc** | `writing-tests.md` §1, `docs/tests/README.md`, ce plan | Livré (PR nº 38) |
| **P2 — Inventaire backend** | [`backend-inventory.md`](../tests/backend-inventory.md) : fonctions Edge (liste B2), tables et `storage.objects` (liste B3), fonctions SQL et migrations, fichiers critiques | Livré (PR nº 42) |
| **S1 — Tests serveur manquants** | Extraire un `handler.ts` testable de `vocab-assistant` et le tester (cas acceptés et refusés) ; test du 410 de `elevenlabs-proxy` ; tests de refus sans identifiant (et avec un jeton refusé par Auth) pour `audio-provision`, `whisper-proxy`, `elevenlabs-stt-proxy`, `generate-grammar-exercises` et le handler de `seed-audio-publish` ; ligne `// Layer SU|SF` en tête des tests Deno ; couverture Deno affichée en CI et planchers B1 et B2 posés (« mesure − 0,5 ») ; plancher 95 % des fichiers critiques serveur ; liste B2 de 0/7 à 7/7 | Livré (PR nº 43) |
| **S2 — Supabase local et contrat** | `supabase start` en CI, objectifs B4, tests de contrat B5 des datasources Dart, matrice B3 par table et `storage.objects`, migrations 001 à 003 rejouées ou déclarées remplacées, fonctions SQL sans test, couverture SQL (`plpgsql_check`) | CI verte |
| S2a | Matrice d'accès B3 (`access_matrix.sql`), migrations 001 à 003 archivées comme remplacées par 000, listes migrations et fonctions SQL appelées vérifiées en CI (`tool/test_backend_lists.py`) | Livré (PR nº 45) |
| S2b | Couverture des instructions SQL (`plpgsql_check`), plancher 90 % | Livré (PR nº 46) |
| S2c | `supabase start` en CI, objectifs B4 (comptes, buckets, fonctions Edge par la vraie pile), `storage.buckets` | — |
| S2d | Tests de contrat B5 des datasources Dart contre Supabase local | — |
