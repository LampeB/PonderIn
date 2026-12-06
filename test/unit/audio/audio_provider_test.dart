// SETG-06 and SETG-07: the speech rate and pitch chosen in the settings
// build the player that reads the words. The device voice then receives them
// (flutter_tts_service_test) and recorded clips the rate
// (audio_player_service_test).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vocab_kr/presentation/providers/audio/audio_provider.dart';
import 'package:vocab_kr/services/audio/audio_player_service.dart';
import 'package:vocab_kr/presentation/providers/settings/audio_settings_provider.dart';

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
      expect(subscription.read().voiceSettings, (speechRate: .85, pitch: 1.0));

      final settings = container.read(audioSettingsProvider.notifier);
      await settings.setSpeechRate(.7);
      await settings.setPitch(1.2);

      expect(subscription.read().voiceSettings, (speechRate: .7, pitch: 1.2));
      subscription.close();
    },
  );
}
