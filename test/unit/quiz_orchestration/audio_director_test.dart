import 'dart:async';

import 'package:audioplayers/audioplayers.dart' show PlayerState;
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/services/audio/audio_player_service.dart';
import 'package:ponderin/services/audio/sound_effects_service.dart';
import 'package:ponderin/services/quiz_orchestration/audio_director.dart';

/// AudioDirector owns "when is the audio channel free" (refactor step 1).
/// These pin the semantics extracted from the three historical polling loops.

class _FakeSfx implements SoundEffectsService {
  final played = <String>[];
  @override
  Future<void> playCorrect() async => played.add('correct');
  @override
  Future<void> playIncorrect() async => played.add('incorrect');
  @override
  Future<void> playListenCue() async => played.add('cue');
  @override
  Future<void> playListenDone() async => played.add('done');
  @override
  Future<void> stop() async => played.add('stop');
  @override
  void dispose() {}
  @override
  Future<void> waitForRelease({bool retry = false}) async {}
  @override
  Future<void>? get stopRequest => null;
}

class _FakeAudio implements AudioPlayerService {
  bool speaking = false;
  Future<void>? stopReply;
  int stops = 0;
  final spoken = <String>[];
  final spokenPaths = <String?>[];
  final prefetched = <String>[];

  @override
  bool get isSpeaking => speaking;

  @override
  Future<void> speak(
    String text,
    String langCode, {
    String? audioPath,
    bool requirePlayback = false,
    bool Function()? keepGoing,
  }) async {
    spoken.add('$text|$langCode');
    spokenPaths.add(audioPath);
  }

  @override
  Future<void> prefetch(
    String text,
    String langCode, {
    String? audioPath,
  }) async {
    prefetched.add('$text|$langCode');
  }

  @override
  Future<void> warmUp(String langCode) async {}

  @override
  Future<void> retryDisposal() => stop();
  @override
  Future<void> stop() async {
    stops++;
    await stopReply;
    speaking = false;
  }

  @override
  Future<PlayerState> get state async =>
      speaking ? PlayerState.playing : PlayerState.stopped;

  @override
  void dispose() {}
}

/// Speaks until [finish] completes.
class _EndlessAudio extends _FakeAudio {
  final finish = Completer<void>();

  @override
  Future<void> speak(
    String text,
    String langCode, {
    String? audioPath,
    bool requirePlayback = false,
    bool Function()? keepGoing,
  }) => finish.future;
}

void main() {
  group('study prompt deadline', () {
    Future<(_EndlessAudio, List<StudyPromptResult>)> start(
      WidgetTester tester,
      String word,
    ) async {
      final audio = _EndlessAudio();
      final results = <StudyPromptResult>[];
      unawaited(
        AudioDirector(audio, sfx: _FakeSfx())
            .speakVocabularyPrompt(
              word: word,
              wordLang: 'fr',
              keepGoing: () => true,
            )
            .then(results.add),
      );
      await tester.pump();
      return (audio, results);
    }

    testWidgets('a long line read slowly has the time to finish', (
      tester,
    ) async {
      // As long as the longest grammar instruction (168 characters), which
      // takes about 20 s at the slow speed.
      final (audio, results) = await start(tester, 'mot ' * 42);
      await tester.pump(const Duration(seconds: 30));
      expect(results, isEmpty);
      audio.finish.complete();
      await tester.pump();
      expect(results, [StudyPromptResult.completed]);
    });

    testWidgets('a word that never ends still fails after 16 seconds', (
      tester,
    ) async {
      final (_, results) = await start(tester, 'chat');
      await tester.pump(const Duration(seconds: 16));
      await tester.pump();
      expect(results, [StudyPromptResult.failed]);
    });
  });

  group('quiet', () {
    test('resolves immediately when nothing is playing', () async {
      final audio = _FakeAudio();
      final sw = Stopwatch()..start();
      await AudioDirector(audio, sfx: _FakeSfx()).quiet();
      expect(sw.elapsedMilliseconds, lessThan(80));
    });

    test('waits until the audio ends', () async {
      final audio = _FakeAudio()..speaking = true;
      final director = AudioDirector(audio, sfx: _FakeSfx());
      var resolved = false;
      final future = director.quiet().then((_) => resolved = true);
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(resolved, isFalse, reason: 'must not resolve over live audio');
      final sw = Stopwatch()..start();
      audio.speaking = false;
      await future;
      // Within a poll or two of the end, far from the 5s timeout.
      expect(sw.elapsedMilliseconds, lessThan(1000));
    });

    test('a stuck isSpeaking never wedges the caller (timeout cap)', () async {
      final audio = _FakeAudio()..speaking = true; // never ends
      final sw = Stopwatch()..start();
      await AudioDirector(
        audio,
        sfx: _FakeSfx(),
      ).quiet(timeout: const Duration(milliseconds: 200));
      expect(sw.elapsedMilliseconds, lessThan(1000));
    });
  });

  group('speakWhenQuiet', () {
    test(
      'keeps the immutable clip path when playing a queued prompt',
      () async {
        final audio = _FakeAudio();
        await AudioDirector(
          audio,
          sfx: _FakeSfx(),
        ).speakWhenQuiet('bonjour', 'fr', audioPath: 'seed/v1/fr/bonjour.mp3');
        expect(audio.spokenPaths, ['seed/v1/fr/bonjour.mp3']);
      },
    );

    test(
      'does not start a queued prompt after lifecycle cancellation',
      () async {
        final audio = _FakeAudio()..speaking = true;
        var active = true;
        final future = AudioDirector(
          audio,
          sfx: _FakeSfx(),
        ).speakWhenQuiet('bonjour', 'fr', keepGoing: () => active);
        await Future<void>.delayed(const Duration(milliseconds: 120));
        active = false;
        audio.speaking = false;
        await future;
        expect(audio.spoken, isEmpty);
      },
    );

    test('speaks only after the channel is free', () async {
      final audio = _FakeAudio()..speaking = true;
      final director = AudioDirector(audio, sfx: _FakeSfx());
      final future = director.speakWhenQuiet('bonjour', 'fr');
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(audio.spoken, isEmpty, reason: 'must not talk over live audio');
      audio.speaking = false;
      await future;
      expect(audio.spoken, ['bonjour|fr']);
    });
  });

  group('handOffToMic / listenCue (step 2)', () {
    test(
      'refusal blocks optional playback, and retry skips a stale replay',
      () async {
        final audio = _FakeAudio();
        final sfx = _FakeSfx();
        final director = AudioDirector(audio, sfx: sfx);
        final refused = Completer<void>();
        audio.stopReply = refused.future;
        final stopping = expectLater(director.stopAll(), throwsStateError);
        refused.completeError(StateError('Native stop refused'));
        await stopping;

        await director.speak('premier', 'fr');
        await director.playCorrect();
        expect(audio.spoken, isEmpty);
        expect(sfx.played, ['stop']);
        expect(audio.stops, 1);

        final confirmed = Completer<void>();
        audio.stopReply = confirmed.future;
        final retry = director.stopAll();
        var stillVisible = true;
        final oldReplay = director.speak(
          'ancien',
          'fr',
          keepGoing: () => stillVisible,
        );
        stillVisible = false;
        final newReplay = director.speak('actuel', 'fr');
        expect(audio.spoken, isEmpty);
        confirmed.complete();
        await Future.wait([retry, oldReplay, newReplay]);
        expect(audio.stops, 2);
        expect(audio.spoken, ['actuel|fr']);
      },
    );

    test('stopAll stops both speech and an in-flight earcon', () async {
      final audio = _FakeAudio()..speaking = true;
      final sfx = _FakeSfx();
      await AudioDirector(audio, sfx: sfx).stopAll();
      expect(audio.speaking, isFalse);
      expect(sfx.played, ['stop']);
    });

    test('handOffToMic stops app audio and waits the focus beat', () async {
      final audio = _FakeAudio()..speaking = true;
      final sw = Stopwatch()..start();
      await AudioDirector(
        audio,
        sfx: _FakeSfx(),
      ).handOffToMic(focusBeat: const Duration(milliseconds: 100));
      expect(audio.speaking, isFalse, reason: 'stop() must have fired');
      expect(sw.elapsedMilliseconds, greaterThanOrEqualTo(95));
    });

    test('listenCue plays the earcon then waits the clearance beat', () async {
      final audio = _FakeAudio();
      final sfx = _FakeSfx();
      final sw = Stopwatch()..start();
      await AudioDirector(
        audio,
        sfx: sfx,
      ).listenCue(clearance: const Duration(milliseconds: 100));
      expect(sfx.played, ['cue']);
      expect(
        sw.elapsedMilliseconds,
        greaterThanOrEqualTo(95),
        reason: 'the recognizer must not transcribe the earcon',
      );
    });
  });

  group('chainQuiet', () {
    test('ends after a start-window with no new speech', () async {
      final audio = _FakeAudio(); // silent throughout
      final sw = Stopwatch()..start();
      await AudioDirector(
        audio,
        sfx: _FakeSfx(),
      ).chainQuiet(firstStartWindow: const Duration(milliseconds: 100));
      // One start-window, no speech → done; never enters later cycles.
      expect(sw.elapsedMilliseconds, lessThan(600));
    });

    test('waits out an utterance that starts inside the window, then the '
        'follow-up check ends the chain', () async {
      final audio = _FakeAudio();
      final director = AudioDirector(audio, sfx: _FakeSfx());
      var resolved = false;
      final future = director
          .chainQuiet(
            firstStartWindow: const Duration(milliseconds: 300),
            nextStartWindow: const Duration(milliseconds: 80),
          )
          .then((_) => resolved = true);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      audio.speaking = true; // question TTS spins up
      await Future<void>.delayed(const Duration(milliseconds: 400));
      // Past the 300ms start window: the chain is now waiting for the end.
      expect(resolved, isFalse, reason: 'must wait for the utterance to end');
      final sw = Stopwatch()..start();
      audio.speaking = false; // and finishes
      await future;
      // One poll to see the end, then the empty 80ms follow-up window: far
      // below the 8s utterance cap.
      expect(sw.elapsedMilliseconds, lessThan(1000));
    });

    test('keepGoing=false aborts the wait', () async {
      final audio = _FakeAudio()..speaking = true;
      var alive = true;
      final future = AudioDirector(
        audio,
        sfx: _FakeSfx(),
      ).chainQuiet(keepGoing: () => alive);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      alive = false; // e.g. screen unmounted
      final sw = Stopwatch()..start();
      await future;
      expect(sw.elapsedMilliseconds, lessThan(300));
    });
  });
}
