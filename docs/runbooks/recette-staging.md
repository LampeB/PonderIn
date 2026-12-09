# Recette sur « staging »

Le projet Supabase hébergé est l'environnement de **dev et de test** : il n'y a
pas encore de prod. Un projet de prod séparé sera créé à la publication.

Pour que l'adresse utilisée par l'app de recette dise qu'il s'agit d'un
environnement de test, un Cloudflare Worker nommé `ponderin-staging` relaie tout
le trafic vers ce projet : `https://ponderin-staging.<compte>.workers.dev`. Claude peut
alors créer ses propres comptes de test et utiliser l'app librement, sans
aucune installation sur le PC (ni WSL, ni Docker).

La version debug et la future prod continuent de joindre Supabase directement.
Le relais ajoute quelques millisecondes par requête ; l'offre gratuite de
Cloudflare couvre 100 000 requêtes par jour.

## Mise en place (une fois)

1. Créer un compte gratuit sur [dash.cloudflare.com](https://dash.cloudflare.com).
2. **Workers & Pages → Create → Create Worker**, le nommer
   `ponderin-staging`, puis **Deploy**. Cloudflare demande au passage un sous-domaine
   `workers.dev` pour le compte (par exemple `ponderin`).
3. **Edit code** : remplacer tout le contenu par
   [`tool/staging-relay/worker.mjs`](../../tool/staging-relay/worker.mjs),
   puis **Deploy**.
4. **Settings → Variables and Secrets** : ajouter la variable `SUPABASE_URL`
   avec l'URL du projet (`https://<ref>.supabase.co`, visible dans Supabase
   sous *Project Settings → API*), puis **Deploy**.

Vérification : `https://ponderin-staging.<compte>.workers.dev/auth/v1/settings` avec
l'en-tête `apikey: <clé anon>` renvoie le JSON des réglages d'authentification.

## Construire l'app de recette

```powershell
python tool/recette_env.py https://ponderin-staging.<compte>.workers.dev
flutter build apk --release --dart-define-from-file=.env.recette.json
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

`tool/recette_env.py` recopie `.env.json` en remplaçant seulement
`SUPABASE_URL`, et refuse toute adresse qui n'est pas en https ou dont le
premier segment n'est pas `staging`, `test` ou `recette`, seul ou en suffixe
(`ponderin-staging`). `.env.recette.json`
reste hors de Git.

Il ajoute aussi `TEST_TOOLS=true` et le commit (`GIT_SHA`) : la build de
recette a l'écran admin caché, ouvert par un appui long à deux doigts sur
la page Paramètres ([outils de test](../test-tools.md)). Le commit est lu quand le script tourne :
relancer le script avant chaque build de recette.

Les identifiants des comptes que Claude crée pour la recette restent sur la
machine qui les a créés, hors du dépôt.

## Couper ou changer de cible

- Couper l'accès de la recette : supprimer la variable `SUPABASE_URL` du
  Worker (il répond alors 503) ou supprimer le Worker.
- Pointer la recette vers un autre projet : changer `SUPABASE_URL` sur le
  Worker, sans reconstruire l'app.

## Limites connues

- Les liens envoyés par mail par Supabase pointent toujours vers
  `<ref>.supabase.co`. Les inscriptions étant confirmées automatiquement, la
  recette n'en dépend pas.
