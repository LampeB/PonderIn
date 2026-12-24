import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:ponderin_whisper/ponderin_whisper.dart';
import 'package:ponderin/services/speech/pcm_microphone.dart';
import 'package:ponderin/services/speech/speech_model_status.dart';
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
  final retries = <bool>[];
  var load = Completer<void>();
  int warmups = 0;
  ModelDownloadCancellation? cancellation;
  void Function(int receivedBytes)? progress;

  @override
  Future<void> ensureModel({
    bool allowDownload = false,
    bool retry = false,
    ModelDownloadCancellation? cancellation,
    void Function(int receivedBytes)? onProgress,
  }) {
    downloadsAllowed.add(allowDownload);
    retries.add(retry);
    progress = onProgress;
    this.cancellation = cancellation;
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
      whisper.load.completeError(ModelNotInstalledException());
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

  // VOICE-17 and VOICE-18: what the learner is told, and no download loop.
  group('model installation status', () {
    late _ModelWhisper whisper;
    late List<SpeechModelStatus> statuses;
    late WhisperSpeechService service;

    setUp(() {
      whisper = _ModelWhisper();
      statuses = [];
      service = WhisperSpeechService(
        microphone: _UnusedMicrophone(),
        whisper: whisper,
        onModelStatus: statuses.add,
      );
    });

    test(
      'a download reports each percent once, then the installation',
      () async {
        final bytes = PonderInWhisperModel.base.bytes;
        final loading = service.ensureModel(allowDownload: true);
        whisper.progress!(1000);
        whisper.progress!(2000);
        whisper.progress!(bytes ~/ 2 + 1);
        whisper.progress!(bytes);
        whisper.load.complete();
        await loading;
        expect(statuses, const [
          SpeechModelStatus.downloading(0),
          SpeechModelStatus.downloading(50),
          SpeechModelStatus.preparing,
          SpeechModelStatus.installed,
        ]);
        expect(service.isReady, isTrue);
      },
    );

    test('an installed or missing model reports nothing', () async {
      whisper.load.completeError(ModelNotInstalledException());
      await service.ensureModel();
      whisper.load = Completer()..complete();
      await service.ensureModel();
      expect(service.isReady, isTrue);
      expect(statuses, isEmpty);
    });

    for (final (error, failure) in [
      (ModelRejectedException('checksum'), SpeechModelFailure.rejected),
      (const SocketException('offline'), SpeechModelFailure.network),
      (const HttpException('503'), SpeechModelFailure.network),
      (const HandshakeException('tls'), SpeechModelFailure.network),
      (TimeoutException('slow'), SpeechModelFailure.network),
      (const FileSystemException('full'), SpeechModelFailure.device),
      (StateError('native load failed'), SpeechModelFailure.device),
    ]) {
      test('a failure is told and not repeated until the user asks '
          '(${error.runtimeType})', () async {
        whisper.load.completeError(error);
        await service.ensureModel(allowDownload: true);
        expect(statuses, [SpeechModelStatus.failed(failure)]);

        // The next cards ask again: nothing starts.
        await service.ensureModel(allowDownload: true);
        await service.ensureModel(allowDownload: true);
        expect(whisper.downloadsAllowed, [true]);

        whisper.load = Completer()..complete();
        await service.ensureModel(allowDownload: true, retry: true);
        expect(whisper.retries, [false, true]);
        expect(statuses.sublist(1), const [
          SpeechModelStatus.preparing,
          SpeechModelStatus.installed,
        ]);
        expect(service.isReady, isTrue);
      });
    }

    test('trying again without the consent only loads', () async {
      whisper.load.completeError(const FileSystemException('full'));
      await service.ensureModel(allowDownload: true);
      whisper.load = Completer()..completeError(ModelNotInstalledException());
      await service.ensureModel(retry: true);
      expect(whisper.downloadsAllowed, [true, false]);
      // The failure still waits for a real retry.
      expect(statuses.last.failure, SpeechModelFailure.device);
      await service.ensureModel(allowDownload: true);
      expect(whisper.downloadsAllowed, [true, false]);
    });

    test('withdrawing the consent stops the download and keeps a '
        'failure', () async {
      final loading = service.ensureModel(allowDownload: true);
      // Off at once, before the store has started anything.
      service.cancelModelDownload();
      expect(whisper.cancellation!.isCancelled, isTrue);
      whisper.load.completeError(const ModelDownloadCancelledException());
      await loading;
      expect(statuses, isEmpty);

      whisper.load = Completer()..completeError(const SocketException('off'));
      await service.ensureModel(allowDownload: true);
      expect(statuses.last.phase, SpeechModelPhase.failed);
      expect(whisper.cancellation!.isCancelled, isFalse);

      // Off then Download is not "Try again" (VOICE-18).
      service.cancelModelDownload();
      await service.ensureModel(allowDownload: true);
      expect(statuses.last.phase, SpeechModelPhase.failed);
      expect(whisper.downloadsAllowed, hasLength(2));
    });

    test('a retry stopped by Off keeps the failure', () async {
      whisper.load.completeError(const SocketException('off'));
      await service.ensureModel(allowDownload: true);
      whisper.load = Completer();
      final retry = service.ensureModel(allowDownload: true, retry: true);
      whisper.progress!(PonderInWhisperModel.base.bytes ~/ 2);
      service.cancelModelDownload();
      whisper.load.completeError(const ModelDownloadCancelledException());
      await retry;
      expect(
        statuses.last,
        const SpeechModelStatus.failed(SpeechModelFailure.network),
      );

      // On again, next cards: only "Try again" downloads (VOICE-18).
      await service.ensureModel(allowDownload: true);
      expect(whisper.downloadsAllowed, hasLength(2));
    });

    test('closing the service stops its download', () async {
      final loading = service.ensureModel(allowDownload: true);
      service.dispose();
      expect(whisper.cancellation!.isCancelled, isTrue);
      whisper.load.completeError(const ModelDownloadCancelledException());
      await loading;
      expect(statuses, isEmpty);
    });
  });
}
