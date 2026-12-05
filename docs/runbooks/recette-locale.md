# Recette sur téléphone avec un Supabase local

Décision du 5 décembre 2026 (Thomas) : la recette manuelle sur appareil se fait
contre un **Supabase local** lancé sur le PC de développement, jamais contre le
projet hébergé. Le projet hébergé actuel sert au développement ; une
production dédiée sera créée à la publication. Sur cet environnement local, un
agent peut créer ses propres comptes et se connecter lui-même, y compris pour
tester inscription, connexion et déconnexion, sans intervention de Thomas.

## Installation unique (avec Thomas, droits administrateur)

Sur Windows, une seule fois, devant le PC :

1. PowerShell administrateur : `wsl --install -d Ubuntu`, valider la fenêtre
   UAC, puis redémarrer.
2. Installer Docker Desktop (gratuit en usage personnel), activer l'intégration
   WSL pour Ubuntu dans *Settings > Resources > WSL integration*.

Tout le reste se fait sans droits administrateur.

## Démarrer l'environnement

Dans Ubuntu (WSL), depuis un clone du dépôt :

```bash
python3 tool/local-supabase.py install ~/.local/supabase-cli   # CLI épinglée
export SUPABASE_CLI=~/.local/supabase-cli/supabase
python3 tool/local-supabase.py start ~/recette-stack            # migrations + fonctions
python3 tool/recette_env.py ~/recette-stack/status.json         # écrit .env.recette.json
```

`start` exige Deno (version vérifiée par `tool/deploy-edge-functions.py`).
La configuration générée désactive la confirmation par email : une inscription
ouvre directement une session. Mailpit reste disponible pour le parcours
« mot de passe oublié ».

## Lancer l'app de recette sur le téléphone

Depuis Windows (téléphone branché, débogage USB autorisé) :

```powershell
adb reverse tcp:54321 tcp:54321
flutter run --profile --dart-define-from-file=.env.recette.json
```

Seules les builds debug et profile autorisent le HTTP en clair, et seulement
vers `127.0.0.1` et `localhost` (`android/app/src/{debug,profile}/res/xml/network_security_config.xml`).
Une build release reste en HTTPS uniquement et ne peut pas viser la stack locale.

Mettre l'app à jour par-dessus (`flutter run` ou `adb install -r`), sans
désinstaller : la session ouverte et les données locales sont conservées.

## Comptes

Les comptes de cet environnement ne sont pas des secrets : ils n'existent que
dans la stack locale et disparaissent avec `python3 tool/local-supabase.py stop
~/recette-stack`. Les créer depuis l'app (inscription) ou avec la clé
`SERVICE_ROLE_KEY` de `status.json`. Ne jamais réutiliser ces fichiers pour le
projet hébergé.

## Arrêter

```bash
python3 tool/local-supabase.py stop ~/recette-stack
adb reverse --remove-all
```
