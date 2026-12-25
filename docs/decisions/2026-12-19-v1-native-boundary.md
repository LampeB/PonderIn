---
status: accepted
date: 2026-12-19
owners: [Thomas]
supersedes: []
---

# Decision — V1 native boundary: no store SDK, no custom link, no cloud voice

## Context

V1 is offline, with no account, subscription, AI or remote speech
([decision of 28 November](2026-11-28-offline-v1-and-release-phases.md)).
V1-04 stopped starting Supabase and RevenueCat, and V1-06 removed every screen,
route and menu of the postponed capabilities. Their dependencies and native
declarations were still in the app. Ticket V1-05
([V1 plan](../plans/2026-11-29-offline-v1.md#v1-05-isolate-the-postponed-capabilities-and-their-native-dependencies))
asks to choose between removing them and a build split, and to document it.

What each postponed dependency adds to the packaged app:

| Dependency | Native footprint | V2/V3 code that uses it |
|---|---|---|
| `purchases_flutter` (RevenueCat) | Native store SDK; the Play billing permission (`com.android.vending.BILLING`), which the store shows as in-app purchases | Purchase service, subscription offer screen (`/paywall`) |
| `ponderin://` links (`app_links`) | Android intent filter and iOS URL scheme: any app or web page can open PonderIn | Account e-mail link (`ponderin://auth`), shared list import (`ponderin://import`) |
| ElevenLabs cloud voice | None (Dart, through Supabase Edge functions) | Cloud recognizer in the voice race, premium voice |
| `supabase_flutter` | Its plugins (`app_links`, `url_launcher`) with no permission and no declaration | Auth, sync, social, AI, cloud voice: most of the V2 code |

A build split (two app shells or two `pubspec.yaml`) would keep every V2 file
compiling, but Flutter has no conditional dependency: the split doubles the
build and CI for code that is not shipped. Removing every dependency, Supabase
included, deletes most of the V2 code and its tests.

## Decision

Remove the native surface V1 does not need, and keep the Dart-only V2 code off
behind `AppConfig.accountsEnabled` (a compile-time constant, false in V1):

1. **Store**: `purchases_flutter` leaves `pubspec.yaml`, with the purchase
   service, its providers and the subscription offer screen. Premium access
   reads only the tier granted by the account server
   (`isPremiumProvider`). Subscriptions are V3
   ([subscriptions plan](../plans/2026-11-29-subscriptions-v3.md)): the store
   module comes back from the Git history with V3 (V3-04), at the
   `/paywall` address. A second compile-time constant,
   `AppConfig.subscriptionsEnabled` (false in V1 and V2, which have no
   subscription), hides the upgrade actions and the pushes to `/paywall`,
   and turns the free-plan caps off: a V2 build never reaches a missing
   screen.
2. **Links**: the Android intent filter and the iOS URL scheme for
   `ponderin://` are removed. `PonderInApp` listens for links only with
   accounts. If V2 keeps the account e-mail link or link sharing (V2-02,
   V2-16), it adds the declarations back.
3. **Cloud voice**: the quiz builds and registers the cloud recognizer only
   with accounts. In V1, a voice answer is never sent to ElevenLabs; since
   24 December the phone's own speech service, possibly online, may receive it
   only with the learner's consent
   ([decision](2026-12-24-online-speech-fallback.md)).
   The premium voice was already off (V1-04). With accounts, both stay gated
   by that single constant until V2-02 classifies TTS and STT (V2-13,
   V2-14): turning accounts on is not that decision.
4. **Supabase** stays a Dart dependency, never initialised in V1. Its plugins
   bring no permission and no declaration.

Kept on purpose: `INTERNET` (Whisper model download, V1-23), `RECORD_AUDIO`
(voice and hands-free quiz), the phone's speech recognizer and voice, local
notifications, file export and import, and the store review prompt
(`in_app_review`, no network need).

## Consequences

- The V1 Android and iOS apps declare no custom link and request no billing
  permission. CI checks the built apps with `tool/check-v1-native-surface.py`
  (merged Android manifests, built iOS `Info.plist`).
- No accidental reactivation: turning `accountsEnabled` on does not bring back
  purchases or links; each needs its code and declarations back. Until V3, a
  V2 build with accounts shows the tier granted by the server but no upgrade
  action and no free-plan cap (`subscriptionsEnabled` off).
- Accepted on 19 December 2026: Thomas chose to remove RevenueCat from the
  code (option 1 above); V3-04 brings the store module back from the Git
  history.
- The release no longer needs a RevenueCat key (`tool/build_release.ps1`,
  `docs/SETUP.md`).
- The V2 code that remains (Supabase, cloud voice, link handling) keeps its
  tests, run with accounts forced on.

## References

- Code: `pubspec.yaml`, `lib/app.dart`, `lib/main.dart`,
  `lib/presentation/providers/purchases/purchase_provider.dart`,
  `lib/presentation/screens/quiz/quiz_screen.dart`,
  `android/app/src/main/AndroidManifest.xml`, `ios/Runner/Info.plist`.
- Tests: `flows/v1_scope_flow#a V1 learner finds no sign-out, subscription, AI or`
  (no link listened for), `widget/screens/quiz_screen#V1 voice Course never sends an answer to the cloud recognizer`,
  `tool/test_check_v1_native_surface.py`.
- Catalogue: OFF-05 and OFF-12 in [behaviours](../tests/behaviours.md).
