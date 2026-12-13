---
status: accepted
date: 2026-12-13
owners: [Thomas]
supersedes: [2026-11-23-ponder-working-name]
---

# Decision — PonderIn everywhere, technical identifiers included

## Context

On 23 November the [working name decision](2026-11-23-ponder-working-name.md)
kept the old technical identifiers (`vocab_kr`, `com.vocabkr.vocab_kr`,
`vocabkr://`) until a final name and namespace were chosen. On 13 December
2026 the repository became presentable (license, PonderIn in the docs). Thomas
then chose a complete rename: one name, PonderIn, and no VocabKR left in the
app, its identifiers or the agent instructions.

The app has no public release and no store listing: the only installs are
development and acceptance-testing builds.

## Decision

The name is written **PonderIn** in the app's texts (title, splash screen,
welcome screen, the 7 translations, Android label, iOS display name and
permission texts), the agent instructions (`AGENTS.md`, `.agents`, `.codex`)
and the code identifiers (`PonderInApp`, `PonderInLocalization`,
`PonderInWhisper`). The technical identifiers change too:

| What | Before | After |
|---|---|---|
| Dart package | `vocab_kr` (`package:vocab_kr/…`) | `ponderin` (`package:ponderin/…`) |
| Android application id and namespace | `com.vocabkr.vocab_kr` (debug: `.debug`) | `com.lampeb.ponderin` (debug: `com.lampeb.ponderin.debug`) |
| iOS bundle id | `com.vocabkr.vocabKr` | `com.lampeb.ponderin` |
| Link scheme (auth callback, list import) | `vocabkr://` | `ponderin://` |
| Platform channels | `vocab_kr/…` | `ponderin/…` |
| Exported list file | `<list>_vocabkr.json` | `<list>_ponderin.json` |

Deliberately unchanged, because they name data or accounts that already exist
outside the code:

- the local database name `vocab_kr_db` (renaming it would lose the local data
  of the web build, whose origin does not change);
- the E2E account marker `e2e_managed_by: vocabkr` and the
  `vocabkr-e2e-…@example.invalid` emails (stored on the existing Supabase test
  accounts, and checked by migration 009, which is already applied), and the
  STT lab account `stt.lab@vocabkr.com`;
- the RevenueCat product ids `vocab_kr_premium_*` (subscription is out of V1;
  they change with the store setup);
- the sync headers `X-Ponderin-Sync-*` (they already carry the name; header
  names are case-insensitive and migration 016 reads them in lower case);
- applied migrations, dated decision records and archives.

## Consequences

- An Android or iOS install with the old id is a different app: the new build
  installs beside it, with an empty local database, and the user signs in
  again. Uninstall the old one by hand. There is no migration, since there is
  no public user.
- Supabase must accept the new auth callback: Thomas adds
  `ponderin://auth/callback` to the redirect URLs of the project (Auth, URL
  configuration). Until then, a sign-in that returns through the link fails.
- Share links already sent as `vocabkr://import?token=…` no longer open the
  app. Sharing is out of V1.
- The Patrol E2E tests target `com.lampeb.ponderin.debug` (`patrol.toml`).

## References

- [Working name decision of 23 November](2026-11-23-ponder-working-name.md)
- [Project status](../../PROJECT_STATUS.md)
- [Setup](../SETUP.md)
