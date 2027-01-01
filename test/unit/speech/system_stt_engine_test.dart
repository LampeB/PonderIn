import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/utils/pcm_segmenter.dart';
import 'package:ponderin/services/speech/speech_recognition_service.dart';
import 'package:ponderin/services/speech/stt_engine.dart';
import 'package:ponderin/services/speech/system_stt_engine.dart';

class _FakeSystemCapture implements SystemSpeechCapture {
  _FakeSystemCapture({this.initializeResult = true, this.supportsLocal = true});

  bool initializeResult;
  final bool supportsLocal;
  int initializations = 0;
  int stops = 0;
  int disposals = 0;
  String? language;
  bool? onDevice;
  void Function(String, List<String>)? finalHandler;
  void Function(String, List<String>)? partialHandler;

  @override
  void Function()? onListeningDone;

  @override
  void dispose() => disposals++;

  bool microphonePermission = true;
  void Function(String)? failureHandler;
  void Function()? speechEndHandler;
  void Function(double)? levelHandler;

  @override
  Future<bool> initialize() async {
    initializations++;
    return initializeResult;
  }

  @override
  Future<bool> hasMicrophonePermission() async => microphonePermission;

  @override
  Future<bool> supportsOnDeviceRecognition({String? langCode}) async =>
      supportsLocal;

  @override
  Future<bool> canAddOfflineLanguage(String langCode) async => false;

  @override
  Future<bool> startListening({
    required String langCode,
    bool onDevice = false,
    required void Function(String primary, List<String> candidates) onResult,
    void Function(String primary, List<String> candidates)? onPartial,
    void Function(String message)? onSessionFailure,
    void Function()? onSpeechEnd,
    void Function(double level)? onLevel,
  }) async {
    speechEndHandler = onSpeechEnd;
    levelHandler = onLevel;
    failureHandler = onSessionFailure;
    language = langCode;
    this.onDevice = onDevice;
    finalHandler = onResult;
    partialHandler = onPartial;
    return true;
  }

  @override
  Future<void> stopListening() async => stops++;
}

void main() {
  group('SystemSttEngine', () {
    test('prepares and adapts final and partial platform hypotheses', () async {
      final capture = _FakeSystemCapture();
      final engine = SystemSttEngine(
        capture,
        onDevice: true,
        languages: {'fr', 'ko'},
      );
      final hypotheses = <SttHypothesis>[];

      expect(engine.id, 'system');
      expect(engine.capture, SttCapture.ownsMicrophone);
      expect(engine.isReady, isFalse);
      expect(engine.supportsLanguage('fr'), isTrue);
      expect(engine.supportsLanguage('en'), isFalse);
      await engine.prepare();
      expect(engine.isReady, isTrue);
      expect(capture.initializations, 1);

      await engine.start(
        langCode: 'ko',
        promptHints: const ['고양이'],
        onHypothesis: hypotheses.add,
      );
      expect(capture.language, 'ko');
      expect(capture.onDevice, isTrue);
      capture.partialHandler!('고양', ['고양', '고양이']);
      capture.finalHandler!('고양이', ['고양이', '고양']);

      expect(hypotheses, hasLength(2));
      expect(hypotheses.first.confidence, 0.5);
      expect(hypotheses.first.isFinal, isFalse);
      expect(hypotheses.last.transcript, '고양이');
      expect(hypotheses.last.candidates, ['고양이', '고양']);
      expect(hypotheses.last.confidence, 0.9);
      expect(hypotheses.last.isFinal, isTrue);
    });

    test('passes on the level and the end of the voice', () async {
      final capture = _FakeSystemCapture();
      final engine = SystemSttEngine(capture, onDevice: true);
      await engine.prepare();
      final levels = <double>[];
      var ends = 0;
      await engine.start(
        langCode: 'fr',
        promptHints: const [],
        onHypothesis: (_) {},
        onSpeechEnd: () => ends++,
        onLevel: levels.add,
      );
      capture.levelHandler!(.3);
      capture.speechEndHandler!();
      expect(levels, [.3]);
      expect(ends, 1);
    });

    test(
      'restores the legacy done callback after stopping its own session',
      () async {
        final capture = _FakeSystemCapture();
        var legacyCalls = 0;
        capture.onListeningDone = () => legacyCalls++;
        final engine = SystemSttEngine(capture, onDevice: false);
        await engine.prepare();
        var sessionEnds = 0;

        await engine.start(
          langCode: 'fr',
          promptHints: const [],
          onHypothesis: (_) {},
          onSessionEnd: () => sessionEnds++,
        );
        capture.onListeningDone!();
        expect(sessionEnds, 1);
        await engine.stop();
        expect(capture.stops, 1);
        capture.onListeningDone!();
        expect(legacyCalls, 1);
      },
    );

    test('a stale stop cannot remove a newer session-end callback', () async {
      final capture = _FakeSystemCapture();
      final engine = SystemSttEngine(capture, onDevice: true);
      await engine.prepare();
      var latestSessionEnds = 0;

      await engine.start(
        langCode: 'fr',
        promptHints: const [],
        onHypothesis: (_) {},
        onSessionEnd: () {},
      );
      // A newer race has installed its own callback before this old engine
      // receives its trailing stop signal.
      capture.onListeningDone = () => latestSessionEnds++;
      await engine.stop();

      capture.onListeningDone!();
      expect(latestSessionEnds, 1);
      expect(
        await engine.recognize(
          PcmSegment(Uint8List(8), 1, 0),
          langCode: 'fr',
          promptHints: const [],
        ),
        isNull,
        reason: 'a mic owner is never fed shared audio',
      );
      expect(engine.requiresNetwork, isFalse);
      engine.dispose();
      expect(capture.disposals, 1);
    });

    test('keeps not-ready state when platform initialization fails', () async {
      final capture = _FakeSystemCapture(initializeResult: false);
      final engine = SystemSttEngine(capture, onDevice: true);

      await engine.prepare();
      expect(engine.isReady, isFalse);
      expect(capture.initializations, 1);
    });

    test('a language the phone does not have is not an interruption', () async {
      final capture = _FakeSystemCapture();
      final engine = SystemSttEngine(capture, onDevice: true);
      await engine.prepare();
      final failures = <SttSessionFailure>[];
      await engine.start(
        langCode: 'ko',
        promptHints: const [],
        onHypothesis: (_) {},
        onSessionFailure: failures.add,
      );
      for (final message in ['error_12', 'error_13', 'error_3']) {
        capture.failureHandler!(message);
      }
      expect(failures, [
        SttSessionFailure.languageUnavailable,
        SttSessionFailure.languageUnavailable,
        SttSessionFailure.interrupted,
      ]);
    });

    test('a failed start says whether the microphone was refused', () async {
      final capture = _FakeSystemCapture(initializeResult: false);
      final engine = SystemSttEngine(capture, onDevice: false);

      await engine.prepare();
      expect(engine.microphoneDenied, isFalse, reason: 'no recognizer');

      capture.microphonePermission = false;
      await engine.prepare();
      expect(engine.isReady, isFalse);
      expect(engine.microphoneDenied, isTrue);

      // The plugin caches a first successful initialization: a microphone
      // refused afterwards is still seen.
      capture.initializeResult = true;
      await engine.prepare();
      expect(engine.isReady, isFalse);
      expect(engine.microphoneDenied, isTrue);

      capture.microphonePermission = true;
      await engine.prepare();
      expect(engine.isReady, isTrue);
      expect(engine.microphoneDenied, isFalse);
    });

    test(
      'unavailable local capability cannot open a default recognizer',
      () async {
        final capture = _FakeSystemCapture(supportsLocal: false);
        final local = SystemSttEngine(capture, onDevice: true);
        await local.prepare();
        expect(local.isReady, isFalse);
        expect(capture.initializations, 0);
        expect(
          await local.start(
            langCode: 'ko',
            promptHints: const [],
            onHypothesis: (_) {},
          ),
          isFalse,
        );
        expect(capture.language, isNull);

        final explicit = SystemSttEngine(capture, onDevice: false);
        await explicit.prepare();
        expect(explicit.isReady, isTrue);
        expect(explicit.requiresNetwork, isTrue);
        await explicit.start(
          langCode: 'ko',
          promptHints: const [],
          onHypothesis: (_) {},
        );
        expect(capture.onDevice, isFalse);
      },
    );
  });
}
