---
tags:
  - architecture
  - voice
  - audio
status: active
---

# Voice, STT and audio architecture

This note describes the current contract of the voice and hands-free mode. The
delivery status and the missing validations are in
[`../PROJECT_STATUS.md`](../PROJECT_STATUS.md).

App labels below are given by their English value; the key is in
`assets/translations/en.json` (for example Repeat is `quiz.hf_repeat`).

## Principles

- A quiz answer is a **constrained** recognition: the app knows the expected
  word and its variants; it does not do free dictation.
- The experience must chain prompt, cue, listening, validation and next card
  without overlapping audio or late callbacks.
- Vocabulary clips are generated/provisioned once, then downloaded and cached
  locally. A quiz does not create an ElevenLabs synthesis for every card.
- The clip cache is shared between preloading and all the successive players.
  Simultaneous requests for the same clip share one download.
  The cache publishes the full MP3 by a local rename and checks its SHA-256
  hash on read. An old entry without a hash, or one that became unreadable, is
  removed. The cache fetches the same clip from Storage again if needed,
  within the owner account's limits. Invalidation waits for disk writes in
  progress and discards late network responses.
- Screens never make ad hoc audio or STT calls.

## Responsible components

| Component | Responsibility |
| --- | --- |
| `VoiceTurnMachine` | Policy of a hands-free turn: retries, silent pause, single validation and transition. |
| `AudioDirector` | Serialises TTS, clips, earcons and handing over the microphone. |
| `SttRace` | Coordinates the engines' hypotheses, rejects stale callbacks and accepts the first validated answer. Exposes the live state (`SttRaceStatus`). |
| `SharedPcmCapture` | The PCM decoders transcribe the same capture (user decision 2026-10-02). The exclusive system recognizer opens its own microphone when it is selected. |
| `PhoneSttEngine` / `PcmSpeechRecognizer.kt` | Phone recognition applied to OUR recording (Android 13+ `EXTRA_AUDIO_SOURCE`, channel `ponderin/pcm_speech`). |
| `phone_call_monitor.dart` / `PhoneCallMonitor.kt` | Tells a hands-free session that the phone rings or is in a call (Android, channel `ponderin/phone_call`). It reads the audio mode, which needs no permission. The turn stops as in the background, "PAUSED" (`quiz.hf_paused`) is shown (a verdict already on screen stays there), and the card is read again after the call. A phone set to silent may not report its ringing. |
| `voice_level.dart` | How loud the learner speaks, from 0 (the room) to 1, for the waves and the microphone of the Aloud mode. From our recording, or from the level Android's recognizer gives; on iOS our bridge (`AppDelegate.swift`) sends none, and the level of the `speech_to_text` plugin, on another scale, is ignored. It never decides if an answer was given. |
| `SttRaceStatus.analyzing` | The learner has answered and the verdict is on its way: the phone's recognizer no longer hears them, or a recorded answer is being transcribed, even if the microphone is still open in case they speak again. The Aloud mode then shows `quiz.hf_analyzing` ("Analyzing your answer…"). Hands-free keeps its own sequence (`hf_cue.dart`): it says it once the microphone is closed, so, since 1 January, as soon as Android's recognizer no longer hears the learner; the beep is for our own recording only. |
| `SttStatusStrip` | Shows the learner whether they are being listened to, heard, or whether each engine is sending/analysing/failing. |
| `hf_cue.dart` | Visible hands-free sequence: reading → 3·2·1 → beep "Listening" (`quiz.stt_listening`) + a draining bar (duration set in the settings). |
| `answer_validator.dart` | Compares the hypothesis with the expected word and its variants, including Korean normalisations. |
| STT adapters | System STT, local Whisper on Android when available and ElevenLabs Scribe depending on availability. |
| `SttLabScreen` / `SttCorpusRecorder` | On-device diagnostic tools: labelled corpus and engine comparison. |
| `NearMissSessionScreen` (`/stt-lab/near-miss`) | Records labelled "near miss" words (speaker, room, expected word) for the engine comparison. `DebugRecognizeReceiver` (debug only) replays `tool/stt_corpus` into the phone's recognizer. |

## Hands-free flow

Since migration 027, catalogue clips require an attestation tied to the
Storage identifier and physical version. Historical objects and manifests are
kept but not adopted without an upload proof.
The v3 seed cache rules out the old v2 files; the download checks the attested
version and passes it as `cacheNonce`. Without that proof, the quiz keeps the
device's speech synthesis. No paid call automatically repairs an old object
that is present. See the install order and the limits of old clients/CDN in
[the provider contract](runbooks/provider-budget.md).
Migration 028 applies the same current-object proof to provisioning under the
server role: a historical manifest hidden by RLS is not enough.
A missing proof goes on to the existing private cache; a check that errors
stops before payment. The Dart v3 cache is unchanged.

```text
prompt audio → engine check → countdown → opening cue → microphone → STT hypotheses
→ constrained validation → audio feedback → next card
```

`AudioDirector` must finish or cancel the previous audio before listening.
A failure, or waiting too long for the stop, shows a way to resume the turn.
A new playback, the opening cue and the capture wait for the confirmed stop of
the current director's players, even if the prompt switches from local
synthesis to a clip that became available, or from the clip to synthesis.
A timeout of the wait leaves the native stop in progress. Repeat joins it
while it is still in progress and renews a refused stop.
Any new valid word playback takes the place of the previous one, including
between the device voice and a clip. The previous player stays the owner until
its native stop is confirmed. A card, face or account that has become stale
cancels the pending request right into the player's preparation, without
stopping a more recent playback. A question waiting for silence is also
invalidated when its card is flipped. An optional clip keeps acknowledging the
start; only a required prompt waits for its end.
Audio director replacements caused by the speed or the pitch keep the
unconfirmed releases of the voice and the cues, even across several setting or
route changes. A new hands-free prompt, the opening cue and the microphone
wait for their confirmation. Repeat joins the stop in progress or asks again
for a refused stop.
The microphone waits for the native end event of the opening cue. A native
error during playback, or a wait of more than two seconds, makes Repeat
available on the card. Stopping invalidates the cue in progress.
Waiting for preparation is cancelled too. The deadline can only stop the cue
it belongs to. Each cue uses a dedicated native player after the stop of the
previous sound is confirmed. A clip whose end is required before the
microphone also uses a dedicated player.
In hands-free mode, the countdown, the cue and the microphone follow the
confirmed end of the current card's prompt. The turn also waits for the voice
configuration or for the full playback of the local recording. In grammar,
the instruction in the interface language comes before the word to
transform.
The voice speed of the settings is a multiple of the voice's natural speed:
Slow 0.6, Normal 0.85, Fast 1.1. Korean is read at 0.82 of the chosen speed,
because its synthesized voices are denser. The app sends this multiple to its
Android and iOS bridges, and each one converts it to its own scale: unchanged
on Android (1.0 is natural), times the default rate (0.5) on iOS.
The deadline of a prompt line is 15 seconds plus 0.25 second per character: it
leaves room for a long instruction read slowly, and a short word still fails soon.
If playback fails or exceeds its deadline, the turn stays available through
the Repeat button. The microphone stays closed. An explicit refusal by the
device's speech engine, when setting the language or starting playback,
follows the same path. A native playback error on a clip triggers the release
of the player. After that release is confirmed, the cache discards the clip
and the device reads the word with its own voice.
The cue and the microphone wait for the confirmed end of that synthesis.
A refused release or synthesis leaves the turn available through Repeat.
Stopping the turn or replacing the player cancels the pending sound recovery.
If the player is replaced during a prompt, the turn waits for its release,
then replays the prompt on the new player. Repeat asks again for a refused
release. A release in progress or already confirmed keeps its result. Only the
end of playback confirms that the prompt was played. For a clip, the native
release of the audio is enough for the new player. The final cleanup of the
old player goes on in the background and retries once the only refused native
operation.
Optional playbacks keep returning on the start acknowledgement.
A refused start triggers the same clip recovery. A native error received after
that acknowledgement stays in the optional player's event stream and triggers
no voice fallback.
A confirmed TTS stop allows replaying the instruction when a language setup
response is lost. The late response of an old turn does not put its voice back
into service.
The confirmed stop also ends the Dart wait for an interrupted synthesis, even
if the native engine no longer answers the play command. A late response from
that synthesis leaves the activity of the next playback intact.
A refused stop keeps the activity of the playbacks still in progress.
On Android and iOS, the `ponderin/device_speech` channel checks the result of
the stop with `TextToSpeech` or `AVSpeechSynthesizer`. The player is released
only when no playback is active, or after an accepted stop and a terminal
event of the synthesis concerned. A refusal or a missing terminal event keeps
native ownership until confirmation. An identified late terminal response can
establish the release on the next try. A stop during configuration
invalidates the Dart request before it can start a late playback.
The device synthesis handles one request at a time, from the configuration of
its voice to the end of the sound. A confirmed stop can interrupt that request
immediately and cancels the requests already queued.
`SttRace` and `VoiceTurnMachine` ignore results that arrive after the end of
the turn, to stop an answer from contaminating the next card.
Closing the capture waits for its last audio chunk and adds it to the analyses
in progress before allowing a no-answer verdict.
A decoder can work during listening. The end-of-listening cue waits for the
confirmed closing of the microphone and for a verdict still in progress.
If closing is refused or takes more than two seconds, the turn ends with no
end cue and no grade. This rule covers the shared microphone and the exclusive
system recognizer. Repeat restarts the turn after closing is confirmed. A stop
still waiting for its native response blocks any new opening, even if the
quiz's mode or route changes. The system back action also asks for closing and
logs failures. On Android and iOS, the system bridge ties the capture and its
release to a session ID. The return of the stop command does not allow opening
another microphone: the race waits for that session's release event after the
native cleanup.
The Show answer, Keyboard and Skip actions and resuming the instructions also
tell this confirmation apart from a stop that timed out or was refused. An
action that needs the microphone closed does not grade and does not read an
answer before its release; it keeps a recoverable retry on the current card.
An asynchronous error or an unexpected end of the PCM stream is a technical
interruption, not a missing answer. The race is told, asks for a confirmed
close and ends without grading; a deliberate close does not trigger this false
failure. The pending cleanup stays shared to prevent a new capture before the
native release.
The system recognizer also reports its hardware errors as technical
interruptions. An unvalidated partial result followed by `error_3` does not
become a wrong answer after closing. Ordinary ends and `error_no_match` keep
their behaviour; a valid partial can win in vocabulary, while a partial alone
does not grade grammar.
The iOS bridge passes the native Speech code: 1110 keeps the meaning of
`error_no_match` (including silence), distinct from a technical interruption.
In hands-free mode, this lack of match can restart listening without grading,
only after the identified release of the previous microphone.
When postponed cards are replayed, the hands-free header shows their real
position and count, like Voice/Write; it does not announce "last card" from
the first replay. The number of scheduled cards used in the summary is not
inflated and Skip still records no grade.
Phonetic matching of French vocabulary uses only non-empty codes on both
sides. Two words whose encoding is empty are not a sound match; spelling
identity and genuinely informative matches keep their behaviour.
An isolated French elision such as `l’` keeps its literal identity, with a
straight or curly apostrophe, instead of normalising to an empty string.
`d’` does not become an exact answer to `l’`. A prefix followed by a word,
such as `d’eau`, keeps the match with that word; the counter, loader and
grading can therefore use these entries without false credit between empty
forms.
Quiz playbacks, including the optional first prompt of a new quiz, also
consult the microphone controllers already created. They join a pending stop
and do not start if a capture still holds the microphone; this guard creates
no recorder for Cards/Write and does not stop an active listening on another
route. A required playback keeps its recoverable error path; an optional
playback may stay silent.
Recovering a failed clip also uses the existing bounded stop confirmation.
A refusal or a timeout raises no unhandled error in optional playback; the
fallback synthesis waits for the confirmed release.
The proof of an unexpected end concerns the public stream of the PCM port. In
`record` 7.1.1, errors are propagated, but the spontaneous closing of its
internal platform stream is not relayed as `onDone` by its Dart wrapper. No
host probe proves the detection of an event this plugin does not expose; the
physical check of interruptions is still required.
Each turn waits for the STT mode to be restored and keeps that mode for the
new attempts. The first try and each retry wait for the available engines to
be selected and the microphone to be checked before the countdown and the
opening cue.
On iOS, the preflight of the on-device recognizer is about the answer's
locale, like its start. After a start refusal, Voice/Race can pick another
eligible engine only after the previous one is released. A language that the
engine does not have (Android errors 12 and 13) does the same in hands-free:
it is never counted as a silence, no new cue plays (unless the learner has
already spoken, when a shared recording is refused), and that engine is not
tried again for that language during the session. An installed Whisper model
still loading is waited for (8 s at most, then a new cue). With no engine left,
the card shows `quiz.stt_language_unavailable` and the keyboard. When the
online service was the last one left and fails for another reason, the card
shows `quiz.stt_failed` and the keyboard (VOICE-20). Under Race, without network, no
cloud fallback is chosen; without the learner's consent, none is chosen either
(VOICE-19). Android keeps its global availability API on 31/32
and handles language refusals at start; no API 33 capability request is added
on these versions. From Android 13, `SystemSpeechCapture.kt` first asks which
offline engine has the language: Android's built-in one, then Google's speech
service (`com.google.android.tts`, voice typing), each with its own languages.
Google's service is chosen only when it says the language is installed, and is
always told to stay offline (`EXTRA_PREFER_OFFLINE`); the learner's consent is
then not needed
([decision of 27 December](decisions/2026-12-27-google-offline-engine.md)).
[Apple contract](https://developer.apple.com/documentation/speech/sfspeechrecognizer),
[Android contract](https://developer.android.com/reference/android/speech/SpeechRecognizer).
A failure to read connectivity keeps the eligible local engines without
starting a cloud engine; System mode does not depend on that read.
A permission or preparation exception, including during the first
initialisation of the system recognizer or the detection of the phone's PCM
bridge, ends the attempt with an FR/EN/KO message. If the turn started a
capture, it waits for it to close before a retry. A new try checks the engines
again and keeps the microphone closed until the planned cue in hands-free
mode.
Late results from an attempt or from an old account are ignored.
Going to the background, the quiz route being covered and a deliberate pause
invalidate the turn, including the countdown and the retries.
Hands-free mode resumes when the app is active again and the quiz visible,
including after closing an import opened from a link. During feedback, it
resumes the deferred advance and keeps the grade already written.
A deliberate pause stays on until the learner resumes.
Each quiz route keeps its session, cards, score and pause.
A quiz started from an imported list's details can thus finish, then hand
back to the quiz it covered. Loading or changing the card of a quiz only stops
the capture of its own turn. A close requested during an audio stop stays
attached to its route and finishes when that route is visible again.
The Pause and Resume buttons are keyboard accessible. When paused, Resume gets
the focus and the listening actions are removed.
When the height or text scaling reduces the available space, the whole card
scrolls with an indicator to reach the instruction, the listening state and
the controls.
A change of account ID closes the session, removes its cards and invalidates
the audio turn and the deferred operations of that session.
Stopping a turn invalidates the queued PCM chunks for the phone's recognizer.
The Android bridge cancels and destroys the active recognizer and closes its
two capture descriptors. The new turn waits for this reset and can decode
without waiting for an old transcription.
For Whisper, native inference already started releases its file itself.
Cancelled pending PCM chunks are dropped before their WAV write and the new
turn waits only for the inference already started.
In Voice, switching to the keyboard or showing the answer also invalidates the
turn and closes its capture. A transcription received afterwards can no longer
decide the result. Stopping synthesis and cues invalidates the audio requests
waiting for native configuration before they can play.
The Microphone, Keyboard and Show answer buttons work with Tab and Enter.
In Voice, the prompt, the STT states, the transcription and the buttons scroll
together when space runs out. With the software keyboard, the instruction,
the field and the Check button scroll together.
The next and postponed cards keep their cached clip paths.

**Typed and spoken grammar** grading keeps the forms the module expects,
including elided articles, endings and particles. The same check applies to
each final hypothesis of the race and to recording the verdict. Partial
hypotheses stay visible, with no verdict if no final result arrives. The
spoken transcription may add final punctuation. Vocabulary keeps its tolerant
normalisations and can validate a partial hypothesis. The PCM bridge keeps a
text kept after an error or an empty final result marked as provisional.
In vocabulary, French phonetics and elisions apply to answers expected in
French, in both voice paths (typing compares with the dictionary form). Since
7 December 2026 (V1), voice has only a similarity score, with no meaning rule:
see `docs/seed-content-authoring.md` (V1-09).
Since 25 December 2026, one exception: another Korean word the app knows is
refused (VOICE-21, same document). Each card carries the known words, and the
race and the recorded verdict use the same ones.
Grammar answers feed the mastery of the rule. Vocabulary feedback announces
the interval returned by the FSRS grade recorded for that answer. Verdicts are
shown as soon as the answer is validated.

## Change rules

1. Change these seams, their tests and this note together; do not bypass the
   orchestrator from a widget.
2. Measure on a recorded corpus before changing an engine's priority.
3. Any provider key, limit, Edge function or cost is configured outside the
   client and must be documented in a runbook, without ever writing a secret
   into Git.
4. Any new race or capture strategy must be validated in the background, with
   permissions, a slow network and at least one real device.

## Beta provider policy (decision 2026-11-22)

Local Whisper is kept. Cloud services are only fallbacks: a limit being
reached must never prevent a local session with the phone's engine or Whisper.
In Race mode, a local PCM decoder ready for the language makes the shared
capture be used, including on the last attempt. Without a compatible local PCM
decoder, the system recognizer can open the microphone alone in on-device
mode. On Android, that needs an on-device service detected by the system API
(Android 12+), or Google's speech service with the language installed
(Android 13+), and a dedicated recognizer created in the native bridge.
On iOS, the request requires on-device recognition for the language.
Network engines serve as fallbacks if no local engine is available or after
the system's failed attempts, and only with the learner's consent
([decision of 24 December](decisions/2026-12-24-online-speech-fallback.md)).
System mode uses the on-device recognizer first. With the consent, it falls
back to the recognizer configured by the platform, which may use the network,
when the first one is absent, does not have the language or, in voice mode,
refuses to start.
The cloud analyses the capture only after the end of the local attempt and of
its pending segments, without a validated local answer. Cloud requests of the
same turn are serialised. A local validation sends neither audio nor the
expected answer to the provider.
If a network analysis exceeds the turn's deadline, the race drops the
remaining network uploads of that turn. While the Scribe HTTP request is still
in progress, the service keeps its slot reserved and a later turn can go on
with the other available engines.

The `/stt-lab` and `/stt-lab/near-miss` routes, their links, WAV recording,
storing the corpus transcriptions and the raw log all require a debug build
run with `--dart-define=STT_DIAGNOSTICS=true`. Outside that configuration, the
routes are absent and the corpus recorder reaches neither the microphone nor
its files. The Android corpus receiver is limited to the test shell, the
corpus folder and bounded WAV captures; it is not present in the release.
On iOS, the bridge prepares only the `Documents/stt_corpus` and
`Documents/stt_logs` folders. It sets and reads back their exclusion from
backups before giving their path to the Flutter writers. The check also
applies to existing folders and the app restores their exclusion at launch.
Without confirmation, the lab creates no WAV, no corpus result and no
persistent log.

| Capability | Authenticated cap |
| --- | --- |
| Cloud transcription | 300/day, 80/hour, one concurrent request; 30 s clip at most |
| Assisted translation | 200/day |
| Vocabulary suggestions | 25/day |
| Exercise generation | 20/day |
| Audio provisioning | 500 new clips/day, only on a cache miss |

The budget of the single-user beta is **EUR 20 per month**. The provider
dashboard alerts at EUR 12, cloud features are restricted at EUR 16 and turned
off at EUR 20. These thresholds are operating guards to set up with the
providers; the repository applies the per-user limits before each call. Real
costs are still checked in the providers' dashboards, which are
authoritative.

Local Whisper is now integrated through `packages/ponderin_whisper`, a minimal
bridge owned by PonderIn that calls the MIT submodule `whisper.cpp`. The
historical GPL wrapper is no longer distributed. The `ggml-base.bin` model is
downloaded from a pinned revision and checked by SHA-256; the MIT notices and
the exact references are in `packages/ponderin_whisper/THIRD_PARTY_NOTICES.md`.
The model download (147,951,465 bytes) is shared between concurrent requests
and checked before installation. Loading and native inference run in a worker
isolate; the native context stays cached and protected by a lock. The capture
file is cleaned up only after inference ends, on success as on failure.
The Android bridge uses NDK `28.2.13676358`, aligned with Flutter 3.44.9 and
the app module; CI builds must not install a separate older NDK for the
plugin.
Local Whisper on iOS is not delivered: the bridge stays explicitly limited to
Android until a separate Xcode integration and physical test. The app has a
versioned `Podfile`; that does not provide the native iOS Whisper bridge.
No external release may claim to offer local Whisper on iOS before that
validation.

The working corpus `tool/stt_corpus/` and its results stay private, ignored by
Git and forbidden by the PR guard. The old captures were removed from both
public branch histories, with a local backup. The remainder of the old GitHub
objects was explicitly accepted for this integration; see
[the decision on keeping history](archive/reviews/2026-11-27-integration.md#purge-et-décision-de-conservation-historique)
(historical record, in French).

## Decisions still open

- Which set of Whisper models to ship/download by default, for which
  languages, with what size and what UX fallback?
- Which latency, accuracy, consumption and cost thresholds make an engine
  acceptable for the beta launch?
- Which monitoring and budget review setup makes these beta thresholds suitable
  when opening to several users?
