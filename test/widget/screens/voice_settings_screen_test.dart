import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/presentation/providers/settings/stt_engine_mode_provider.dart';
import 'package:ponderin/presentation/providers/settings/whisper_consent_provider.dart';
import 'package:ponderin/presentation/providers/speech/whisper_speech_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ponderin/core/constants/app_constants.dart';
import 'package:ponderin/core/utils/answer_validator.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/presentation/providers/settings/audio_settings_provider.dart';
import 'package:ponderin/presentation/screens/settings/voice_settings_screen.dart';
import 'package:ponderin/services/speech/speech_model_status.dart';
import 'package:ponderin/services/speech/whisper_speech_service.dart';
import '../../helpers/pump_screen.dart';

/// Voice and listening: each choice drives its own provider and is kept.

class _FakeWhisper implements WhisperSpeechService {
  final retries = <bool>[];
  int cancels = 0;

  @override
  Future<void> ensureModel({
    bool allowDownload = false,
    bool retry = false,
  }) async => retries.add(retry && allowDownload);

  @override
  void cancelModelDownload() => cancels++;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(initTestLocalization);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> pump(
    WidgetTester tester, {
    bool whisperSupported = false,
    SpeechModelStatus storedModel = SpeechModelStatus.idle,
    WhisperSpeechService? whisper,
  }) => pumpScreen(
    tester,
    screen: const VoiceSettingsScreen(),
    overrides: [
      if (whisperSupported) whisperSupportedProvider.overrideWithValue(true),
      storedSpeechModelStatusProvider.overrideWith((ref) async => storedModel),
      if (whisper != null) whisperSpeechProvider.overrideWithValue(whisper),
    ],
  );

  Future<void> scrollToText(WidgetTester tester, String text) async {
    await tester.scrollUntilVisible(
      find.text(text),
      80,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  testWidgets('selecting the fast speech option persists rate 1.1', (
    tester,
  ) async {
    await pump(tester);
    final fastLabel = 'settings.audio_speed_fast'.tr();
    await scrollToText(tester, fastLabel);

    await tester.tap(find.text(fastLabel));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byKey(const ValueKey(WidgetKeys.screenVoice))),
    );
    expect(container.read(audioSettingsProvider).speechRate, 1.1);
  });

  // SETG-07: audio_provider_test proves that the voice reading the words uses
  // this stored pitch.
  for (final (key, pitch) in [
    ('settings.audio_pitch_low', 0.85),
    ('settings.audio_pitch_high', 1.15),
  ]) {
    testWidgets('choosing $key stores the voice pitch $pitch', (tester) async {
      await pump(tester);
      await scrollToText(tester, 'settings.audio_pitch_label'.tr());

      await tester.tap(find.text(key.tr()));
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byKey(const ValueKey(WidgetKeys.screenVoice))),
      );
      expect(container.read(audioSettingsProvider).pitch, pitch);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getDouble('audio_pitch'), pitch);
    });
  }

  // VOICE-09 and VOICE-10: the quiz reads this stored value back (see
  // quiz_screen_test, "voice tolerance setting").
  for (final (key, threshold) in [
    ('settings.voice_tolerance_lenient', 0.55),
    ('settings.voice_tolerance_strict', 0.85),
  ]) {
    testWidgets('choosing $key stores the voice threshold $threshold', (
      tester,
    ) async {
      addTearDown(
        () => AnswerValidator.drivingThreshold =
            AppConstants.fuzzyThresholdDriving,
      );
      await pump(tester);
      final label = key.tr();
      await scrollToText(tester, label);

      await tester.tap(find.text(label));
      await tester.pumpAndSettle();

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getDouble('voice_strictness'), threshold);
      expect(AnswerValidator.drivingThreshold, threshold);
    });
  }

  // SETG-10: the quiz reads this stored engine through the real notifier
  // (quiz_screen_test, "a near-miss spoken answer under ... tolerance" stores
  // System and listens with it).
  testWidgets('choosing the System engine stores it for the voice modes', (
    tester,
  ) async {
    await pump(tester);
    final label = 'settings.stt_engine_system'.tr();
    await scrollToText(tester, label);
    final container = ProviderScope.containerOf(
      tester.element(find.byKey(const ValueKey(WidgetKeys.screenVoice))),
    );
    expect(container.read(sttEngineModeProvider), SttEngineMode.race);

    await tester.tap(find.text(label));
    await tester.pumpAndSettle();

    expect(container.read(sttEngineModeProvider), SttEngineMode.system);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('settings_stt_engine_mode'), 'system');
  });

  // VOICE-13 (V1-23): the consent to the 142 MB Whisper download can be
  // changed in the settings, only where the model can run.
  testWidgets('the speech model row stores the Whisper download consent', (
    tester,
  ) async {
    await pump(tester, whisperSupported: true);
    final label = 'settings.whisper_model_label'.tr();
    await scrollToText(tester, label);
    expect(find.textContaining('142'), findsWidgets);
    final container = ProviderScope.containerOf(
      tester.element(find.byKey(const ValueKey(WidgetKeys.screenVoice))),
    );
    expect(container.read(whisperConsentProvider), WhisperConsent.unknown);

    await tester.tap(find.text('settings.whisper_model_on'.tr()));
    await tester.pumpAndSettle();
    expect(container.read(whisperConsentProvider), WhisperConsent.granted);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('settings_whisper_model_consent'), 'granted');

    await tester.tap(find.text('settings.whisper_model_off'.tr()));
    await tester.pumpAndSettle();
    expect(container.read(whisperConsentProvider), WhisperConsent.refused);
    expect(prefs.getString('settings_whisper_model_consent'), 'refused');
  });

  // VOICE-19: the answer about the online speech service can be changed.
  testWidgets('the online speech row stores the consent', (tester) async {
    await pump(tester);
    await scrollToText(tester, 'settings.online_speech_label'.tr());
    final prefs = await SharedPreferences.getInstance();
    for (final (option, saved) in [
      ('settings.online_speech_on', 'granted'),
      ('settings.online_speech_off', 'refused'),
    ]) {
      await tester.ensureVisible(find.text(option.tr()));
      await tester.tap(find.text(option.tr()));
      await tester.pumpAndSettle();
      expect(prefs.getString('settings_online_speech_consent'), saved);
    }
  });

  // VOICE-17 and VOICE-18: the row tells where the model stands.
  testWidgets('the speech model row shows the download, its end and its '
      'failure', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final whisper = _FakeWhisper();
    await pump(tester, whisperSupported: true, whisper: whisper);
    final line = find.byKey(const ValueKey(WidgetKeys.speechModelStatus));
    await scrollToText(tester, 'settings.whisper_model_label'.tr());
    expect(line, findsNothing);

    await tester.tap(find.text('settings.whisper_model_on'.tr()));
    await tester.pumpAndSettle();
    expect(find.text('speech_model.pending'.tr()), findsOneWidget);

    final container = ProviderScope.containerOf(tester.element(line));
    // The quiz builds the service; the settings only read what it reports.
    container.read(whisperSpeechProvider);
    final status = container.read(speechModelStatusProvider.notifier);
    status.set(const SpeechModelStatus.downloading(12));
    await tester.pumpAndSettle();
    expect(
      find.text('speech_model.downloading'.tr(namedArgs: {'percent': '12'})),
      findsOneWidget,
    );
    status.set(const SpeechModelStatus.failed(SpeechModelFailure.rejected));
    await tester.pumpAndSettle();
    expect(find.text('speech_model.failed_rejected'.tr()), findsOneWidget);
    final retry = find.byKey(const ValueKey(WidgetKeys.speechModelRetry));
    await tester.ensureVisible(retry);
    await tester.tap(retry);
    expect(whisper.retries, [true]);
    status.set(SpeechModelStatus.installed);
    await tester.pumpAndSettle();
    expect(find.text('speech_model.installed'.tr()), findsOneWidget);

    await tester.tap(find.text('settings.whisper_model_off'.tr()));
    await tester.pumpAndSettle();
    expect(whisper.cancels, 1);
  });

  testWidgets('the speech model row says when the model is installed', (
    tester,
  ) async {
    await pump(
      tester,
      whisperSupported: true,
      storedModel: SpeechModelStatus.installed,
    );
    await scrollToText(tester, 'speech_model.installed'.tr());
    expect(find.text('speech_model.installed'.tr()), findsOneWidget);
  });

  // After a restart, or Off then Download: the refusal is kept on the device,
  // so the row must not announce a download that would not start.
  testWidgets('the speech model row still tells a refused file later', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final whisper = _FakeWhisper();
    await pump(
      tester,
      whisperSupported: true,
      whisper: whisper,
      storedModel: const SpeechModelStatus.failed(SpeechModelFailure.rejected),
    );
    expect(find.text('speech_model.failed_rejected'.tr()), findsNothing);
    await tester.tap(find.text('settings.whisper_model_on'.tr()));
    await tester.pumpAndSettle();
    expect(find.text('speech_model.failed_rejected'.tr()), findsOneWidget);
    expect(find.text('speech_model.pending'.tr()), findsNothing);
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.speechModelRetry)));
    expect(whisper.retries, [true]);
  });

  testWidgets('no speech model row where Whisper cannot run', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pump(tester);
    expect(find.text('settings.whisper_model_label'.tr()), findsNothing);
  });
}
