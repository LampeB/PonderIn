# Visionneuse de leçon (grammaire)

**Statut : 🟢 principes + modèle de contenu décidés · 🟠 détails proposés · gabarits/ton 🔴** ·
complément : `../../grammar-lessons-redesign.md`

## Décidé (utilisateur, 2026-07-22)
- Leçon en plusieurs écrans, jamais un bloc de texte
- Alterner explication → exemple(s) → explication…
- Navigation manuelle libre (avant/arrière)
- Pas trop long
- Mots colorés pour surligner l'important
- Lecture TTS multi-voix : une voix pour la règle, une autre pour les
  exemples, plusieurs si besoin (dialogues)

## Décidé (utilisateur, 2026-08-09) — modèle de contenu
- Le TEXTE des leçons est auteuré et FIGÉ (contenu seed, via le
  pipeline contenu) — pas de génération dynamique du cours lui-même
- Les EXEMPLES des leçons et les phrases d'exercices puisent dans le
  vocabulaire que l'utilisateur CONNAÎT déjà : gabarits de phrases
  auteurés par règle, slots remplis par le moteur avec du vocab connu
  (pas de LLM au runtime) — l'apprenant voit comment appliquer ce
  qu'il vient d'apprendre
- Les phrases composées restent soumises à la règle de style : chaque
  phrase doit être utilisable en voyage / conversation réelle

## Proposé — pas encore vetté (Claude)
- 3-6 pages pour une petite règle (6-10 avant les groupes), ≤2-3 phrases/page
  *(nuance 2026-08-21 : peut monter à ~6 pages pleines quand la règle
  couvre plusieurs personnes/formes — voir pacing ci-dessous)*
- Markup de surlignage `[[clay]]` / `((teal))`, parseur Dart pur
- Types de pages : explication, exemple (audio par ligne), quick-check
  (QCM non noté toutes les 3-4 pages), dialogue (2 voix, bulles colorées)
- Registre de rôles de voix → ElevenLabs par langue ; TTS système en free
- Points de pagination + reprise où on s'est arrêté ; relecture libre
  depuis la fiche de groupe

## Décidé (utilisateur, 2026-08-21) — navigation et pacing du contenu
- **Swipe réel** en plus des zones de tap (geste horizontal, seuil de
  distance) — pas seulement des tap-zones
- **Effet visuel de tournage de page** à chaque changement (la page qui
  part pivote/glisse légèrement, celle qui arrive entre en miroir) —
  pas un cut instantané. Implémenté dans le playground (`rotateY` +
  fondu, respecte `prefers-reduced-motion`)
- **Exemple sur la MÊME page que l'explication**, autant que possible —
  fini les pages "explication seule" puis "exemple seul" qui se
  suivent : chaque page enseigne ET montre en contexte
- **Les quick-checks gardent leur page dédiée** (seule exception à la
  fusion ci-dessus — un test, même informel, mérite son propre temps)
- **Retour utilisateur sur le premier jet** : la leçon « Le présent »
  expliquait « je » puis sautait directement l'exercice sans couvrir
  « tu »/« il » — rythme trop rapide, paradigme incomplet avant de
  tester. Corrigé : la leçon couvre maintenant yo/tú/él AVANT le
  quick-check (qui teste tú, pas seulement yo), + une page dédiée aux
  verbes irréguliers fréquents (ir), + dialogue qui réutilise tout —
  6 pages au lieu de 5, chacune plus dense mais complète

## Décidé (utilisateur, 2026-09-11) — approfondissement contextuel
- La leçon reste une surface de lecture ; elle n'utilise pas une pile de
  cartes. Un exemple, un mot ou une règle peut être cliquable pour ouvrir une
  **carte-popup contextuelle** (détail, variante, traduction, explication,
  audio) au-dessus de la page.
- Fermer la popup restitue exactement la position de lecture. Le composant
  offre une fermeture explicite, Échap et un retour de focus au déclencheur ;
  il ne sert pas à empiler de nouvelles destinations.
- Le scroll reste possible lorsqu'il protège la lisibilité, notamment avec une
  taille de texte augmentée, mais doit être annoncé visuellement. Voir
  [[interaction-language]].

## Fondation V0 implémentée (2026-09-12)

- La route de lecteur est ouverte depuis une règle déverrouillée et conserve
  la lecture séparée des exercices.
- Une règle maîtrisée conserve le même accès au lecteur et à ses exemples.
  Son badge de maîtrise ne masque pas le cours ; les commandes de pratique
  restent dans le parcours dédié et le retour restitue le vrai point d'entrée.
- Les exemples ouvrent une popup de contexte avec fermeture explicite ; la
  page reste en place dessous.
- Le titre de l'exemple, sa traduction, ses détails éventuels et Fermer
  partagent une surface défilante signalée lorsque la popup manque de place.
  Le parcours KO→FR à texte doublé reste lisible à 568 × 320 et 320 × 568 ;
  la fermeture restitue la position de lecture.
- Le lecteur utilise les explications/exemples existants tant qu'une unité U7
  n'a pas ajouté ses `lesson_pages` relues. Son chevron de scroll apparaît si
  le texte se prolonge réellement sous la zone visible.
- En format compact, le titre et la pagination partagent le défilement de la
  page : ils ne peuvent plus réduire sa zone de lecture à zéro. Le geste
  horizontal et les commandes manuelles restent utilisables dans le shell,
  à 568 × 320 et texte doublé, avec signal de défilement avant tout geste.

### Recherche de terrain (2026-08-21)
Deux repères utilisés pour recalibrer le pacing :
- **Talk To Me In Korean** — structure quasi systématique : expliquer
  le point avec le POURQUOI (pas juste la règle) → exemples en
  contexte → conjugaison à travers les formes/personnes → irréguliers
  en dernier. Confirme : montrer le paradigme complet avant de passer
  à l'exercice, pas juste un cas.
  [TTMIK review](https://www.alllanguageresources.com/talk-to-me-in-korean/)
- **Modèle PACE** (ACTFL, enseignement inductif de la grammaire) — le
  SENS en contexte avant la FORME isolée. Confirme : exemple sur la
  même page que l'explication, jamais la règle nue en premier.
  [PACE Model](https://wlclassroom.com/2017/04/08/pace-model/)

## Décidé (2026-12-04) — gabarit V1 et quick-check fixe
- Exercices fixes V1 = pages `check` de la leçon : une question localisée,
  2 choix ou plus dans la langue étudiée, la bonne réponse et une
  explication affichée après n'importe quel choix. Non noté, rien
  n'est enregistré ; l'apprenant peut réessayer.
- Gabarit : 5-6 pages, explication + exemple réel sur la même page,
  paradigme complet avant le premier check, 2 checks par leçon dont le
  dernier ferme la leçon. Les pages remplacent l'explication dans le
  lecteur : elles couvrent tout, exceptions comprises.
- Pilotes : particule de thème 은/는 (base fr, en), le/la/l' (base en,
  ko), a/an (base fr, ko). Contrat : `seed-content-authoring.md`.

## À trancher 🔴
- **Gabarits des leçons** : gabarit V1 tranché le 2026-12-04 (voir
  ci-dessus) ; restent le gabarit par type de règle au-delà de l'A1 et
  la place du dialogue
- Fréquence exacte des quick-checks ; place du dialogue dans une petite
  leçon vs au Mélange

Liens : [[grammar-flow]] · [[grammar-drills]] · [[multi-language]] · [[interaction-language]]
