# Pratique libre (entrée dans Étudier)

**Statut : 🟢 feuille confirmée le 27 novembre 2026** ·
l'entrée vit sur le plateau Parcours, dans « Choisir une activité ».

## Décidé (utilisateur)
- v1 : la langue d'abord, puis listes scindées « en cours d'étude » /
  « pas encore étudiées », œil de prévisualisation (2026-07, livré) —
  ces acquis sont conservés

## Portée de la feuille livrée
- La paire est celle choisie dans l'en-tête du plateau, affichée dans la feuille.
- Trois choix : **Quoi → Sens → Mode**, puis lancement direct du quiz.
- Les sources utilisent les capacités existantes : cartes dues, mots en cours
  d'apprentissage ou liste personnelle/importée de la paire active. Le filtre
  dédié aux mots difficiles reste à livrer ; il n'est pas assimilé aux mots
  simplement commencés.
  Le choix direct de liste utilise les copies d'origine `user`, qui comprennent
  les créations personnelles et imports. Les copies automatiques `starter` et
  les autres origines catalogue ne sont pas proposées comme listes directes ;
  leurs cartes restent disponibles par les sources de révision correspondantes.
- L'aperçu des mots et les groupes de listes étudiées/non étudiées sont conservés.
  Les groupes attendent une lecture confirmée de l'historique d'étude. Pendant
  son chargement ou après erreur, les listes restent sélectionnables sans statut
  d'étude inventé, avec une relance locale de cette seule lecture. Les commandes
  d'aperçu annoncent aussi le nom de leur liste dans les trois locales V0.
- La session courte utilise le plafond existant de 20 cartes ; le bouton
  indique ce plafond, réduit au nombre de cartes jouables de la source, de
  la paire et du sens sélectionnés lorsqu'il est inférieur. Un choix sans
  carte ne peut pas lancer le quiz ; un pool devenu vide permet de réessayer
  ou revenir, sans bilan artificiel.
  Le chargement revalide la paire ordonnée et les mêmes variantes jouables que
  le compteur. Une consigne ou réponse vide après normalisation ne fournit pas
  une carte, même si sa ligne existait déjà en SQLite. Une variante secondaire
  jouable peut fournir le mot principal et son audio. Un changement de paire
  entre sélection et chargement laisse un état vide récupérable.
  Une carte annoncée est distribuée une seule fois : le remplissage utilise
  l'autre sens disponible ou les cartes déjà planifiées de la liste, sans
  répéter une carte pour atteindre le plafond. Les cartes dues restent seules
  éligibles lorsque la source choisie est « cartes dues ».
  Il n'y a pas de quatrième sélecteur de quantité dans la feuille.
  Le libellé de lancement indique des **cartes** : un concept jouable dans
  les deux sens annonce et lance deux cartes, dans les trois locales V0.
- Les choix initiaux sont cartes dues, deux sens et flashcards. La mémorisation
  des derniers choix et le réglage de quantité ne sont pas livrés.
- Liste non étudiée → lancement immédiat possible ; Découvrir peut être
  proposé comme première étape du parcours, mais ne bloque jamais la pratique
  libre (décision utilisateur, 2026-09-12)

## Décidé (utilisateur, 2026-08-21)
- **Bottom sheet confirmé** — la maquette du playground (3 choix : quoi,
  sens, mode, puis « Lancer ») est validée telle quelle, pas de plein
  écran

## Décidé (utilisateur, 2026-11-27)
- Après comparaison des deux maquettes, l'utilisateur retient **2/2**, la
  feuille prévue en août. Le configurateur complet reste disponible pour
  les parcours de leçon et les entrées existantes ; la pratique libre du
  plateau utilise la feuille à trois choix.
- Depuis le détail d'une liste, l'action « Préparer la session » ouvre le
  configurateur complet existant avec cette liste et sa paire, y compris
  hors des trois paires mises en avant dans l'en-tête. Sens, mode et quantité
  y restent réglables ; les raccourcis Cartes/Mains libres et le retour au
  détail conservent leurs rôles.
  Le configurateur conserve aussi l'historique d'étude comme inconnu pendant
  chargement/erreur, sans classer les listes « pas encore étudiées ». Elles
  restent sélectionnables et une relance locale recharge seulement cet
  historique. Les groupes n'apparaissent qu'après confirmation. Sa lecture
  s'arrête avec l'accordéon Liste fermé ou la route couverte, puis reprend
  à la réouverture. Plateau et feuille partagent leur compteur en deux sens.
  Le plateau et le chemin observent ce compteur seulement si leur route et
  celle du shell sont visibles. Au départ du dernier consommateur visible,
  l'abonnement SQLite et son minuteur s'arrêtent ; le retour ouvre une nouvelle
  lecture, inconnue jusqu'à confirmation. Deux surfaces visibles partagent
  toujours la même requête.

## À trancher 🔴
- (rien — bottom sheet tranché ; l'entrée en pastille sous le parcours
  reste la forme testée)

Liens : [[navigation]] · [[quiz-canvas]] · [[vocab-flow]]
