# Revalidations : les marquer dans le catalogue

Plan validé par Thomas le 7 décembre 2026 (choix « Valider tel quel »), après
le lot « Barre empilée » du [plan du tableau de bord](2026-12-05-dashboard-example-look.md).

Règle de Thomas (6 décembre) : un comportement compte une seule fois, à
l'étage le plus bas qui le teste. Un test plus haut n'est accepté que s'il
vérifie ce qu'on ne peut pas vérifier plus bas ; il le dit clairement et ne
compte dans aucune mesure.

## Lots : 2 PR, une à la fois, puis le lot 2 (Tendance) du tableau de bord

1. **R1 : convention, contrôle CI et tri.**
   - Dans `docs/tests/behaviours.md`, une preuve au-dessus de l'étage le plus
     bas porte « (revalidation : ce que seul cet étage vérifie) » juste après
     sa référence.
   - `tool/check-behaviours.ps1` refuse une preuve plus haute sans cette note,
     une note vide ou posée sur l'étage le plus bas, et une ligne qui n'a que
     des revalidations. Ses cas sont dans `tool/test-check-behaviours.ps1`.
   - Le tri des comportements prouvés à plusieurs étages : chaque preuve plus
     haute est marquée revalidation avec sa raison, ou retirée si elle ne
     vérifie rien de plus (doublon). Une preuve plus basse qui ne vérifie pas le « alors » tel que l'utilisateur le voit (ou le défaut d'une ligne 🐞) est retirée, et la plus haute compte alors sans note. Le tableau des décisions est dans la PR.
2. **R2 : tableau de bord.** La page lit ces notes : une revalidation est
   exclue des mesures parce qu'elle est marquée, et apparaît comme
   « revalidation » dans l'onglet Behaviours. Un test de l'étage le plus bas
   sauté un soir laisse le comportement à 0 ce soir-là (il ne passe pas à
   l'étage du dessus).
