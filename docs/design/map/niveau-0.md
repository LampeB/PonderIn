# Niveau 0 : apprendre l'écriture (hangul d'abord)

**Statut : 🟢 décidé — structure validée 2026-08-13** ·
décisions 2026-08-13 · concerne les langues à script nouveau
(coréen d'abord ; cf. [[parcours-home]] — Niveau 0 optionnel par langue)

## Décidé — périmètre V1 (utilisateur, 2026-11-29)
- Le Niveau 0 hangul est **inclus en V1, sans audio** (la V1 n'a ni TTS ni
  STT ni audio embarqué pour ce parcours). Formats V1 : QCM
  romanisation→hangeul et hangeul→romanisation, assemblage de syllabes par
  chips de jamo, mini test de lecture sans audio.
- Reportés en V2 avec la voix : audio→hangeul, discrimination audio
  (가/카/까) et lecture à voix haute des mots.
- Le reste de la structure ci-dessous (clusters, estompage de la
  romanisation, « Je sais déjà lire ») s'applique. Voir la
  [décision de contenu V1](../../decisions/2026-11-29-v1-content-scope.md).

## Construit (2026-12-04, lot 10, code)
- Contenu : `assets/seed/script/ko.json`, des groupes (`clusters`) avec titre
  et présentation fr + en, lettres, syllabes et mots (romanisation révisée,
  sens fr + en). Format et contrôles dans
  [guide de contenu](../../seed-content-authoring.md#niveau-0-hangul-assetsseedscriptkojson).
- Entrée : une carte « Niveau 0 · Lire le hangul » en tête de l'onglet
  Leçons quand la langue étudiée est le coréen, facultative.
- `/script/ko` liste les groupes dans n'importe quel ordre, avec les lettres
  et leur romanisation (l'appui du début) et le meilleur score.
- `/script/ko/<groupe>` : 12 exercices tirés du groupe, sans audio :
  hangeul → romanisation, romanisation → hangeul, syllabe à assembler avec
  des chips de lettres (deux lettres en trop), mot à lire puis son sens.
  Les distracteurs ne viennent que des groupes déjà présentés. Un groupe
  est « lu » à partir de 80 %. Le meilleur score reste sur l'appareil.
- Contenu (lot 10b) : les cinq groupes dans l'ordre d'enseignement, voyelles
  de base (pilote), consonnes de base, aspirées et tendues, voyelles
  composées, consonnes finales (받침). Chaque groupe a ses lettres, 17 à 18
  syllabes (10 pour les voyelles de base) et 10 mots (5 pour le pilote).
  Les 받침 réutilisent ㄱ, ㄴ, ㄷ, ㄹ, ㅁ, ㅂ et ㅇ avec leur son final ;
  un distracteur ne lit jamais comme le prompt (ㄱ n'a pas « g » pour
  mauvaise lecture une fois qu'il se lit « k »).
- Reste : mini test de lecture final, estompage de la romanisation et
  « Je sais déjà lire » au placement, après la recette V1.

## Décidé (utilisateur, 2026-08-13)
- Le hangul s'apprend par RECONNAISSANCE, deux ponts :
  **romanisation ↔ hangeul** (les deux sens) et **audio ↔ hangeul**
- Granularité progressive : **lettres simples (jamo) → syllabes →
  mots** — l'objectif est d'entraîner la LECTURE
- À terme : mode **chronométré** (vitesse de lecture)
- **Pas de tracé pour l'instant** (peut-être plus tard) — lecture seule
- Niveau 0 **fortement recommandé mais PAS obligatoire** : on peut
  attaquer le Niveau 1 sans, le placement peut le sauter
- Romanisation : la **révisée (RR)** — et règle générale du projet :
  quand il faut choisir un standard, toujours le plus récent ou le
  plus répandu (voir [[multi-language]])

## Validé (utilisateur, 2026-08-13 — proposition Claude acceptée)
- Structure = le modèle cluster habituel : clusters de jamo (consonnes
  de base · voyelles de base · aspirées/tendues · voyelles composées ·
  받침), ordre libre dedans, quiz de validation par cluster
- Formats sur les canvases existants :
  - Reconnaître : QCM dans les deux sens (romanisation→hangeul,
    hangeul→romanisation, audio→hangeul)
  - Discrimination audio (le format prononciation) : entendre une
    syllabe, choisir entre voisines — 가/카/까, parfait pour
    aspirées vs tendues, réécoute illimitée
  - Construire : ASSEMBLER une syllabe depuis des chips de jamo
    (ㅎ+ㅏ+ㄴ → 한) — la mécanique chips existante, distracteurs de
    jamo voisins (ㅏ/ㅑ, ㄱ/ㅋ)
  - Mots : lire à voix haute (production, pipeline voix existant)
- La romanisation S'ESTOMPE avec la progression (l'échafaudage qui
  tombe, même philosophie que la rampe) : partout au début,
  optionnelle ensuite, absente au Niveau 1
- Sortie : mini test de lecture ; au placement, « Je sais déjà lire »
  saute le Niveau 0 entièrement
- Si l'utilisateur saute le Niveau 0 SANS savoir lire (permis, non
  bloqué) : la romanisation reste affichée au Niveau 1 et l'app
  suggère gentiment le Niveau 0 — l'estompage suit la LECTURE, pas le
  niveau
- Le chrono = mode « sprint de lecture » gamifié, jamais bloquant

## À trancher 🔴
- (rien — placement exact de la romanisation à l'écran = build)

Liens : [[parcours-home]] · [[grammar-flow]] · [[grammar-drills]] ·
[[multi-language]] · [[onboarding]]
