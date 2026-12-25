---
status: accepted
date: 2026-11-30
owners:
  - Thomas
supersedes: []
---

# Hands-free quiz mode brought back into V1 (phone + Whisper)

## Context

The [V1 plan](../plans/2026-11-29-offline-v1.md) excluded TTS and STT from V1
(target, V1-01, V1-05, V1-06, acceptance V1-20). Yet the **hands-free** quiz
mode (`QuizMode.handsFree`) is already delivered on main: reading the question
aloud, 3·2·1 countdown, beep, listening, analysis, "not heard, try n/3",
skip/repeat commands (`lib/presentation/screens/quiz/hf_cue.dart`,
`quiz_screen.dart`, `lib/services/quiz_orchestration/voice_turn_machine.dart`).
It relies on:

- the phone's voice (`flutter_tts`, `FlutterTtsService`); ElevenLabs is only
  enabled by `AppConfig.enableElevenLabsTTS`;
- the phone's recognition (`speech_to_text`, "System" engine) and, in "Race"
  mode (default), on-device Whisper through `ponderin_whisper` (whisper.cpp),
  whose model of about 142 MB is downloaded on first use.

On 30 November Thomas asked to put this mode back into the V1 scope, and chose
to keep **phone + Whisper** rather than the phone's engine alone.

## Decision

1. **The hands-free quiz mode is part of V1.** It is an exit condition just
   like flashcards and typing.
2. **Speech synthesis: the phone's voice only** (`flutter_tts`). No ElevenLabs
   call and no remote audio in V1.
3. **Recognition: the phone's engine + on-device Whisper** ("Race" mode). No
   remote recognition service (ElevenLabs STT) in V1. Since 24 December the
   phone's own speech service, usually Google's and possibly online, is a
   fallback after the one that listens on the phone, or when the phone has
   none, only with the learner's consent
   ([decision](2026-12-24-online-speech-fallback.md)).
4. **Framed exception to the "no downloaded model" rule**: only the Whisper
   model may be downloaded, and only after the user's explicit consent (size
   shown). Without this model, or without network, the hands-free mode works
   with the phone's engine alone. The application stays usable from its first
   launch without network.
5. **Microphone**: capture only happens in a hands-free quiz started by the
   user. A permission refusal or unavailable recognition leads to a clear
   message and a fallback to typing mode, never to a dead end.
6. Still outside V1: the "Voice" mode with a manual microphone is not an exit
   condition (it shares the pipeline and may stay visible if V1-06 finds it
   coherent), Level 0 stays without audio, the STT lab and the corpus stay
   diagnostic tools (`STT_DIAGNOSTICS`).

## Consequences

- V1 plan: the target, V1-01, V1-05, V1-06 and the acceptance (V1-20) are
  updated; a batch **V1-23** carries the remaining work.
- The network stays required for the optional download of the Whisper model and,
  since 24 December, for the optional online speech fallback only; the
  `INTERNET` permission stays for the model (the phone's service sends the voice
  from its own process),
  and the origin of the model must be documented.
- Depending on the device, the phone's recognition may need an offline
  language pack; that case is handled as "recognition unavailable".
- The six directions (FR↔EN included) need reading and recognition in
  English: the TTS/STT language codes are to be checked per direction.
- Physical acceptance: a hands-free microphone/TTS test becomes a V1
  condition.

## References

- [V1 plan](../plans/2026-11-29-offline-v1.md), batch V1-23.
- [Voice contract](../stt-improvement-plan.md).
- Tests: `patrol_test/quiz_test.dart` (hands-free auto → 100%), scenarios 3.11
  and 4.3.13 of [test-scenarios](../tests/test-scenarios.md).
