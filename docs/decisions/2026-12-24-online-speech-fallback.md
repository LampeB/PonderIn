---
status: accepted
date: 2026-12-24
owners: [Thomas]
supersedes: []
---

# Decision — The phone's online speech service stays as a fallback, with consent

> Points 1 and 3 and the default service's "cannot tell which" are partly
> replaced by the [decision of 27 December](2026-12-27-google-offline-engine.md): on Android 13
> and later, Google's service told to stay offline listens without this consent
> when it says the language is installed.

## Context

During the V1 acceptance test (Galaxy S22 Ultra, Android 16), Korean was never
recognised in hands-free. The phone does not have Android's offline Korean
model: its recognizer refused each of the 10 listenings (error 13). The app
took the refusal for a silence and asked the learner to repeat. On the third
attempt it sent the recording to the phone's speech service, usually Google's,
which may work online. Nothing told the learner so, and the V1 documents
announced a single use of the network, the Whisper model download.

## Decision

1. **The phone's speech service stays as a fallback** (Thomas, 24 December),
   only after the engine that listens on the phone failed or when the phone has
   none, and, under Race, with a network.
2. **The app asks first.** Before the first microphone, a voice or hands-free
   quiz says that the voice can be sent to that service and offers "Accept" or
   "Stay offline" (`quiz.online_speech_accept`, `quiz.online_speech_refuse`).
   The answer is asked once and can be changed in the settings. Terms of use
   alone are not enough: Google Play asks for a
   [disclosure in the app](https://support.google.com/googleplay/android-developer/answer/10144311).
3. **Without the consent, the app sends no voice**, under Race and System alike.
   Closing the question with Android's Back is not an answer: nothing is sent
   and the next quiz asks again.
4. **A missing language is not a silence.** The app passes at once to the next
   engine that is ready, without a new cue unless the learner has already
   spoken or waited, and does not try the refused engine again during the
   session. An installed Whisper model that is still loading is waited for,
   8 seconds at most. With no engine left, a message names the
   language and the card shows the keyboard, in hands-free too. If the online
   service was the last one left and fails for another reason, the message says
   so and the keyboard shows too.
5. **While Whisper listens, a failure of the online service asks to try
   again** (Thomas, 25 December). Whisper still works and may understand the
   next try, and the failure may be passing: the usual retries go on, without
   the keyboard.

## Consequences

- Under Race, the order of the engines does not change: when Whisper listens
  and does not recognise the right answer, the same recording goes to the
  service. The phone's own recognizer cannot read a recording, and trying it
  would ask the learner to repeat.
- Under Race, the service needs Android 13: on an older phone where no engine
  of the phone can listen, the card goes to the keyboard. System can use it on any version.
- System no longer opens the phone's default service directly: it listens on
  the phone first, and uses that service only with the consent. The default
  service may work offline or online: the app cannot tell which.
- On iOS the app listens on the phone only. The question and the setting are
  Android's.
- ElevenLabs stays off in V1. It is behind the same consent in the code, but
  this text does not name it: V2 needs its own question before it returns.
- The terms of use and the privacy policy, still to be written before any
  publication, must say it too.
- This completes points 3 to 5 of the
  [decision of 30 November](2026-11-30-v1-hands-free-quiz.md) and point 3 of
  the [native boundary decision](2026-12-19-v1-native-boundary.md).

## References

- [Voice contract](../stt-improvement-plan.md), [offline proof](../tests/offline-proof.md).
- Behaviours VOICE-19 and VOICE-20 in [behaviours.md](../tests/behaviours.md).
