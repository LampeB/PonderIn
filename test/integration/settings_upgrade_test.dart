// UPG-09: the settings an older version saved survive the upgrade. The
// preferences below are written under the keys and types the released builds
// use (the default pair in its oldest, two-key form); a renamed key or a
// changed type would bring the defaults back after an update, and this test
// fails.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ponderin/presentation/providers/notifications/notification_provider.dart';
import 'package:ponderin/presentation/providers/settings/audio_settings_provider.dart';
import 'package:ponderin/presentation/providers/settings/create_list_pair_provider.dart';
import 'package:ponderin/presentation/providers/settings/default_pair_provider.dart';
import 'package:ponderin/presentation/providers/settings/settings_provider.dart';
import 'package:ponderin/presentation/providers/settings/stt_engine_mode_provider.dart';
import 'package:ponderin/services/notifications/notification_service.dart';

class _Reminders implements NotificationService {
  @override
  Future<void> scheduleDailyReminder({
    int hour = 9,
    int minute = 0,
    Locale? locale,
  }) async {}

  @override
  Future<void> cancelDailyReminder() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Every setting of the former Settings screen and of the reminders, as an older
/// version left it on the phone. None is a default value. The interface
/// language is not here: `easy_localization` saves it under its own `locale`
/// key, and the journeys flow (interface_language_journeys_flow_test.dart)
/// starts from that saved key.
const _savedByOldVersion = <String, Object>{
  'settings_theme_mode': 'dark',
  'audio_speech_rate': 0.6,
  'audio_pitch': 1.3,
  'voice_strictness': 0.72,
  'audio_listen_seconds': 11,
  'settings_stt_engine_mode': 'system',
  'settings_default_lang_a': 'en',
  'settings_default_lang_b': 'fr',
  'settings_create_list_pair': 'ko>en',
  'notif_daily_enabled': false,
  'notif_hour': 20,
  'notif_minute': 45,
  'notif_streak_enabled': false,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'settings saved by an older version are the same after the upgrade',
    () async {
      SharedPreferences.setMockInitialValues(Map.of(_savedByOldVersion));
      final container = ProviderContainer(
        overrides: [
          notificationServiceProvider.overrideWithValue(_Reminders()),
        ],
      );
      addTearDown(container.dispose);

      // Build every setting, then let each one finish reading the phone.
      container
        ..read(themeModeProvider)
        ..read(audioSettingsProvider)
        ..read(createListPairProvider);
      await container.read(defaultPairProvider.notifier).restored;
      await container.read(sttEngineModeProvider.notifier).restored;
      container.read(notificationSettingsProvider);
      await container.read(notificationSettingsProvider.notifier).restored;
      await pumpEventQueue();

      expect(container.read(themeModeProvider), ThemeMode.dark);
      final audio = container.read(audioSettingsProvider);
      expect(audio.speechRate, 0.6);
      expect(audio.pitch, 1.3);
      expect(audio.voiceStrictness, 0.72);
      expect(audio.listenSeconds, 11);
      expect(container.read(sttEngineModeProvider), SttEngineMode.system);
      expect(container.read(defaultPairProvider), ('en', 'fr'));
      expect(container.read(createListPairProvider), ('ko', 'en'));
      final reminders = container.read(notificationSettingsProvider);
      expect(reminders.dailyReminderEnabled, isFalse);
      expect(reminders.reminderHour, 20);
      expect(reminders.reminderMinute, 45);
      expect(reminders.streakWarningEnabled, isFalse);
    },
  );
}
