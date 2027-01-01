# Proof that V1 works with no network

Ticket [V1-17](../plans/2026-11-29-offline-v1.md#v1-17-prove-that-the-app-works-with-no-network-from-the-first-launch).
The Flow tests see only the requests of Dart code, on a computer. This proof
runs the real app on an Android 14 emulator and also watches its native code.
It is part of the [offline suite](writing-tests.md#210-offline-suite-patrol_testoffline),
`e2e-offline.yml`: every night, by hand, and on the PRs that touch the app, its
assets or its packages, because the journey crosses the whole app.

## What is proved, and how

| Question | Proof |
|---|---|
| Does a fresh install work with no network? | The script erases the app's data, turns airplane mode on and checks that the phone no longer reaches the machine that runs it. Then `no_network_test.dart` opens the app, creates a list, adds two words, does a flashcard session, imports a file through Android's file app, reads My sessions and changes the theme. |
| Is everything kept? | A second test, after the app is stopped and still with no network, finds the words, the imported list, the session in My sessions, the theme and the same review dates. |
| Does the app try to use the network? | The same journey runs on a fresh install on a phone that has a network. The phone hands everything that leaves it under the app's Android number, from Dart or native code, to an interface that leads nowhere and counts the packets. The name lookups that Android sends for the app are among them. One packet fails the test. The app therefore believes it is connected, and a request would get no answer. |
| Does the counter see anything? | Before and after the journey, the script sends a packet by IPv4, another by IPv6, and looks up a name, all under the app's number. If the count does not rise each time, the test fails. |
| What is in the app? | Neither build is given a key or a server address: the one in the code is a placeholder. `build-apk.yml`, started by hand, builds the release APK and `tool/inspect_apk.py` refuses in it an unexpected permission or a known remote service SDK (V1-19). The tested app is not inspected: it also holds the test tools (Patrol), with a permission and libraries that the release does not have. |

Each run shows in its log and its summary the commit, the SHA-256 of the tested
APK, and the count before and after the journey.

## The two uses of the network in V1

Both need the learner's consent, asked before the first microphone when they
can be useful: the model only under Race while it is not installed, the online
service only on Android.

**The speech model.** The app itself uses the `INTERNET` permission for one
feature: downloading the Whisper model (about 142 MB, from huggingface.co), which recognises speech on
the phone. A voice or hands-free quiz under Race asks first when the model is missing, even after an earlier yes, but not after a refusal (V1-23, VOICE-13); after a refusal nothing is
downloaded and the phone's own recogniser is used (VOICE-14). A file refused by
its checksum is not downloaded again until the learner asks; any other failure
is not tried again on its own before a restart of the app (VOICE-18). The model is not
in the APK.

**The online speech service.** When the engine that listens on the phone fails, or
when the phone has none, a spoken
answer can go to the phone's speech service, usually Google's, which may work
online ([decision of 24 December](../decisions/2026-12-24-online-speech-fallback.md)).
The app asks once; without the consent it never sends it the voice (VOICE-19),
except on Android 13 and later, for a language that Google's service says is
installed, told to stay offline (VOICE-22,
[decision of 27 December](../decisions/2026-12-27-google-offline-engine.md)).
The service sends the voice from its own process: the counter above would not
see it.

The journey above has no voice answer, so it never asks either question.

## Limits

- The tested app is the debug build, without `TEST_MODE`, which would skip the
  starter lists and the voice. Its language is set to French. The release build
  is inspected by `build-apk.yml` (V1-19), not run here.
- Only what the app itself sends is counted. Android's voice reads the words
  aloud and its recogniser listens to the answers in their own processes:
  whether they work with no network depends on the phone and its installed
  languages.
- For this test, the script adds the IPv6 address of `localhost` to the phone's
  own list of names: the test tool asks for it, and Android would otherwise look
  it up on the network under the app's number.
- The app stays open 10 seconds after the watched journey: a request that it
  would make later is not seen.
- The Whisper download, and voice answers in general, are to be checked on a phone
  (V1-20).
- The app is closed and opened again; the phone is not restarted here (the
  reminders are tested after a restart, REM-14).
