import 'package:easy_localization/easy_localization.dart';
import '../../../core/languages.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../providers/auth/auth_provider.dart';
import '../../providers/purchases/purchase_provider.dart';
import '../../providers/settings/settings_provider.dart';
import '../../providers/settings/audio_settings_provider.dart';
import '../../providers/settings/stt_engine_mode_provider.dart';
import '../../providers/settings/whisper_consent_provider.dart';
import '../../providers/settings/online_speech_consent_provider.dart';
import '../../providers/speech/whisper_speech_provider.dart';
import '../../../domain/entities/subscription_type.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/stt_diagnostics.dart';
import '../../../core/widget_keys.dart';
import '../../widgets/dotted_ground.dart';
import '../../widgets/frosted_box.dart';
import '../../widgets/study/speech_model_status_line.dart';
import '../../../services/speech/speech_model_status.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // V1 has no account: no account card, no subscription and no sign-out
    // (SETG-11, V1-06). With accounts (V2) the three sections come back.
    final accounts = ref.watch(accountsEnabledProvider);
    final user = ref.watch(currentUserProvider);
    final themeMode = ref.watch(themeModeProvider);
    final isPremium = ref.watch(isPremiumProvider);
    final audioSettings = ref.watch(audioSettingsProvider);

    final cs = Theme.of(context).colorScheme;
    final isDark = cs.brightness == Brightness.dark;
    final muted = isDark ? AppColors.onDarkMuted : AppColors.muted;
    final faint = isDark ? AppColors.onDarkFaint : AppColors.faint;

    return Scaffold(
      key: const ValueKey(WidgetKeys.screenSettings),
      // Background from AppTheme.scaffoldBackgroundColor.
      appBar: AppBar(
        // AppBarTheme provides title style and icon colors.
        title: Text('settings.title'.tr()),
      ),
      body: Stack(
        children: [
          const DottedGround(),
          ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              // ── Compte ──────────────────────────────────────────────────────
              if (accounts) ...[
                _EyebrowSection('settings.section_account'.tr()),
                FrostedBox(
                  borderRadius: BorderRadius.circular(18),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      _SmallAvatar(
                        name: user?.displayName ?? user?.username ?? '?',
                        url: user?.avatarUrl,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              user?.displayName ?? user?.username ?? '—',
                              style: AppTextStyles.fig(
                                15,
                                FontWeight.w600,
                              ).copyWith(color: cs.onSurface),
                            ),
                            Text(
                              '@${user?.username ?? ''}',
                              style: AppTextStyles.caption.copyWith(
                                color: faint,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
              ],
              // ── Apparence ───────────────────────────────────────────────────
              _EyebrowSection('settings.section_appearance'.tr()),
              FrostedBox(
                borderRadius: BorderRadius.circular(18),
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: cs.outline.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.brightness_6_outlined,
                        color: muted,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        'settings.theme_label'.tr(),
                        style: AppTextStyles.fig(
                          15,
                          FontWeight.w500,
                        ).copyWith(color: cs.onSurface),
                      ),
                    ),
                    // Theme pill buttons
                    Row(
                      children: [
                        _ThemePill(
                          icon: Icons.light_mode_outlined,
                          label: 'settings.theme_light'.tr(),
                          selected: themeMode == ThemeMode.light,
                          onTap: () => ref
                              .read(themeModeProvider.notifier)
                              .set(ThemeMode.light),
                        ),
                        _ThemePill(
                          icon: Icons.brightness_auto_outlined,
                          label: 'settings.theme_system'.tr(),
                          selected: themeMode == ThemeMode.system,
                          onTap: () => ref
                              .read(themeModeProvider.notifier)
                              .set(ThemeMode.system),
                        ),
                        _ThemePill(
                          icon: Icons.dark_mode_outlined,
                          label: 'settings.theme_dark'.tr(),
                          selected: themeMode == ThemeMode.dark,
                          onTap: () => ref
                              .read(themeModeProvider.notifier)
                              .set(ThemeMode.dark),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              // ── Audio & Voix ─────────────────────────────────────────────────
              _EyebrowSection('settings.section_audio'.tr()),
              FrostedBox(
                borderRadius: BorderRadius.circular(18),
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  children: [
                    _AudioSettingRow(
                      icon: Icons.speed_rounded,
                      label: 'settings.audio_speed_label'.tr(),
                      options: [
                        'settings.audio_speed_slow'.tr(),
                        'settings.audio_speed_normal'.tr(),
                        'settings.audio_speed_fast'.tr(),
                      ],
                      values: const [0.6, 0.85, 1.1],
                      current: audioSettings.speechRate,
                      onSelect: (v) => ref
                          .read(audioSettingsProvider.notifier)
                          .setSpeechRate(v),
                    ),
                    const SizedBox(height: 12),
                    _AudioSettingRow(
                      icon: Icons.graphic_eq_rounded,
                      label: 'settings.audio_pitch_label'.tr(),
                      options: [
                        'settings.audio_pitch_low'.tr(),
                        'settings.audio_pitch_normal'.tr(),
                        'settings.audio_pitch_high'.tr(),
                      ],
                      values: const [0.85, 1.0, 1.15],
                      current: audioSettings.pitch,
                      onSelect: (v) =>
                          ref.read(audioSettingsProvider.notifier).setPitch(v),
                    ),
                    const SizedBox(height: 12),
                    _AudioSettingRow(
                      icon: Icons.hearing_rounded,
                      label: 'settings.voice_tolerance_label'.tr(),
                      options: [
                        'settings.voice_tolerance_lenient'.tr(),
                        'settings.voice_tolerance_normal'.tr(),
                        'settings.voice_tolerance_strict'.tr(),
                      ],
                      // Acceptance threshold for spoken answers: lower =
                      // more forgiving of recognition near-misses.
                      // Souple 0.55: near-misses like "Mauvi" for
                      // "mauvais" score ~0.60 — 0.65 still bounced them.
                      values: const [0.55, 0.75, 0.85],
                      current: audioSettings.voiceStrictness,
                      onSelect: (v) => ref
                          .read(audioSettingsProvider.notifier)
                          .setVoiceStrictness(v),
                    ),
                    const SizedBox(height: 12),
                    // Recognition pipeline A/B toggle (see SttEngineMode):
                    // Système = platform recognizer only; Course = the
                    // experimental SttRace pipeline. On-device comparison
                    // without reinstalling.
                    _AudioSettingRow(
                      icon: Icons.mic_external_on_outlined,
                      label: 'settings.stt_engine_label'.tr(),
                      options: [
                        'settings.stt_engine_system'.tr(),
                        'settings.stt_engine_race'.tr(),
                      ],
                      values: const [0, 1],
                      current: ref
                          .watch(sttEngineModeProvider)
                          .index
                          .toDouble(),
                      onSelect: (v) => ref
                          .read(sttEngineModeProvider.notifier)
                          .set(
                            v == 0 ? SttEngineMode.system : SttEngineMode.race,
                          ),
                    ),
                    // Consent to the 142 MB Whisper download (V1-23), only
                    // where the model can run. Turning it on downloads at the
                    // next voice quiz under Course; off never downloads.
                    if (ref.read(whisperSupportedProvider)) ...[
                      const SizedBox(height: 12),
                      _AudioSettingRow(
                        icon: Icons.download_outlined,
                        label: 'settings.whisper_model_label'.tr(),
                        options: [
                          'settings.whisper_model_off'.tr(),
                          'settings.whisper_model_on'.tr(),
                        ],
                        values: const [0, 1],
                        current:
                            ref.watch(whisperConsentProvider) ==
                                WhisperConsent.granted
                            ? 1
                            : 0,
                        onSelect: (v) {
                          final granted = v == 1;
                          ref
                              .read(whisperConsentProvider.notifier)
                              .set(
                                granted
                                    ? WhisperConsent.granted
                                    : WhisperConsent.refused,
                              );
                          if (!granted && ref.exists(whisperSpeechProvider)) {
                            ref
                                .read(whisperSpeechProvider)
                                .cancelModelDownload();
                          }
                        },
                      ),
                      const _SpeechModelState(),
                    ],
                    // Consent to the phone's online speech service (VOICE-19).
                    if (ref.watch(onlineSpeechSupportedProvider)) ...[
                      const SizedBox(height: 12),
                      _AudioSettingRow(
                        icon: Icons.cloud_outlined,
                        label: 'settings.online_speech_label'.tr(),
                        options: [
                          'settings.online_speech_off'.tr(),
                          'settings.online_speech_on'.tr(),
                        ],
                        values: const [0, 1],
                        current:
                            ref.watch(onlineSpeechConsentProvider) ==
                                OnlineSpeechConsent.granted
                            ? 1
                            : 0,
                        onSelect: (v) => ref
                            .read(onlineSpeechConsentProvider.notifier)
                            .set(
                              v == 1
                                  ? OnlineSpeechConsent.granted
                                  : OnlineSpeechConsent.refused,
                            ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    // How long a voice quiz listens for the answer (user
                    // request 2026-10-02) — the listening bar drains over
                    // exactly this window.
                    _ListenTimeSlider(
                      seconds: audioSettings.listenSeconds,
                      onChanged: (v) => ref
                          .read(audioSettingsProvider.notifier)
                          .setListenSeconds(v),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              // ── Notifications ────────────────────────────────────────────────
              _EyebrowSection('settings.section_notifications'.tr()),
              _NavTile(
                icon: Icons.notifications_outlined,
                label: 'settings.notifications_reminders'.tr(),
                onTap: () => context.push('/notifications'),
              ),
              // ── Abonnement ───────────────────────────────────────────────────
              if (accounts) ...[
                const SizedBox(height: 24),
                _EyebrowSection('settings.section_subscription'.tr()),
                FrostedBox(
                  borderRadius: BorderRadius.circular(18),
                  padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: isPremium
                              ? AppColors.clay.withValues(alpha: 0.12)
                              : cs.outline.withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.workspace_premium_outlined,
                          color: isPremium ? AppColors.clay : faint,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isPremium
                                  ? 'settings.subscription_premium'.tr()
                                  : 'settings.subscription_free'.tr(),
                              style: AppTextStyles.fig(
                                15,
                                FontWeight.w500,
                              ).copyWith(color: cs.onSurface),
                            ),
                            Text(
                              _subscriptionLabel(ref),
                              style: AppTextStyles.caption.copyWith(
                                color: muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      // The offer comes back with subscriptions (V3).
                      if (!isPremium && ref.watch(subscriptionsEnabledProvider))
                        GestureDetector(
                          onTap: () => context.push('/paywall'),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.clay,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              'settings.upgrade_button'.tr(),
                              style: AppTextStyles.fig(
                                12,
                                FontWeight.w700,
                              ).copyWith(color: Colors.white),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 24),
              // ── Langue ───────────────────────────────────────────────────────
              _EyebrowSection('settings.section_language'.tr()),
              _NavTile(
                icon: Icons.language_rounded,
                label: 'settings.language_label'.tr(),
                // Localizations.localeOf == context.locale in the app (MaterialApp
                // gets its locale from EasyLocalization) but doesn't require the
                // EasyLocalization ancestor, so the screen stays widget-testable.
                subtitle: _languageName(
                  Localizations.localeOf(context).languageCode,
                ),
                onTap: () => _showLanguagePicker(context),
              ),
              // ── Dev (STT diagnostics builds only). The grammar unlock moved
              // to the hidden test tools screen (docs/test-tools.md).
              if (sttDiagnosticsEnabled) ...[
                const SizedBox(height: 24),
                _EyebrowSection('DEV'),
                _NavTile(
                  icon: Icons.mic_external_on_rounded,
                  label: 'Laboratoire STT',
                  subtitle:
                      'Enregistre des mots pour mesurer la reconnaissance',
                  onTap: () => context.push('/stt-lab'),
                ),
              ],
              // ── Compte — actions ─────────────────────────────────────────────
              if (accounts) ...[
                const SizedBox(height: 24),
                _EyebrowSection('settings.section_actions'.tr()),
                _NavTile(
                  icon: Icons.logout_rounded,
                  label: 'settings.signout'.tr(),
                  destructive: true,
                  onTap: () => _confirmSignOut(context, ref),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('settings.signout_dialog_title'.tr()),
        content: Text('settings.signout_dialog_body'.tr()),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('common.cancel'.tr()),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.rose),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'settings.signout_confirm'.tr(),
              style: AppTextStyles.fig(
                14,
                FontWeight.w600,
              ).copyWith(color: AppColors.rose),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(authStateProvider.notifier).signOut();
      if (context.mounted) context.go('/welcome');
    }
  }
}

// The current app language, shown in its own language (autonym).
String _languageName(String code) => Languages.autonym(code);

void _showLanguagePicker(BuildContext context) {
  showDialog<void>(
    context: context,
    builder: (_) => const _LanguagePickerDialog(),
  );
}

/// App-language picker. Each option shows the language's autonym (日本語,
/// Deutsch…). Tapping switches the app language live and KEEPS the dialog open
/// — the checkmark follows the active locale — so you can try several without
/// reopening. Tap outside or « Fermer » to dismiss: the button follows the new
/// language, while the barrier's screen-reader label is fixed when the dialog
/// opens (recette V1, A9).
class _LanguagePickerDialog extends StatelessWidget {
  const _LanguagePickerDialog();

  static const _codes = ['fr', 'en', 'es', 'de', 'it', 'ja', 'ko'];

  @override
  Widget build(BuildContext context) {
    // Reading context.locale makes this rebuild when setLocale fires, so the
    // checkmark moves without closing the dialog.
    final current = context.locale.languageCode;
    return SimpleDialog(
      title: Text('settings.language_label'.tr()),
      children: [
        for (final code in _codes)
          SimpleDialogOption(
            onPressed: () => context.setLocale(Locale(code)),
            child: Row(
              children: [
                Expanded(child: Text(Languages.autonym(code))),
                if (current == code) const Icon(Icons.check_rounded, size: 18),
              ],
            ),
          ),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(end: 16, top: 4),
            child: TextButton(
              key: const ValueKey(WidgetKeys.settingsLanguageClose),
              onPressed: () => Navigator.of(context).pop(),
              child: Text('common.close'.tr()),
            ),
          ),
        ),
      ],
    );
  }
}

String _subscriptionLabel(WidgetRef ref) {
  final isPremium = ref.watch(isPremiumProvider);
  if (!isPremium) return 'settings.subscription_limited'.tr();
  final type = ref.watch(currentUserProvider)?.subscriptionType;
  return type == SubscriptionType.student
      ? 'settings.subscription_student'.tr()
      : 'settings.subscription_premium_full'.tr();
}

// ── Section eyebrow ───────────────────────────────────────────────────────────

class _EyebrowSection extends StatelessWidget {
  const _EyebrowSection(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? AppColors.onDarkMuted : AppColors.muted;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(label, style: AppTextStyles.eyebrow.copyWith(color: muted)),
    );
  }
}

// ── Nav tile ──────────────────────────────────────────────────────────────────

class _NavTile extends StatelessWidget {
  const _NavTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.subtitle,
    this.destructive = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? subtitle;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = cs.brightness == Brightness.dark;
    final faint = isDark ? AppColors.onDarkFaint : AppColors.faint;
    final muted = isDark ? AppColors.onDarkMuted : AppColors.muted;
    final color = destructive ? AppColors.rose : cs.onSurface;
    final bg = destructive
        ? AppColors.rose.withValues(alpha: 0.08)
        : cs.outline.withValues(alpha: 0.3);

    return FrostedBox(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: subtitle != null
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: AppTextStyles.fig(
                          15,
                          FontWeight.w500,
                        ).copyWith(color: color),
                      ),
                      Text(
                        subtitle!,
                        style: AppTextStyles.caption.copyWith(color: muted),
                      ),
                    ],
                  )
                : Text(
                    label,
                    style: AppTextStyles.fig(
                      15,
                      FontWeight.w500,
                    ).copyWith(color: color),
                  ),
          ),
          if (!destructive)
            Icon(Icons.chevron_right_rounded, color: faint, size: 20),
        ],
      ),
    );
  }
}

// ── Audio setting row ─────────────────────────────────────────────────────────

/// Under the speech model row: installed or not, progress, failure (D3 of the
/// December 2026 acceptance test).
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
    final Widget line;
    if (status.phase != SpeechModelPhase.idle) {
      line = SpeechModelStatusLine(status: status);
    } else if (ref.watch(sttEngineModeProvider) == SttEngineMode.race) {
      line = SpeechModelStatusLine.text('speech_model.pending'.tr());
    } else {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 50, top: 8),
      child: line,
    );
  }
}

class _AudioSettingRow extends StatelessWidget {
  const _AudioSettingRow({
    required this.icon,
    required this.label,
    required this.options,
    required this.values,
    required this.current,
    required this.onSelect,
  });
  final IconData icon;
  final String label;
  final List<String> options;
  final List<double> values;
  final double current;
  final ValueChanged<double> onSelect;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = cs.brightness == Brightness.dark;
    final muted = isDark ? AppColors.onDarkMuted : AppColors.muted;

    final header = Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: cs.outline.withValues(alpha: 0.3),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: muted, size: 18),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            label,
            style: AppTextStyles.fig(
              15,
              FontWeight.w500,
            ).copyWith(color: cs.onSurface),
          ),
        ),
      ],
    );
    // The pills go under the label, and wrap when they do not fit one line:
    // never scaled down under a 48 dp touch target (V1-11).
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 50),
          child: Wrap(
            spacing: 6,
            children: [
              for (var i = 0; i < options.length; i++)
                _AudioPill(
                  label: options[i],
                  selected: (current - values[i]).abs() < 0.01,
                  onTap: () => onSelect(values[i]),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ListenTimeSlider extends StatelessWidget {
  const _ListenTimeSlider({required this.seconds, required this.onChanged});
  final int seconds;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = cs.brightness == Brightness.dark;
    final muted = isDark ? AppColors.onDarkMuted : AppColors.muted;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: cs.outline.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.timer_outlined, color: muted, size: 18),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                'settings.listen_time_label'.tr(),
                style: AppTextStyles.fig(
                  15,
                  FontWeight.w500,
                ).copyWith(color: cs.onSurface),
              ),
            ),
            Text(
              'settings.listen_time_value'.tr(namedArgs: {'n': '$seconds'}),
              key: const ValueKey('listen_time_value'),
              style: AppTextStyles.fig(15, FontWeight.w700).copyWith(
                // Small text: the darker teal of buttons in light, the brighter
                // one in dark, both over 4.5:1 (V1-11).
                color: Theme.of(context).brightness == Brightness.dark
                    ? AppColors.tealDark
                    : AppColors.tealButton,
              ),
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
          label: 'settings.listen_time_value'.tr(namedArgs: {'n': '$seconds'}),
          activeColor: AppColors.teal,
          onChanged: (v) => onChanged(v.round()),
        ),
      ],
    );
  }
}

class _AudioPill extends StatelessWidget {
  const _AudioPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = cs.brightness == Brightness.dark;
    final muted = isDark ? AppColors.onDarkMuted : AppColors.muted;

    // A button with its selected state for screen readers, reachable by
    // keyboard, in a 48 dp touch target; white text on the darker teal of
    // buttons, muted text otherwise (V1-11).
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        // The Ink fill is painted on this Material, over the card.
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: Center(
              widthFactor: 1,
              // Ink: the focus highlight shows over the fill.
              child: Ink(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: selected
                      ? AppColors.tealButton
                      : cs.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: selected ? AppColors.tealButton : cs.outline,
                  ),
                ),
                child: Text(
                  label,
                  style: AppTextStyles.fig(
                    12,
                    FontWeight.w600,
                  ).copyWith(color: selected ? Colors.white : muted),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Theme pill button ─────────────────────────────────────────────────────────

class _ThemePill extends StatelessWidget {
  const _ThemePill({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = cs.brightness == Brightness.dark;
    final faint = isDark ? AppColors.onDarkFaint : AppColors.faint;

    // The pills are icon-only: name them for screen readers (recette V1, A6).
    // A 34 dp pill in a 48 dp target the keyboard reaches (V1-11); the fill
    // is painted with Ink so the focus highlight shows over it.
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        // The Ink fill is painted on this Material, over the card.
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: SizedBox.square(
            dimension: 48,
            child: Center(
              child: Ink(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: selected ? AppColors.teal : cs.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: selected ? AppColors.teal : cs.outline,
                  ),
                ),
                child: Icon(
                  icon,
                  size: 16,
                  color: selected ? Colors.white : faint,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Small avatar ──────────────────────────────────────────────────────────────

class _SmallAvatar extends StatelessWidget {
  const _SmallAvatar({required this.name, this.url});
  final String name;
  final String? url;

  @override
  Widget build(BuildContext context) {
    final initial = name.isNotEmpty ? name[0].toUpperCase() : '?';
    return CircleAvatar(
      radius: 20,
      backgroundColor: AppColors.clay.withValues(alpha: 0.15),
      backgroundImage: url != null && url!.isNotEmpty
          ? NetworkImage(url!)
          : null,
      child: url == null || url!.isEmpty
          ? Text(
              initial,
              style: AppTextStyles.fig(
                16,
                FontWeight.w700,
              ).copyWith(color: AppColors.clayDeep),
            )
          : null,
    );
  }
}
