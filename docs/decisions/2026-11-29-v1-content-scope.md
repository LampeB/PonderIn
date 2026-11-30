---
status: accepted
date: 2026-11-29
owners:
  - Thomas
supersedes: []
---

# Périmètre de contenu V1 : six directions, exercices fixes, Niveau 0 et relecture croisée

## Contexte

Le bilan de contenu du 29 novembre (couches `assets/seed/vocab/lang/*.json`,
règles `assets/seed/grammar/*/rules.json`, traductions `assets/translations/`)
montre que les 111 concepts A1 existent en français, anglais et coréen, mais
qu'aucune `lesson_page` n'est rédigée, que 56 concepts n'ont pas d'exemple,
qu'aucune entrée ne déclare de variante de réponse, que les notes ne couvrent
que la couche coréenne et que les quatre règles anglaises n'ont pas de texte
coréen. Le code ne propose que FR→KO, EN→KO et KO→FR
(`guidedLearningPairs`). Le ticket Notion « Cadrer les six directions »
annonçait six directions ; le plan V1 en gardait trois. Thomas a tranché les
questions ouvertes le 29 novembre.

## Décision

1. **Six directions V1** : FR→KO, EN→KO, KO→FR, KO→EN, FR→EN et EN→FR. Chaque
   direction est une condition de sortie. Ajouter une direction entre ces
   trois langues n'ajoute pas de langue.
2. **Drills (V1-01, volet exercices)** : exercices **fixes rédigés à
   l'avance**, avec corrigés et variantes déclarées, embarqués. Tout exercice
   adaptatif arrive en V2 avec l'IA.
3. **Volume** : le catalogue A1 actuel (111 concepts) suffit pour la V1 ;
   aucun nouveau concept, A2 après retours d'apprenants.
4. **Niveau 0 hangul inclus en V1, sans audio** : reconnaissance
   romanisation ↔ hangeul dans les deux sens et assemblage de syllabes par
   jamo. Audio → hangeul, discrimination 가/카/까 et lecture à voix haute
   sont reportés en V2 avec la voix.
5. **Leçons rédigées pour toutes les règles** : les 13 règles A1 étudiables
   dans les six directions (5 coréennes, 4 françaises, 4 anglaises) reçoivent
   des `lesson_pages` dans leurs deux langues de départ, soit 26 leçons, sans
   audio par ligne.
6. **Relecture** : relecture **croisée Codex + Claude**, l'auteur et le
   relecteur étant toujours deux modèles différents. Chaque unité cite le
   point du référentiel qu'elle couvre (programme de l'Institut Sejong pour le
   coréen, CECRL A1 pour le français et l'anglais), vérifié sur les documents
   sources. Un désaccord non résolu remonte à Thomas. Le statut de relecture
   est enregistré par unité et vérifié automatiquement avant intégration.

Le volet « sauvegarde complète » de V1-01 n'est pas tranché par cette décision.

## Conséquences

- Le code doit proposer les six directions (sélecteur, accueil, préférence
  par défaut, seeding et tests).
- Une direction n'est prête que si exemples, explications, leçons, exercices
  et consignes existent dans sa langue de départ ; KO→EN exige les textes
  coréens des règles anglaises. Le repli anglais reste refusé pour une base
  coréenne.
- Le gate de contenu doit vérifier cette matrice par direction, la
  normalisation NFC du hangul, le format des variantes et le statut de
  relecture.
- Le Niveau 0 demande d'abord des mécaniques `script` dans le moteur (code),
  puis le contenu des clusters de jamo.
- Limite acceptée : deux modèles peuvent partager une même erreur. Un passage
  humain sur les textes coréens reste souhaitable mais n'est pas une condition
  de sortie.

## Références

- [Roadmap de livraison](../release-roadmap.md)
- [Plan V1 hors ligne](../plans/2026-11-29-offline-v1.md)
- [Multi-langue](../design/map/multi-language.md)
- [Niveau 0](../design/map/niveau-0.md)
- [Roadmap de contenu](../content-roadmap.md)
