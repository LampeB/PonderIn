# Plan — pyramides de tests front + back, objectifs par étage

**Validé par Thomas le 2 décembre 2026.** Suite du
[plan de tests à 90 %](2026-11-30-test-pyramid.md), dont les lots 0 à 3 sont
livrés. Une PR par lot, dans l'ordre ; chaque lot ne démarre qu'après la
fusion du précédent. Les étages, objectifs et planchers font foi dans
[writing-tests.md §1](../tests/writing-tests.md#1-the-test-pyramids).

## Décisions de Thomas (2 décembre)

- Deux pyramides : l'app Flutter et le backend Supabase.
- Aucun objectif sous 90 % ; plancher CI global de l'app à 90 %.
- Étages du haut mesurés en listes (parcours, écrans, tables, fonctions,
  méthodes de contrat) : objectif et plancher CI à 100 %.
- Fichiers critiques : objectif 100 %, plancher CI 95 % par fichier.

## État au départ (`main` à `12953cb`)

- App : U, W, D et F tournent sur chaque PR, 90,2 % hors code généré en CI.
  Pas de mesure par dossier. E2E à l'arrêt, aucun golden.
- Backend : 34 fichiers de tests SQL et shell sur PostgreSQL jetable et
  9 fichiers de tests Deno tournent sur chaque PR (`PR / Provider boundaries`).
  `vocab-assistant` et `elevenlabs-proxy` n'ont aucun test ; pas de couverture
  Deno ni SQL ; aucun test sur une vraie pile Supabase ni de contrat avec
  l'app.

## Les lots

| Lot | Contenu | Fin |
|---|---|---|
| **P1 — Pyramides dans la doc** | `writing-tests.md` §1, `docs/tests/README.md`, ce plan | Doc seule, CI verte |
| **P2 — Inventaire des comportements** | Refaire `feature-coverage.md` feature par feature depuis le code et le plan V1 : chaque comportement marqué V1, V2 ou hors périmètre, avec l'étage le plus bas qui le prouve et le test qui le couvre. Ajouter le backend (fonctions Edge, règles par table). En sortent les listes à 100 %, la liste des fichiers critiques et le chiffre « % de comportements V1 testés » | Doc seule |
| **P3 — Mesure par étage en CI** | La CI affiche la couverture par dossier de l'app, la couverture Deno et le % de comportements V1 testés, sans bloquer. Planchers posés à « mesure − 0,5 » | CI verte, chiffres dans le résumé |
| **S1 — Tests serveur manquants** | Tests de `vocab-assistant` et `elevenlabs-proxy`, plancher Deno | 7/7 fonctions testées |
| **4 — E2E Android hors ligne** | Lot 4 du plan précédent | Nightly vert 3 nuits de suite |
| **5a — Golden : socle** | Lot 5 du plan précédent : polices, tailles et thèmes, workflow de mise à jour, 5 écrans clés en clair et sombre | Nightly vert |
| **5b — Golden : parcours complets** | Tous les écrans des parcours V1, 3 tailles, clair et sombre | Nightly vert |
| **S2 — Supabase local et contrat** | `supabase start` en CI, objectifs B4, tests de contrat B5 des datasources Dart, couverture SQL (`plpgsql_check`) | CI verte |
| **iOS — E2E iOS** | Mêmes parcours hors ligne sur simulateur, chaque semaine | Un run vert |
| **6 — Doc de tests à jour** | Lot 6 du plan précédent, avec les chiffres et planchers finaux par étage | Doc juste |
