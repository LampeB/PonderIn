import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/utils/pcm_segmenter.dart';
import 'package:ponderin/services/speech/stt_engine.dart';
import 'package:ponderin/services/speech/whisper_speech_service.dart';
import 'package:ponderin/services/speech/whisper_stt_engine.dart';

class _FakeWhisperCapture implements WhisperSpeechCapture {
  _FakeWhisperCapture({this.ready = true, this.startResult = true});

  bool ready;
  bool startResult;
  int prepares = 0;
  int stops = 0;
  int cancelledPcmTurns = 0;
  int disposals = 0;
  String? language;
  List<String>? hints;
  void Function(String text, int segmentMs)? finalHandler;

  @override
  bool get isReady => ready;

  @override
  void dispose() => disposals++;

  final downloadsAllowed = <bool>[];

  @override
  bool get isSupported => true;

  @override
  Future<bool> isModelInstalled() async => ready;

  @override
  Future<void> ensureModel({
    bool allowDownload = false,
    bool retry = false,
  }) async {
    prepares++;
    downloadsAllowed.add(allowDownload);
  }

  @override
  Future<void> cancelModelDownload() async {}

  @override
  Future<bool> startListening({
    required String langCode,
    required void Function(String text, int segmentMs) onFinal,
    void Function()? onSpeechStart,
    void Function()? onSegment,
    List<String> promptHints = const [],
  }) async {
    language = langCode;
    hints = promptHints;
    finalHandler = onFinal;
    return startResult;
  }

  @override
  Future<void> stopListening({bool keepPendingTranscripts = false}) async {
    stops++;
  }

  @override
  void cancelSharedTranscriptions() => cancelledPcmTurns++;

  String? segmentReply;
  Uint8List? segmentPcm;
  String? segmentLang;
  List<String>? segmentHints;

  @override
  Future<String?> transcribeSegment({
    required Uint8List pcm16,
    required String langCode,
    required List<String> promptHints,
  }) async {
    segmentPcm = pcm16;
    segmentLang = langCode;
    segmentHints = promptHints;
    return segmentReply;
  }
}

void main() {
  group('WhisperSttEngine', () {
    test('adapts local Whisper transcripts into final hypotheses', () async {
      final capture = _FakeWhisperCapture();
      final engine = WhisperSttEngine(capture);
      final hypotheses = <SttHypothesis>[];

      expect(engine.id, 'whisper');
      expect(engine.capture, SttCapture.sharedPcm);
      expect(engine.requiresNetwork, isFalse);
      expect(engine.isReady, isTrue);
      expect(engine.supportsLanguage('fr'), isTrue);
      expect(engine.supportsLanguage('ko'), isTrue);
      expect(engine.supportsLanguage('xx'), isFalse);
      expect(
        await engine.start(
          langCode: 'ko',
          promptHints: const ['고양이', 'cat'],
          onHypothesis: hypotheses.add,
        ),
        isTrue,
      );
      expect(capture.language, 'ko');
      expect(capture.hints, ['고양이', 'cat']);

      capture.finalHandler!('고양이', 610);
      expect(hypotheses, hasLength(1));
      expect(hypotheses.single.engineId, 'whisper');
      expect(hypotheses.single.transcript, '고양이');
      expect(hypotheses.single.candidates, ['고양이']);
      expect(hypotheses.single.confidence, 0.7);
      expect(hypotheses.single.isFinal, isTrue);
    });

    test('prepares, stops and disposes the local engine', () async {
      final capture = _FakeWhisperCapture(ready: false, startResult: false);
      final engine = WhisperSttEngine(capture);

      expect(engine.isReady, isFalse);
      await engine.prepare();
      expect(capture.prepares, 1);
      // Preparing loads an installed model only, never downloads (V1-23).
      expect(capture.downloadsAllowed, [false]);
      expect(
        await engine.start(
          langCode: 'fr',
          promptHints: const [],
          onHypothesis: (_) {},
        ),
        isFalse,
      );
      await engine.stop();
      engine.dispose();
      expect(capture.stops, 1);
      expect(capture.cancelledPcmTurns, 1);
      expect(capture.disposals, 1);
    });

    test(
      'transcribes a shared-capture utterance into a final hypothesis',
      () async {
        final capture = _FakeWhisperCapture()..segmentReply = '고양이';
        final engine = WhisperSttEngine(capture);
        final pcm = Uint8List(64);
        final h = await engine.recognize(
          PcmSegment(pcm, 2, 0),
          langCode: 'ko',
          promptHints: const ['고양이'],
        );
        expect(capture.segmentPcm, same(pcm));
        expect(capture.segmentLang, 'ko');
        expect(capture.segmentHints, ['고양이']);
        expect(h!.engineId, 'whisper');
        expect(h.transcript, '고양이');
        expect(h.confidence, .7);

        capture.segmentReply = null;
        expect(
          await engine.recognize(
            PcmSegment(pcm, 2, 0),
            langCode: 'ko',
            promptHints: const [],
          ),
          isNull,
        );
      },
    );
  });
}
