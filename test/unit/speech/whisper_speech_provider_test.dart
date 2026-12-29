import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/presentation/providers/speech/whisper_speech_provider.dart';
import 'package:ponderin/services/speech/speech_model_status.dart';
import 'package:ponderin_whisper/ponderin_whisper.dart';

/// The engine's answers about the file on the device.
class _Engine extends PonderInWhisper {
  _Engine({this.verified = false, this.rejected = false})
    : super(model: PonderInWhisperModel.base);

  final bool verified;
  final bool rejected;
  int checks = 0;

  // The size alone always looks right: it must not be trusted.
  @override
  Future<bool> isModelInstalled() async => true;

  @override
  Future<bool> isModelVerified() async {
    checks++;
    return verified;
  }

  @override
  Future<bool> isModelRejected() async => rejected;

  @override
  Future<void> ensureModel({
    bool allowDownload = false,
    bool retry = false,
    ModelDownloadCancellation? cancellation,
    void Function(int receivedBytes)? onProgress,
  }) async {
    onProgress?.call(0);
    throw const SocketException('offline');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // The service opens a recorder and releases it after the test. Without its
  // plugin, that late call fails once the test is over: the run then fails,
  // sometimes without naming a test. Never removed, since the release can come
  // after any tearDown.
  setUpAll(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('com.llfbandit.record/messages'),
          (_) async => null,
        ),
  );

  ProviderContainer containerFor(PonderInWhisper? engine) {
    final container = ProviderContainer(
      overrides: [whisperEngineProvider.overrideWithValue(engine)],
    );
    addTearDown(container.dispose);
    return container;
  }

  // VOICE-17 and VOICE-18, after a restart of the app.
  for (final (name, engine, expected) in [
    ('verified', _Engine(verified: true), SpeechModelStatus.installed),
    ('right size, wrong content', _Engine(), SpeechModelStatus.idle),
    (
      'refused',
      _Engine(rejected: true),
      const SpeechModelStatus.failed(SpeechModelFailure.rejected),
    ),
    ('cannot run here', null, SpeechModelStatus.idle),
  ]) {
    test('the settings read the state of the model on the device '
        '($name)', () async {
      final container = containerFor(engine);
      expect(
        await container.read(storedSpeechModelStatusProvider.future),
        expected,
      );
    });
  }

  test('a verified model is read once', () async {
    final engine = _Engine(verified: true);
    final container = containerFor(engine);
    await container.read(storedSpeechModelStatusProvider.future);
    await container.pump();
    await container.read(storedSpeechModelStatusProvider.future);
    expect(engine.checks, 1);
  });

  test('the service tells the screens where the installation stands', () async {
    final container = containerFor(_Engine());
    final statuses = <SpeechModelStatus>[];
    container.listen(
      speechModelStatusProvider,
      (_, status) => statuses.add(status),
    );
    await container
        .read(whisperSpeechProvider)
        .ensureModel(allowDownload: true);
    expect(statuses, const [
      SpeechModelStatus.downloading(0),
      SpeechModelStatus.failed(SpeechModelFailure.network),
    ]);
  });
}
