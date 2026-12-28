---
status: accepted
date: 2026-12-27
owners: [Thomas]
supersedes: [2026-12-24-online-speech-fallback.md] # partly: no voice to the service without consent, except told to stay offline for an installed language
---

# Decision — Google voice typing's engine listens offline when it has the language

## Context

On Thomas's Galaxy S22 Ultra (Android 16), Korean was installed and the app
still said that the phone could not recognise it. The phone has two Google
engines, each with its own languages: Android System Intelligence
(`com.google.android.as`), the only one the app asked, had no Korean; the
speech service of voice typing (`com.google.android.tts`), where the phone's
settings add languages, had it.

Measured on that phone on 27 December, with synthetic speech:

| Request | Result |
| --- | --- |
| Android System Intelligence, Korean | refused (error 13); a download requested through the Android API had not arrived after 20 minutes |
| Google's service, no instruction, network on | 3 words of 4, and it opened its online recognizer |
| Google's service, no instruction, network off | 4 words of 4, about 5 seconds each |
| Google's service, `EXTRA_PREFER_OFFLINE`, network on | 4 words of 4, about 0.7 second, its online recognizer never opened |
| The same, German and Italian, not installed | refused (error 13), its online recognizer never opened |

## Decision

1. **The app asks the engines which languages they have** (Android 13 and
   later): the built-in one first, then Google's speech service if the
   built-in one does not say it has the language.
2. **Google's service listens without the online consent only when it says the
   language is installed**, and always with `EXTRA_PREFER_OFFLINE` (Thomas,
   27 December).
3. **No download button.** When Google's service says it lacks the language,
   the message says where to add it: Google voice typing, in the phone's
   settings. Elsewhere (before Android 13, iOS, no answer) the message stays as
   it was, since adding the language there would change nothing.

## Consequences

- This partly replaces the
  [decision of 24 December](2026-12-24-online-speech-fallback.md), where the
  service received no voice without the consent. Under the two conditions above
  it now does, on the phone. The consent still governs every other use of that
  service, and without it the app never asks for online recognition.
- `EXTRA_PREFER_OFFLINE` is a preference in Android's contract, not a promise.
  It was observed on one phone and one version of the service (210704080); the
  acceptance test of VOICE-22 checks it again, with the network on.
- In Race mode with the downloaded speech model, that model listens first, as
  before; the phone's engine listens in System mode or without the model.
- Before Android 13 an engine cannot list its languages: nothing changes there.
  Nothing changes on iOS either.

## References

- [Voice contract](../stt-improvement-plan.md); VOICE-19, VOICE-20 and
  VOICE-22 in [behaviours.md](../tests/behaviours.md).
