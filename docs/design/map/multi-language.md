# Multi-langue (règles transverses)

**Statut : 🟢 décidé**

## Décidé (utilisateur, 2026-08-13) — le sélecteur d'en-tête montre la PAIRE
- Le chip d'en-tête doit afficher la paire (« FR ↔ ES »), jamais la
  langue cible seule (« Espagnol ») — la langue de base varie d'une
  langue étudiée à l'autre pour un même utilisateur (ex. il apprend
  l'espagnol depuis le français mais le coréen depuis l'anglais),
  l'afficher évite de supposer une base fixe
- (2026-08-13, suite) Le chip d'en-tête EST le seul sélecteur de
  langue — les chips de filtre par paire proposés pour l'onglet
  Vocabulaire sont abandonnés (redondants). Tap sur le chip → feuille
  « Tes langues » : switch entre langues déjà démarrées (série et
  niveau par langue, cohérent avec [[daily-chain]]) **et** démarrer
  une nouvelle langue depuis la même feuille
- (2026-08-13, suite) Démarrer une langue = DEUX étapes explicites,
  jamais une base supposée : 1) choisir la langue à ÉTUDIER (cible),
  2) choisir depuis quelle langue on l'apprend (base — langue des
  explications/leçons). Renforce la décision ci-dessus (pas de base
  fixe) au moment précis où elle compte le plus : la création
- La paire du formulaire de liste libre est mémorisée séparément. Créer une
  liste FR→ES la rend étudiable immédiatement sans remplacer la paire active
  du plateau, du chemin ou des leçons ; seul le sélecteur d'en-tête change
  ce contexte guidé. Sans préférence de création, le formulaire reprend la
  paire active de l'en-tête.
- (2026-12-06, à confirmer par Thomas) Mes listes montre les listes de toutes les paires, sans
  filtre sur la paire de l'en-tête ; chaque carte affiche sa paire
  (« FR → KO »). Une liste libre ou importée hors des six paires guidées reste
  ainsi trouvable (comportement LIST-13).

## Décidé (utilisateur, 2026-07-22, livré en partie)
- Toute feature doit marcher pour TOUTES les paires étudiables — rien de
  coréen-only par accident
- Chaque langue affichée dans sa propre langue (autonymes) dans les
  sélecteurs
- Paires en/it/de/es livrées (v1.1) : listes par paire, voix par langue,
  validation de réponse par langue (élisions françaises, ligatures…)

## Décidé (utilisateur, 2026-08-08) — contenu par défaut multi-langue
- Catalogue de seed en N-par-langue, PAS N×M par paire :
  `assets/seed/vocab/registry.json` (listes + concepts, agnostique) +
  une couche par langue (`vocab/lang/<code>.json` : mots, exemples, notes,
  tags de genre). Toute paire ordonnée est composée au seeding
  (StarterSeeder, dédup par `seed_id`, jamais par nom)
- Vocabulaire par défaut livré pour les 6 langues (fr/en/it/de/es/ko) ;
  contenu en/it/de/es généré par LLM, revue native à planifier
  (`docs/seed-content-authoring.md`)
- Grammaire : curricula pour les 6 langues (choix utilisateur — pas
  seulement le coréen) ; format par langue cible
  (`assets/seed/grammar/<lang>/rules.json`), textes en cartes de locales
  (fr+en minimum), moteur générique (mécaniques article / conjugaison par
  personne / négation par patron / pluriel + modules par langue,
  vérifiés par test_vectors). Pilote espagnol validé puis it/fr/en/de
- Page grammaire d'une langue sans curriculum → placeholder
  `grammar.no_curriculum` (les listes marchent quand même)

## Décidé (utilisateur, 2026-08-13) — complexité par langue
- **Niveau 0** optionnel par langue : cours d'écriture avant le vocab
  (coréen : hangul) — absent pour les langues latines
- L'équilibre des TYPES de leçons varie par langue (grammaire ·
  conjugaison · écriture · prononciation) : le coréen aura beaucoup de
  prononciation (sons qui mutent selon la phrase), l'espagnol beaucoup
  de conjugaison — le curriculum de chaque langue choisit son mix,
  l'UI dit juste « leçons »
- RÈGLE DES STANDARDS (2026-08-13) : quand un choix de standard
  s'impose (romanisation, translittération, format…), on prend
  toujours **le plus récent ou le plus largement répandu** — pour le
  coréen : la romanisation révisée (RR)
- Les SYSTÈMES propres à une langue sont des leçons comme les autres :
  compteurs et double système de nombres coréens (base 10 000),
  genres allemands… — portés par des mécaniques pluggables du moteur
  (voir [[grammar-flow]])

## Décidé — périmètre linguistique de la V0 (2026-09-12)

La V0 démontre le multi-langue avec un périmètre pédagogique intentionnel,
et non toutes les combinaisons que le modèle de données pourrait composer.

- **Interfaces livrées et vérifiées** : français, anglais et coréen.
- **Paires d'étude proposées** : français → coréen, anglais → coréen,
  coréen → français.
- La préférence de ce contexte guidé est enregistrée en une valeur atomique,
  validée contre ces mêmes choix d'en-tête. Les deux anciennes clés sont
  migrées uniquement si elles forment une paire proposée complète ; une
  écriture historique interrompue (par exemple KO→KO) revient à FR→KO et ne
  déclenche pas de seeding pour une paire invalide. Une sélection pendant la
  restauration l'emporte ; les sélections concurrentes sont persistées dans
  l'ordre. La préférence du formulaire de liste libre reste distincte.
- **Public de la première bêta** : en priorité les élèves coréophones de
  français ; coréen → français est donc le parcours à valider en premier sur
  des apprenants réels.
- Le français → coréen reste un parcours principal ; anglais → coréen prouve
  que les parcours ne dépendent pas du français.
- Les autres langues et paires restent compatibles avec l'architecture, mais
  ne sont ni mises en avant ni promises comme expérience V0 complète.

Conséquences d'exécution :

1. Une interface coréenne complète est un critère de livraison, au même titre
   que les interfaces fr/en. Les nouvelles clés doivent exister dans les trois
   locales.
2. Une paire ne peut être affichée comme prête que si ses explications,
   exemples et écrans d'erreur existent dans la langue de base. Pour
   coréen → français, les cartes pédagogiques coréennes sont donc requises ;
   le repli anglais ne convient pas à la bêta.
3. Toute unité de contenu V0 doit être relue par la professeure avant d'être
   montrée à ses élèves, particulièrement registre, progression et consignes
   en coréen.

## Décidé — périmètre linguistique de la V1 (utilisateur, 2026-11-29)

Remplace la liste des paires proposées ci-dessus pour la V1. Voir la
[décision de contenu V1](../../decisions/2026-11-29-v1-content-scope.md).

- **Six directions V1** : FR→KO, EN→KO, KO→FR, KO→EN, FR→EN et EN→FR,
  toutes conditions de sortie. Interfaces fr, en et ko inchangées. Le
  sélecteur d'en-tête (V3 et ancien accueil) et la préférence par défaut
  utilisent cette seule liste `guidedLearningPairs` ; les feuilles de choix
  défilent si les six options dépassent l'écran.
- La règle 2 ci-dessus s'applique à chaque direction : KO→EN exige les
  textes coréens des règles anglaises ; le repli anglais reste refusé pour
  une base coréenne.
- La règle 3 (relecture par la professeure) est remplacée pour la V1 par une
  relecture croisée Codex + Claude adossée aux référentiels (Institut Sejong
  pour le coréen, CECRL A1 pour le français et l'anglais) et enregistrée par
  unité. Un passage humain sur le coréen reste souhaitable, sans être une
  condition de sortie.

## Proposé — pas encore vetté (Claude)
- Tagging systématique par paire (drapeaux) sur toute donnée scopée
- Scripts via le resolver existant (Hangul → Noto Sans KR, à étendre)

## À trancher 🔴
- Rien de structurel — la vigilance est dans l'exécution (chaque nouvelle
  note de cette carte doit dire sa story multi-langue)

Liens : [[parcours-home]] · [[lesson-viewer]] · [[familles]]
