import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:ponderin_whisper/ponderin_whisper.dart';
import 'package:ponderin/services/speech/pcm_microphone.dart';
import 'package:ponderin/services/speech/whisper_speech_service.dart';

class _TestPaths extends PathProviderPlatform {
  _TestPaths(this.directory);
  final String directory;

  @override
  Future<String?> getTemporaryPath() async => directory;
}

class _UnusedMicrophone implements PcmMicrophone {
  @override
  Future<bool> hasPermission() async => false;
  @override
  Future<Stream<Uint8List>> startVoiceStream() => throw UnimplementedError();
  @override
  Future<void> stop() async {}
  @override
  void dispose() {}
}

class _PendingWhisper extends PonderInWhisper {
  _PendingWhisper() : super(model: PonderInWhisperModel.base);
  final started = Completer<File>();
  final result = Completer<String>();

  @override
  Future<String> transcribe({
    required String audioPath,
    required String language,
    String initialPrompt = '',
  }) async {
    final capture = File(audioPath);
    started.complete(capture);
    final response = await result.future;
    // The file must survive the entire async model load/inference operation.
    expect(await capture.exists(), isTrue);
    return response;
  }
}

/// Records each model preparation the service asks for (V1-23).
class _ModelWhisper extends PonderInWhisper {
  _ModelWhisper() : super(model: PonderInWhisperModel.base);
  final downloadsAllowed = <bool>[];
  final load = Completer<void>();
  int warmups = 0;

  @override
  Future<void> ensureModel({bool allowDownload = false}) {
    downloadsAllowed.add(allowDownload);
    return load.future;
  }

  @override
  Future<String> transcribe({
    required String audioPath,
    required String language,
    String initialPrompt = '',
  }) async {
    warmups++;
    return '';
  }
}

void main() {
  late Directory directory;
  late PathProviderPlatform originalPaths;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('ponderin-wav-test-');
    originalPaths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TestPaths(directory.path);
  });

  tearDown(() async {
    PathProviderPlatform.instance = originalPaths;
    await directory.delete(recursive: true);
  });

  for (final fails in [false, true]) {
    test(
      'capture survives pending inference and is cleaned (failure=$fails)',
      () async {
        final whisper = _PendingWhisper();
        final service = WhisperSpeechService(
          microphone: _UnusedMicrophone(),
          whisper: whisper,
          modelReady: true,
        );
        final pending = service.transcribeSegment(
          pcm16: Uint8List(6400),
          langCode: 'fr',
          promptHints: const ['pomme'],
        );
        final capture = await whisper.started.future;
        expect(await capture.exists(), isTrue);
        if (fails) {
          final assertion = expectLater(pending, throwsStateError);
          whisper.result.completeError(StateError('native inference failed'));
          await assertion;
        } else {
          whisper.result.complete('Pomme.');
          expect(await pending, 'Pomme');
        }
        expect(await capture.exists(), isFalse);
        service.dispose();
      },
    );
  }

  group('model preparation (V1-23)', () {
    test('the service never downloads by default', () async {
      final whisper = _ModelWhisper();
      final service = WhisperSpeechService(
        microphone: _UnusedMicrophone(),
        whisper: whisper,
      );
      final loading = service.ensureModel();
      whisper.load.complete();
      await loading;
      expect(whisper.downloadsAllowed, [false]);
      expect(service.isReady, isTrue);
    });

    test('allowed preparations share one run, which replaces a load-only '
        'one', () async {
      final whisper = _ModelWhisper();
      final service = WhisperSpeechService(
        microphone: _UnusedMicrophone(),
        whisper: whisper,
      );
      final first = service.ensureModel();
      final second = service.ensureModel();
      final allowed = service.ensureModel(allowDownload: true);
      final again = service.ensureModel(allowDownload: true);
      final loadOnly = service.ensureModel();
      whisper.load.complete();
      await Future.wait([first, second, allowed, again, loadOnly]);
      expect(whisper.downloadsAllowed, [false, true]);
      expect(whisper.warmups, 2);
      expect(service.isReady, isTrue);
    });

    test('a corpus file analysis never downloads the model', () async {
      final whisper = _ModelWhisper();
      final service = WhisperSpeechService(
        microphone: _UnusedMicrophone(),
        whisper: whisper,
      );
      whisper.load.completeError(StateError('Whisper model is not installed'));
      final result = await service.transcribeFile(
        path: '${directory.path}/sample.wav',
        langCode: 'fr',
      );
      expect(result, isNull);
      expect(whisper.downloadsAllowed, [false]);
      expect(whisper.warmups, 0);
      expect(service.isReady, isFalse);
    });
  });
}
