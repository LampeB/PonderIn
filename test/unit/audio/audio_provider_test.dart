// SETG-06 and SETG-07: the speech rate and pitch chosen in the settings
// build the device voice of the player that reads the words. That voice then
// sends them to the platform (flutter_tts_service_test). V1 plays no recorded
// clip, whose pitch cannot be changed: every word goes through that voice.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ponderin/presentation/providers/audio/audio_provider.dart';
import 'package:ponderin/services/audio/audio_player_service.dart';
import 'package:ponderin/services/audio/elevenlabs_service.dart';
import 'package:ponderin/presentation/providers/settings/audio_settings_provider.dart';

class _DocumentsIn extends PathProviderPlatform {
  _DocumentsIn(this.path);
  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'the player reading words uses the chosen speech rate and pitch',
    () async {
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final subscription = container.listen(
        audioPlayerServiceProvider,
        (_, _) {},
      );
      expect(subscription.read().deviceVoiceSettings, (
        speechRate: .85,
        pitch: 1.0,
      ));

      final settings = container.read(audioSettingsProvider.notifier);
      await settings.setSpeechRate(.7);
      await settings.setPitch(1.2);

      expect(subscription.read().deviceVoiceSettings, (
        speechRate: .7,
        pitch: 1.2,
      ));
      subscription.close();
    },
  );

  test('V1 reads a word that has a recording with the device voice and the '
      'chosen pitch', () async {
    SharedPreferences.setMockInitialValues({'audio_pitch': 1.15});
    final folder = await Directory.systemTemp.createTemp('v1_no_recording');
    addTearDown(() => folder.delete(recursive: true));
    final paths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _DocumentsIn(folder.path);
    addTearDown(() => PathProviderPlatform.instance = paths);

    final voice = <MethodCall>[];
    final filePlayer = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    void record(String name, List<MethodCall> calls, Object? reply) {
      final channel = MethodChannel(name);
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return call.method == 'getEngines' ? <Object>[] : reply;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    }

    record('flutter_tts', voice, 1);
    record('xyz.luan/audioplayers', filePlayer, null);
    record('xyz.luan/audioplayers.global', filePlayer, null);

    // The recording is on the device already, as an account would leave it:
    // only the V1 rule keeps it silent, not a failed download.
    const recording = 'seed/ko/animals/cat.mp3';
    final cached = await ElevenLabsService(
      assetDownloader: (_) async => Uint8List.fromList([1, 2, 3]),
    ).downloadAndCache(recording);
    expect(File(cached!).existsSync(), isTrue);

    final container = ProviderContainer();
    addTearDown(container.dispose);
    final player = container.listen(audioPlayerServiceProvider, (_, _) {});
    container.read(audioSettingsProvider);
    await pumpEventQueue();

    await player.read().speak('고양이', 'ko', audioPath: recording);

    expect(filePlayer, isEmpty);
    expect(
      voice
          .where((call) => ['setPitch', 'speak'].contains(call.method))
          .map((call) => (call.method, call.arguments)),
      [('setPitch', 1.15), ('speak', '고양이')],
    );
    player.close();
  });
}
