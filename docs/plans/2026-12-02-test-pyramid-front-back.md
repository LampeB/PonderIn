# Plan — pyramides de tests front + back, objectifs par étage

**Validé par Thomas le 2 décembre 2026.** Suite du
[plan de tests à 90 %](2026-11-30-test-pyramid.md), dont les lots 0 à 3 sont
livrés. Une PR par lot, dans l'ordre ; chaque lot ne démarre qu'après la
fusion du précédent. Règle de projet de Thomas : une fois ce plan validé, les
lots s'enchaînent sans nouvel accord à chaque lot ; la session s'arrête et le
prévient si un lot échoue ou sort du plan. Chaque lot qui change une cible, un
plancher ou un chiffre d'état met à jour dans la même PR `writing-tests.md`
§1, `docs/tests/README.md` et `PROJECT_STATUS.md`. Les étages, objectifs et planchers font foi dans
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
  et 5b.

## État au départ (`main` à `12953cb`)

- App : U, W, D et F tournent sur chaque PR, 90,2 % hors code généré en CI.
  Pas de mesure par dossier. E2E à l'arrêt, aucun golden.
- Backend : `supabase/tests/` (29 fichiers SQL, dont l'amorçage et les
  préparations, 3 scripts shell, 1 script Python et `fixtures/`) tourne sur
  PostgreSQL jetable, et 9 fichiers de tests Deno tournent sur chaque PR
  (`PR / Provider boundaries`). 6 fonctions Edge sur 7 sont touchées par un
  test, mais seule `seed-audio-publish` vérifie aussi le refus sans
  identifiant : `vocab-assistant` seulement sur le refus de redirection,
  `elevenlabs-proxy` (point d'entrée retiré, réponse 410) pas du tout. Pas de
  couverture Deno ni SQL ; aucun test sur une vraie pile Supabase ni de contrat
  avec l'app.

## Les lots

| Lot | Contenu | Fin |
|---|---|---|
| **P1 — Pyramides dans la doc** | `writing-tests.md` §1, `docs/tests/README.md`, ce plan | Doc seule, CI verte |
| **P2 — Inventaire des comportements** (livré le 3 décembre : 40/48 comportements V1 vérifiés) | Refaire `feature-coverage.md` feature par feature depuis le code et le plan V1 : chaque comportement marqué V1, V2 ou hors périmètre, avec l'étage le plus bas qui le prouve et le test qui le couvre. Ajouter le backend (fonctions Edge, règles par table). En sortent les listes à 100 %, la liste des fichiers critiques et le chiffre « % de comportements V1 testés » | Doc seule |
| **P3 — Mesure par étage en CI** | La CI affiche la couverture par dossier de l'app (`lib/domain` + `lib/core`, `lib/services`, `lib/presentation`, `lib/data`), la couverture Deno (B1, B2) et le % de comportements V1 testés (affiché sans bloquer). Elle bloque sur les planchers des lignes de code, posés selon writing-tests.md §1.1 : « mesure − 0,5 » sous la cible, la cible sinon. Ligne `// Layer SU|SF` ajoutée aux tests Deno existants | CI verte, chiffres dans le résumé |
| **S1 — Tests serveur manquants** | Extraire un `handler.ts` testable de `vocab-assistant` et le tester (cas acceptés et refusés) ; test du 410 de `elevenlabs-proxy` ; tests de refus sans identifiant pour `audio-provision`, `whisper-proxy`, `elevenlabs-stt-proxy` et `generate-grammar-exercises` ; planchers B1 et B2 remontés ; liste B2 à 7/7 | 7/7 fonctions testées, 90 % de leur code |
| **4 — E2E Android hors ligne** | Lot 4 du plan précédent | Nightly vert 3 nuits de suite |
| **5a — Golden : socle** | Lot 5 du plan précédent : polices, tailles et thèmes, workflow de mise à jour, ses 5 captures (accueil, quiz en cartes clair et sombre, résultat, Niveau 0) | Nightly vert |
| **5b — Golden : parcours complets** | Tous les écrans des parcours V1, 3 tailles, clair et sombre | Nightly vert |
| **S2 — Supabase local et contrat** | `supabase start` en CI, objectifs B4, tests de contrat B5 des datasources Dart, couverture SQL (`plpgsql_check`) | CI verte |
| **iOS — E2E iOS** | Mêmes parcours hors ligne sur simulateur, chaque semaine | Un run vert |
| **6 — Doc de tests à jour** | Lot 6 du plan précédent, avec les chiffres et planchers finaux par étage | Doc juste |
