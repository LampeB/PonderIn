> Historical record, kept in French.

# Relecture Codex — u10b-script-clusters (lot 10b, Niveau 0)

- Unité : quatre groupes du parcours hangul dans `assets/seed/script/ko.json` (consonnes de base, aspirées et tendues, voyelles composées, consonnes finales), et l'exclusion des distracteurs ambigus dans `lib/core/script/script_exercise_generator.dart`.
- Auteur : Claude. Relecteur : Codex (codex-cli 0.172.0, lecture seule), le 4 décembre 2026, sur le commit 1a2b8d0.
- Références : romanisation révisée du coréen (Institut national de la langue coréenne, 2000) ; programme de l'Institut King Sejong, niveau 1.

## Rapport brut

1. **Important — `assets/seed/script/ko.json:252`.** `학생` (`haksaeng`) subit une tensification : la prononciation est [학쌩] / `hakssaeng`, et non une lecture lettre à lettre de `haksaeng`. Cela contrevient explicitement au contrat des mots sans changement phonétique. Correction proposée : remplacer par `하늘` / `haneul` (« ciel » / "sky"), qui ne subit pas de changement phonétique.

2. **Important — `assets/seed/script/ko.json:152`.** Le sens anglais `mister` pour `아저씨` est trompeur : *mister* est principalement un titre (« Mr. »), tandis que `아저씨` désigne usuellement un homme adulte, souvent d'âge mûr, ou sert à l'interpeller. Le français `monsieur` a la même ambiguïté de titre. Correction proposée : employer le sens A1 moins ambigu `homme` / `man`.

Vérifié sans anomalie : RR des lettres, syllabes et autres mots ; sens fr et en des autres mots ; intros (pédagogie et typographie) ; exclusion des distracteurs et son test sur le cours réel ; docs et manifeste.

Décompte : bloquant 0, important 2, suggestion 0.

Remarque complémentaire de la session de relecture : dans 시계 et 세계, ㅖ se prononce couramment [ㅔ] après une consonne ; la RR reste `sigye` / `segye`, ce qui respecte le contrat, mais mérite une note dans l'intro des voyelles composées.

## Réponse de l'auteur

Les deux constats et la remarque sont retenus.

1. `학생` est remplacé par `하늘` / `haneul`, « ciel » / "sky" (ㄹ final sans changement).
2. `아저씨` prend le sens `homme` / `man`.
3. L'intro des voyelles composées (fr et en) précise qu'après une consonne ㅖ se dit souvent comme ㅔ, la romanisation gardant `ye`.
