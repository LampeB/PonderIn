import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/widget_keys.dart';
import '../../../services/speech/speech_model_status.dart';
import '../../providers/settings/audio_settings_provider.dart';
import '../../providers/settings/online_speech_consent_provider.dart';
import '../../providers/settings/stt_engine_mode_provider.dart';
import '../../providers/settings/whisper_consent_provider.dart';
import '../../providers/speech/whisper_speech_provider.dart';
import '../../widgets/pond_card.dart';
import '../../widgets/pond_settings.dart';
import '../../widgets/study/speech_model_status_line.dart';

/// Opened from Me: the voice that reads the words, then how the app listens,
/// with the two consents that go with it.
class VoiceSettingsScreen extends ConsumerWidget {
  const VoiceSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final audio = ref.watch(audioSettingsProvider);
    final audioNotifier = ref.read(audioSettingsProvider.notifier);

    return PondSubpage(
      screenKey: WidgetKeys.screenVoice,
      title: 'voice_settings.title'.tr(),
      slivers: [
        SliverToBoxAdapter(
          child: _Card(
            label: 'voice_settings.section_reading'.tr(),
            children: [
              PondChipSetting<double>(
                label: 'settings.audio_speed_label'.tr(),
                choices: {
                  0.6: 'settings.audio_speed_slow'.tr(),
                  0.85: 'settings.audio_speed_normal'.tr(),
                  1.1: 'settings.audio_speed_fast'.tr(),
                },
                selected: audio.speechRate,
                onSelected: audioNotifier.setSpeechRate,
              ),
              PondChipSetting<double>(
                label: 'settings.audio_pitch_label'.tr(),
                choices: {
                  0.85: 'settings.audio_pitch_low'.tr(),
                  1.0: 'settings.audio_pitch_normal'.tr(),
                  1.15: 'settings.audio_pitch_high'.tr(),
                },
                selected: audio.pitch,
                onSelected: audioNotifier.setPitch,
              ),
            ],
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
        SliverToBoxAdapter(
          child: _Card(
            label: 'voice_settings.section_listening'.tr(),
            children: [
              // How close a spoken answer must be: 0.55 accepts « Mauvi » for
              // « mauvais », which scores about 0.60.
              PondChipSetting<double>(
                label: 'settings.voice_tolerance_label'.tr(),
                choices: {
                  0.55: 'settings.voice_tolerance_lenient'.tr(),
                  0.75: 'settings.voice_tolerance_normal'.tr(),
                  0.85: 'settings.voice_tolerance_strict'.tr(),
                },
                selected: audio.voiceStrictness,
                onSelected: audioNotifier.setVoiceStrictness,
              ),
              _ListenTimeSlider(
                seconds: audio.listenSeconds,
                onChanged: audioNotifier.setListenSeconds,
              ),
              // The recognizer of the phone alone, or the experimental race
              // of several engines (see SttEngineMode).
              PondChipSetting<SttEngineMode>(
                label: 'settings.stt_engine_label'.tr(),
                choices: {
                  SttEngineMode.system: 'settings.stt_engine_system'.tr(),
                  SttEngineMode.race: 'settings.stt_engine_race'.tr(),
                },
                selected: ref.watch(sttEngineModeProvider),
                onSelected: ref.read(sttEngineModeProvider.notifier).set,
              ),
              // Consent to the 142 MB download of Whisper (V1-23), only where
              // the model can run. On, it downloads at the next session aloud
              // with the race; off, it never does.
              if (ref.read(whisperSupportedProvider))
                PondChipSetting<bool>(
                  label: 'settings.whisper_model_label'.tr(),
                  choices: {
                    false: 'settings.whisper_model_off'.tr(),
                    true: 'settings.whisper_model_on'.tr(),
                  },
                  selected:
                      ref.watch(whisperConsentProvider) ==
                      WhisperConsent.granted,
                  onSelected: (granted) => _allowWhisper(ref, granted),
                  note: const _SpeechModelState(),
                ),
              // Consent to the online speech service of the phone (VOICE-19).
              if (ref.watch(onlineSpeechSupportedProvider))
                PondChipSetting<bool>(
                  label: 'settings.online_speech_label'.tr(),
                  choices: {
                    false: 'settings.online_speech_off'.tr(),
                    true: 'settings.online_speech_on'.tr(),
                  },
                  selected:
                      ref.watch(onlineSpeechConsentProvider) ==
                      OnlineSpeechConsent.granted,
                  onSelected: (granted) => ref
                      .read(onlineSpeechConsentProvider.notifier)
                      .set(
                        granted
                            ? OnlineSpeechConsent.granted
                            : OnlineSpeechConsent.refused,
                      ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  void _allowWhisper(WidgetRef ref, bool granted) {
    ref
        .read(whisperConsentProvider.notifier)
        .set(granted ? WhisperConsent.granted : WhisperConsent.refused);
    if (!granted && ref.exists(whisperSpeechProvider)) {
      ref.read(whisperSpeechProvider).cancelModelDownload();
    }
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.label, required this.children});

  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => PondCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: PondLabel(label)),
        ...children,
      ],
    ),
  );
}

/// Under the choice about the speech model: installed or not, progress, failure
/// (D3 of the December 2026 acceptance test).
class _SpeechModelState extends ConsumerWidget {
  const _SpeechModelState();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    var status = ref.watch(speechModelStatusProvider);
    if (status.phase == SpeechModelPhase.idle) {
      final stored = ref.watch(storedSpeechModelStatusProvider);
      // Nothing to tell while the file on the device is checked.
      if (stored.isLoading && !stored.hasValue) return const SizedBox.shrink();
      status = stored.valueOrNull ?? status;
    }
    // Without the consent only an installed model is worth telling.
    if (ref.watch(whisperConsentProvider) != WhisperConsent.granted &&
        status.phase != SpeechModelPhase.installed) {
      return const SizedBox.shrink();
    }
    const color = PondPalette.inkSecondary;
    final Widget line;
    if (status.phase != SpeechModelPhase.idle) {
      line = SpeechModelStatusLine(status: status, color: color);
    } else if (ref.watch(sttEngineModeProvider) == SttEngineMode.race) {
      line = SpeechModelStatusLine.text(
        'speech_model.pending'.tr(),
        color: color,
      );
    } else {
      return const SizedBox.shrink();
    }
    return Padding(padding: const EdgeInsets.only(top: 8), child: line);
  }
}

/// How long a voice session listens for the answer: the bar of the session
/// empties in that time.
class _ListenTimeSlider extends StatelessWidget {
  const _ListenTimeSlider({required this.seconds, required this.onChanged});

  final int seconds;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final value = 'settings.listen_time_value'.tr(namedArgs: {'n': '$seconds'});
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'settings.listen_time_label'.tr(),
                  style: PondText.body.copyWith(color: PondPalette.ink),
                ),
              ),
              Text(
                value,
                key: const ValueKey('listen_time_value'),
                style: PondText.button.copyWith(color: PondPalette.ink),
              ),
            ],
          ),
          Slider(
            key: const ValueKey('listen_time_slider'),
            value: seconds.toDouble(),
            min: AudioSettings.minListenSeconds.toDouble(),
            max: AudioSettings.maxListenSeconds.toDouble(),
            divisions:
                AudioSettings.maxListenSeconds - AudioSettings.minListenSeconds,
            label: value,
            activeColor: PondPalette.action,
            inactiveColor: PondPalette.inkSecondary.withValues(alpha: .4),
            onChanged: (value) => onChanged(value.round()),
          ),
        ],
      ),
    );
  }
}
