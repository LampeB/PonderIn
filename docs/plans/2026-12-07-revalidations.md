# Revalidations : les marquer dans le catalogue

Plan validé par Thomas le 7 décembre 2026 (choix « Valider tel quel »), après
le lot « Barre empilée » du [plan du tableau de bord](2026-12-05-dashboard-example-look.md).

Règle de Thomas (6 décembre) : un comportement compte une seule fois, à
l'étage le plus bas qui le teste. Un test plus haut n'est accepté que s'il
vérifie ce qu'on ne peut pas vérifier plus bas ; il le dit clairement et ne
compte dans aucune mesure.

Précision de Thomas (8 décembre) : « la règle et l'écran pour moi c'est deux
choses différentes donc ça se tient de compter les deux tests mais juste faut
pas dire que ça teste la même chose ». Un test plus haut qui prouve une autre
partie du « alors » compte donc, et le dit ; seul un test qui refait la même
vérification est une revalidation.

## Lots : 2 PR, une à la fois, puis le lot 2 (Tendance) du tableau de bord

1. **R1 : convention, contrôle CI et tri.**
   - Dans `docs/tests/behaviours.md`, une preuve au-dessus de l'étage le plus
     bas porte juste après sa référence « (partie : ce qu'elle prouve de
     plus) » si elle prouve une autre partie du « alors », ou « (revalidation :
     la même vérification, refaite dans le contexte de cet étage) » si elle refait la même vérification.
   - `tool/check-behaviours.ps1` refuse une preuve plus haute sans note, une
     note vide, mal écrite, posée sur l'étage le plus bas ou qui ne suit pas
     directement sa preuve, une preuve hors des dossiers de la pyramide, et une ligne dont
     toutes les preuves ont une note. Ses cas sont dans
     `tool/test-check-behaviours.ps1`.
   - Le tri des comportements prouvés à plusieurs étages : chaque preuve plus
     haute reçoit sa note, ou est retirée si elle ne vérifie rien de plus
     (doublon) ou porte sur autre chose (hors sujet). Sur une ligne 🐞, le
     test qui fige le défaut compte, et un test plus bas qui passe est retiré.
     Le tableau des décisions est dans la PR.
2. **R2 : tableau de bord.** La page lit ces notes : une revalidation est
   exclue des mesures parce qu'elle est marquée, et apparaît comme
   « revalidation » dans l'onglet Behaviours ; une partie compte, et apparaît
   comme « partie ». Les textes de la page qui disent encore qu'un test plus
   haut ne compte jamais (`tool/test_dashboard.py`) sont repris dans ce lot. Un test de l'étage le plus bas
   sauté un soir laisse le comportement à 0 ce soir-là (il ne passe pas à
   l'étage du dessus).
