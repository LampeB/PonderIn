# Proof that V1 works with no network

Ticket [V1-17](../plans/2026-11-29-offline-v1.md#v1-17-prove-that-the-app-works-with-no-network-from-the-first-launch).
The Flow tests see only the requests of Dart code, on a computer. This proof
runs the real app on an Android 14 emulator and also watches its native code.
It is part of the [offline suite](writing-tests.md#210-offline-suite-patrol_testoffline),
`e2e-offline.yml`: every night, by hand, and on the PRs that touch its paths.

## What is proved, and how

| Question | Proof |
|---|---|
| Does a fresh install work with no network? | The script erases the app's data, turns airplane mode on and checks that the phone no longer reaches the machine that runs it. Then `no_network_test.dart` opens the app, creates a list, adds two words, does a flashcard session, imports a file through Android's file app, reads the statistics and changes the theme. |
| Is everything kept? | A second test, in a new process and still with no network, finds the words, the imported list, the session in the statistics, the theme and the same review dates. |
| Does the app try to use the network? | The same journey runs on a fresh install with the network **on**. The emulator's firewall counts every packet that leaves the phone under the app's Android number, and Android's own log of name lookups gives those the app asked for. Both see Dart and native code alike. One packet or one lookup fails the test. |
| Does the counter see anything? | Before and after the journey, the script sends a packet and looks up a name under the app's number. If either count does not rise, the test fails. |
| What is in the tested app? | The app is built with no key and no server address. `tool/inspect_apk.py` reads the APK of the run and refuses an unexpected permission or a known remote service SDK. |

Each run keeps `apk.txt` for 7 days in its `e2e-offline-logs` file: the commit,
the SHA-256 of the APK, its permissions and its native libraries. The job
summary shows the commit, the SHA-256 and the two counts.

## The one use of the network in V1

The app keeps the `INTERNET` permission for one feature: downloading the
Whisper model (about 142 MB, from huggingface.co), which recognises speech on
the phone. The app asks first (V1-23, VOICE-13); after a refusal nothing is
downloaded and the phone's own recogniser is used (VOICE-14). The model is not
in the APK. The journey above does not use voice, so it never asks.

## Limits

- The tested app is the debug build, without `TEST_MODE`, which would skip the
  starter lists and the voice. Its language is set to French. The release build
  is inspected by `build-apk.yml` (V1-19), not run here.
- Only what the app itself sends is counted. Android's voice reads the words
  aloud and its recogniser listens to the answers in their own processes:
  whether they work with no network depends on the phone and its installed
  languages.
- The Whisper download, and voice answers in general, are checked on a phone
  (V1-20).
- The app is closed and opened again; the phone is not restarted here (the
  reminders are tested after a restart, REM-14).
