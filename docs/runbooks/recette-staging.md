# Acceptance testing on staging

The hosted Supabase project is the **dev and test** environment: there is no
production yet. A separate production project will be created at release.

So that the address used by the acceptance-testing app says it is a test
environment, a Cloudflare Worker named `ponderin-staging` relays all the
traffic to this project: `https://ponderin-staging.<account>.workers.dev`.
Claude can then create its own test accounts and use the app freely, with
nothing to install on the PC (no WSL, no Docker).

The debug build and the future production build keep reaching Supabase
directly. The relay adds a few milliseconds per request; Cloudflare's free plan
covers 100,000 requests a day.

(The file and tool names keep the word "recette", French for acceptance
testing: `tool/recette_env.py`, `.env.recette.json`. They will be renamed in a
later batch.)

## Setup (once)

1. Create a free account on [dash.cloudflare.com](https://dash.cloudflare.com).
2. **Workers & Pages → Create → Create Worker**, name it
   `ponderin-staging`, then **Deploy**. On the way, Cloudflare asks for a
   `workers.dev` subdomain for the account (for example `ponderin`).
3. **Edit code**: replace all the content with
   [`tool/staging-relay/worker.mjs`](../../tool/staging-relay/worker.mjs),
   then **Deploy**.
4. **Settings → Variables and Secrets**: add the `SUPABASE_URL` variable
   with the project URL (`https://<ref>.supabase.co`, shown in Supabase
   under *Project Settings → API*), then **Deploy**.

Check: `https://ponderin-staging.<account>.workers.dev/auth/v1/settings` with
the header `apikey: <anon key>` returns the JSON of the authentication
settings.

## Building the acceptance-testing app

```powershell
python tool/recette_env.py https://ponderin-staging.<account>.workers.dev
flutter build apk --release --dart-define-from-file=.env.recette.json
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

`tool/recette_env.py` copies `.env.json`, replacing only `SUPABASE_URL`, and
refuses any address that is not https or whose first segment is not
`staging`, `test` or `recette`, alone or as a suffix (`ponderin-staging`).
`.env.recette.json` stays out of Git.

It also adds `TEST_TOOLS=true` and the commit (`GIT_SHA`): the
acceptance-testing build has the hidden admin screen, opened by a two-finger
long press on the Settings page ([test tools](../test-tools.md)). The commit is
read when the script runs: run the script again before every
acceptance-testing build.

The credentials of the accounts Claude creates for acceptance testing stay on
the machine that created them, outside the repository.

## Cutting off or changing the target

- Cut off acceptance-testing access: delete the `SUPABASE_URL` variable from
  the Worker (it then answers 503) or delete the Worker.
- Point acceptance testing at another project: change `SUPABASE_URL` on the
  Worker, without rebuilding the app.

## Known limits

- Links that Supabase sends by email still point to `<ref>.supabase.co`. Since
  sign-ups are confirmed automatically, acceptance testing does not depend on
  them.
