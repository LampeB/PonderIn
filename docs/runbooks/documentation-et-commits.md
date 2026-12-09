# Documentation et commits

## Première installation sur un poste

Sous Windows, depuis la racine du dépôt.

```powershell
powershell -ExecutionPolicy Bypass -File tool/install-git-hooks.ps1
```

Sous Linux ou macOS, utiliser PowerShell 7.

```bash
pwsh -NoProfile -File tool/install-git-hooks.ps1
```

Le script configure Git pour utiliser les hooks versionnés dans `.githooks/`
et rend le hook exécutable sur Unix. Git conserve le mode `100755` du hook
et ses fins de ligne LF à chaque checkout. Refaire l'installation après un
nouveau clone ou si `git config --get core.hooksPath` renvoie une autre valeur.
La CI Ubuntu installe le hook dans un dépôt jetable et vérifie qu'un vrai
`git commit` contenant un chemin interdit est refusé.

## Avant un commit

1. Lire [l'état du projet](../../PROJECT_STATUS.md) et la spécification liée.
2. Mettre à jour le document canonique affecté ; mettre à jour l'état du projet
   lorsqu'une fonctionnalité, une limite ou une priorité change réellement.
3. Préparer les fichiers puis committer. Le hook vérifie les liens Markdown et
   refuse les changements applicatifs/configuration sans fichier de
   documentation préparé. Il refuse aussi les artefacts générés ou la
   configuration privée et exige le formatage des fichiers Dart préparés.
   Les chemins Git sont lus avec leur séparateur NUL. Les accents et les sauts
   de ligne restent attachés à leur nom de fichier pendant le contrôle.
   Les suppressions applicatives, de tests et de workflows exigent aussi une
   mise à jour documentaire, dans l'index comme dans le diff de PR. Les fichiers
   supprimés ne sont pas soumis au formatage ; supprimer une ancienne donnée
   privée de la base n'est pas une nouvelle introduction de cette donnée.
   Le même contrat couvre les outils `tool/` (déploiement et validations), le pont applicatif `packages/ponderin_whisper/`, les hooks,
   profils et skills versionnés, toute la configuration GitHub, ainsi que
   les fichiers racine de dépendances, build, Patrol et configuration Git.
   Une modification isolée de ces contrôles ne peut pas éviter la documentation.
   Le contrôle des liens préparés lit les blobs Markdown et les cibles de
   l'index, avec leur casse Git. Une copie de travail différente ne remplace
   pas le contenu qui sera committé ; les liens dans un sous-module sont
   vérifiés dans l'arbre du commit épinglé.
   En PR, le garde inspecte les chemins de chaque commit absent de la branche
   de base. Supprimer un fichier interdit dans un commit suivant laisse
   le premier commit refusé.
   Garder le jeton de déploiement dans `supabase/.env.deploy` sur son poste.
   Le garde refuse ce fichier dans l'index et dans une PR. Le modèle
   [`supabase/.env.deploy.example`](../../supabase/.env.deploy.example) peut
   être versionné.

Pour vérifier une branche entière avant d'ouvrir une PR :

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tool/check-pr-policy.ps1 -BaseRef origin/main
```

L'accès habituel en écriture du dépôt est réservé à LampeB. `main`
n'exige aucune approbation. Depuis le 5 décembre, le check `PR / Review report`
lit le tableau de revue avec le script de `main` (voir
[docs/pr-validation.md](../pr-validation.md#tableau-de-revue)) ; il fait partie
des checks obligatoires et exige, depuis le 8 décembre, deux passes propres de
suite sur la tête avec huit verdicts. Pour le reste, la CI est le seul
verrou, et une PR peut modifier cette CI, ou ajouter un job qui imite le nom
d'un check. Avant d'étendre l'accès en écriture ou de
confier un jeton à un autre compte, rétablir une séparation entre auteur et
relecteur (approbation requise ou CODEOWNERS sur `.github/`, `tool/`,
`.codex/` et `.agents/`). Voir la
[décision](../decisions/2026-12-01-review-before-github.md).

## Exemption rare

Pour une modification purement mécanique qui ne change aucun contrat, lancer :

```powershell
$env:DOCS_EXEMPT = '1'
git commit -m "chore: description" -m "Docs: exempt — raison mécanique précise"
Remove-Item Env:DOCS_EXEMPT
```

Ne jamais employer cette exemption pour éviter de trancher une question produit
ou technique. Poser la question, puis documenter la réponse est le comportement
attendu.
