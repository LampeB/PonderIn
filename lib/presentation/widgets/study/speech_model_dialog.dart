import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/pond_palette.dart';
import '../../../core/widget_keys.dart';
import '../../../services/speech/speech_model_status.dart';
import '../../providers/settings/whisper_consent_provider.dart';
import '../../providers/speech/whisper_speech_provider.dart';
import '../pond_dialog.dart';
import 'speech_model_status_line.dart';

/// Says that the speech model is missing and asks whether to download it, size
/// shown (VOICE-13). Null when the question is closed without an answer.
Future<WhisperConsent?> askSpeechModelDownload(BuildContext context) =>
    showPondDialog<WhisperConsent>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text('quiz.whisper_consent_title'.tr()),
        content: Text('quiz.whisper_consent_body'.tr()),
        actions: [
          TextButton(
            key: const ValueKey(WidgetKeys.whisperConsentRefuse),
            onPressed: () => Navigator.pop(context, WhisperConsent.refused),
            child: Text('quiz.whisper_consent_refuse'.tr()),
          ),
          TextButton(
            key: const ValueKey(WidgetKeys.whisperConsentDownload),
            onPressed: () => Navigator.pop(context, WhisperConsent.granted),
            child: Text('quiz.whisper_consent_download'.tr()),
          ),
        ],
      ),
    );

/// Follows the accepted download of the speech model before a session starts
/// (VOICE-30). Ends when the learner starts the session: once the model is
/// installed, or earlier, and the download then goes on during the session.
/// Android's Back does nothing: it must not start the session.
Future<void> showSpeechModelDownload(BuildContext context) =>
    showPondDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          const PopScope(canPop: false, child: _SpeechModelDownloadDialog()),
    );

class _SpeechModelDownloadDialog extends ConsumerWidget {
  const _SpeechModelDownloadDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(speechModelStatusProvider);
    return AlertDialog(
      scrollable: true,
      title: Text('settings.whisper_model_label'.tr()),
      content: SpeechModelStatusLine(
        status: status,
        color: PondPalette.inkSecondary,
      ),
      actions: [
        TextButton(
          key: const ValueKey(WidgetKeys.speechModelStart),
          onPressed: () => Navigator.pop(context),
          child: Text(
            switch (status.phase) {
              SpeechModelPhase.installed => 'start_session.start',
              SpeechModelPhase.failed => 'speech_model.start_without',
              _ => 'speech_model.start_now',
            }.tr(),
          ),
        ),
      ],
    );
  }
}
