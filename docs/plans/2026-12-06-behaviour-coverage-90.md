# Plan — 90 % des comportements couverts par un test

**Validé par Thomas le 6 décembre 2026.** Il suit le
[plan du 2 décembre](2026-12-02-tests-by-behaviour.md) : tous les comportements
Élevés ont un test (plafond à zéro) ; il s'agit maintenant de couvrir 90 % de
tout le [catalogue](../tests/behaviours.md). Seule mesure : le taux par
comportement, pas les lignes.

## Règle de calcul

- **Couvert** : ✅ (vérifié) ou 🐞 (un test enregistre un défaut connu, avec son ticket).
- **Pas couvert** : 🟡, ❌, et 📵 tant que la recette ou l'E2E sur appareil ne l'a pas prouvé.
- **Hors calcul** : ⏳ (fonction pas encore livrée).
- `tool/check-behaviours.ps1` affiche le taux et échoue si une ligne couverte
  à la base ne l'est plus sans une nouvelle raison « rétrogradé : », ou si une
  ligne non couverte sort du compte sans une nouvelle raison « reclassé : »
  (règles détaillées dans l'en-tête de `docs/tests/behaviours.md`).
- Un comportement se prouve à l'étage le plus bas. Un test plus haut ne sert
  qu'à ce qu'on ne peut pas vérifier plus bas, se dit « revalidation » et ne
  compte pas (règle de Thomas du 6 décembre). Précisé le 8 décembre : un test
  plus haut qui prouve une autre partie compte ; voir le
  [plan des revalidations](2026-12-07-revalidations.md).

Point de départ : 152 / 285 = 53 %. 90 % = 257 comportements couverts.

## Lots : 6 PR, une à la fois, par fonctionnalité

| PR | Sections du catalogue | Manques visés | Palier prévu |
|---|---|---|---|
| 1 | Mains libres (13), Voix (12) | 21 | 61 % |
| 2 | Écrire (11), Cartes (10) | 15 | 66 % |
| 3 | Préparer une session (8), commun (9), révision espacée (14), série (15) | 21 | 73 % |
| 4 | Listes (5), Mots (6), Import et export (7) | 17 | 79 % |
| 5 | Accueil (4), Progrès (18), Réglages (20) | 25 | 88 % |
| 6 | Grammaire (16), Rappels (19), Données (1, 2), Démarrage (3), Interface (21), Contenu (22) | 27 | 90 % atteint en cours de lot |

Un test qui révèle un défaut fait passer la ligne en 🐞 avec son ticket V1 ;
ces PR ne corrigent pas l'app. Un défaut probable sans ticket reste 🟡 ou ❌
avec une note, et Thomas décide du ticket. Le 6 décembre, Thomas a décidé de
corriger dans la PR 2 les défauts trouvés par la PR 1 (VOICE-01, VOICE-05,
VOICE-06, HF-11) et ceux de la PR 2 (TYPE-10, CARD-09), et de changer les
libellés du verdict Écrire (TYPE-01, TYPE-02).

## Avancement

- **PR 1** : 16 comportements couverts, 168 / 285 = 58,9 %. Reste hors de
  portée sur l'hôte HF-23 (vrai appel entrant). Une décision de Thomas
  est attendue sur VOICE-01 (« Écoute en cours » n'existe qu'en mains libres).
  Trois défauts probables, constatés à la lecture du code, attendent un
  ticket : VOICE-05 (micro refusé affiché « Pas reconnu » en voix, « pas
  entendu » en mains libres), VOICE-06 (sans moteur, « Pas reconnu » au
  lieu d'« Aucun moteur »), HF-11 (réponse mal comprise notée fausse sans
  message).
- **PR 2** : 19 comportements couverts, 187 / 285 = 65,6 % (prévu 66 %).
  Corrigés dans l'app sur décision de Thomas : VOICE-01 (« Écoute en cours »
  en voix), VOICE-05 (micro refusé : message et clavier), VOICE-06 (« Aucun
  moteur » au toucher du micro), HF-11 (réponse fausse mais proche : « pas
  bien compris — répète »), TYPE-10 (champ vide ignoré), CARD-09 (bouton
  « Écouter ») ; libellés Écrire « Correct ! » et « À revoir ! Réponse : »
  (TYPE-01, TYPE-02). Reste TYPE-12 (clavier coréen du téléphone, sur
  appareil).
- **PR 3** : 19 comportements couverts, 206 / 285 = 72,3 % (prévu 73 %).
  Corrigé dans l'app sur décision de Thomas du 6 décembre : SRS-02 (une
  carte est due dès le début de sa journée, règle de l'ADR du 4 décembre).
  L'heure de fin de session est lue sur l'horloge du jour d'étude, pour
  prouver STRK-05 (le jour civil de fin de session compte, comme le dit
  [la synchronisation](../synchronization.md)). QUIZ-04 se lit
  « carte passée sans réponse » : une réponse fausse est notée et ne revient
  pas ; l'énoncé du catalogue le dit, lecture à confirmer par Thomas. Restent hors de portée sur l'hôte SRS-10 (changement d'heure) et
  SRS-11 (changement de fuseau) : les tests tournent dans un seul fuseau.
- **PR 4** : 17 comportements couverts, 223 / 285 = 78,2 % (prévu 79 % :
  les trois fonctionnalités sont entièrement couvertes, l'écart vient de
  l'estimation). Corrigés dans l'app sur décision de Thomas du 6 décembre :
  LIST-16 (lecture en échec : message traduit, sans l'erreur brute), WORD-14
  (une paire déjà présente, casse et espaces ignorés, est refusée avec un
  message ; une autre traduction reste un nouveau mot), IO-11 (fichier de plus
  de 5 Mo refusé avec un message), IO-14 (sélecteur qui ne s'ouvre pas :
  message traduit). LIST-13 est réécrit sur décision de Thomas du 6 décembre : Mes listes montre toutes les
  paires, chaque carte affiche la sienne (« FR → KO »), car une liste libre
  peut avoir une paire hors des six de l'en-tête (décision multi-langue du
  13 août) ; filtrer la rendrait introuvable. Règle notée dans
  [multi-langue](../design/map/multi-language.md).
- **PR 5** : 17 comportements couverts, 240 / 283 = 84,8 % (prévu 88 % :
  il restait 25 manques et non 28). Corrigés dans l'app sur décision de
  Thomas du 6 décembre : HOME-07 (« Reprendre » suit la dernière liste
  étudiée, sur l'accueil et le chemin du jour), V1-12 (Progrès ouvert en
  onglet n'a plus de Retour qui échoue ; depuis le profil, Retour y revient),
  V1-13 (totaux de sessions et de cartes sur tout l'historique, un mot maîtrisé
  dans les deux sens compte une fois, unité de série traduite). V1-13 reste
  ouvert sur trois points : « Maîtrisés » qui reprend le dernier bilan
  (STAT-03 en 🟡), le format des nombres et du pourcentage (STAT-08 en 🟡) et
  la mesure du coût sur un gros volume. Les bilans enregistrés avant la
  correction gardent leur compte doublé (décision de Thomas du 6 décembre). Reclassés ⏳ : HOME-03 (le libellé
  « M mots à découvrir » a été retiré le 27 novembre, car son nombre était
  inventé) et HOME-12 (le plan du jour figé reste à construire). Restent
  partiels : SETG-03 et SETG-04 (langue de toute l'interface), SETG-07 (les
  enregistrements gardent leur tonalité), SETG-09 (durée d'écoute).
- **PR 6** : 17 comportements couverts, 257 / 283 = 90,8 %, **objectif
  atteint**. Vérifiés : GRAM-03, GRAM-04, GRAM-05, GRAM-09, GRAM-10, GRAM-16,
  OFF-08, REM-05, REM-06, REM-08, REM-13, LIFE-06, LIFE-11. Défauts enregistrés
  par un test qui les décrit : OFF-11 (bandeau hors ligne qui parle encore de
  synchronisation sur l'accueil et les listes, V1-06), UI-05, UI-06 et UI-07 (noms pour le lecteur d'écran,
  tailles de cible et contrastes des onglets, V1-11). V1-11 est élargi à ces trois
  défauts (décision de Thomas du 6 décembre). Défauts probables sans ticket, laissés tels quels : OFF-09
  (un démarrage en échec ouvre l'accueil sans « Réessayer ») et UI-10 (Retour
  système sur la racine d'un onglet quitte l'app).
- **Après la PR 6** : sur décision de Thomas du 6 décembre, OFF-09 et UI-10
  reçoivent un ticket, V1-24 (message et « Réessayer » au démarrage) et V1-25
  (Retour système sur la racine des onglets). Un test décrit chaque défaut ;
  les deux lignes passent en 🐞 : 259 / 283 = 91,5 %.
