import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/widget_keys.dart';
import '../../../services/speech/speech_model_status.dart';
import '../../providers/settings/whisper_consent_provider.dart';
import '../../providers/speech/whisper_speech_provider.dart';

/// Tells where the 142 MB speech model stands: progress while it downloads,
/// installed, or failed with a "Try again" button (VOICE-17, VOICE-18).
class SpeechModelStatusLine extends ConsumerWidget {
  const SpeechModelStatusLine({super.key, required this.status, this.color})
    : _text = null;

  /// A plain note, with no installation to report.
  const SpeechModelStatusLine.text(String text, {super.key})
    : status = SpeechModelStatus.idle,
      color = null,
      _text = text;

  final SpeechModelStatus status;

  /// Of everything here, on the pond. Null: the colours of the settings, until
  /// they move to the pond too (PR 11 of the charter).
  final Color? color;
  final String? _text;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final muted = cs.brightness == Brightness.dark
        ? AppColors.onDarkMuted
        : AppColors.muted;
    final downloading = status.phase == SpeechModelPhase.downloading;
    final busy = downloading || status.phase == SpeechModelPhase.preparing;
    final failed = status.phase == SpeechModelPhase.failed;
    final message =
        _text ??
        switch (status.phase) {
          SpeechModelPhase.idle => '',
          SpeechModelPhase.downloading => 'speech_model.downloading'.tr(
            namedArgs: {'percent': '${status.percent}'},
          ),
          SpeechModelPhase.preparing => 'speech_model.preparing'.tr(),
          SpeechModelPhase.installed => 'speech_model.installed'.tr(),
          SpeechModelPhase.failed => switch (status.failure!) {
            SpeechModelFailure.network => 'speech_model.failed_network'.tr(),
            SpeechModelFailure.rejected => 'speech_model.failed_rejected'.tr(),
            SpeechModelFailure.device => 'speech_model.failed_device'.tr(),
          },
        };
    return Column(
      key: const ValueKey(WidgetKeys.speechModelStatus),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The percentage is not announced at each step.
        Semantics(
          liveRegion: !downloading,
          child: Text(
            message,
            style: color == null
                ? AppTextStyles.fig(
                    13,
                    FontWeight.w500,
                  ).copyWith(color: failed ? cs.onSurface : muted)
                : PondText.caption.copyWith(color: color),
          ),
        ),
        if (busy)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: ExcludeSemantics(
              child: LinearProgressIndicator(
                // No endless animation while the engine loads.
                value: downloading ? status.percent / 100 : 1,
                minHeight: 4,
                color: color,
                backgroundColor: color?.withValues(alpha: .25),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        if (failed)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              key: const ValueKey(WidgetKeys.speechModelRetry),
              style: color == null
                  ? null
                  : TextButton.styleFrom(
                      foregroundColor: color,
                      textStyle: PondText.button.copyWith(
                        decoration: TextDecoration.underline,
                      ),
                    ),
              onPressed: () => unawaited(
                ref
                    .read(whisperSpeechProvider)
                    .ensureModel(
                      allowDownload:
                          ref.read(whisperConsentProvider) ==
                          WhisperConsent.granted,
                      retry: true,
                    ),
              ),
              child: Text('common.retry'.tr()),
            ),
          ),
      ],
    );
  }
}
