import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/languages.dart';
import '../../../core/number_format.dart';
import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/utils/stt_diagnostics.dart';
import '../../../core/widget_keys.dart';
import '../../providers/auth/auth_provider.dart';
import '../../providers/grammar/grammar_provider.dart';
import '../../providers/lists/vocabulary_provider.dart';
import '../../providers/notifications/notification_provider.dart';
import '../../providers/quiz/session_choices_provider.dart' show sessionCounts;
import '../../providers/quiz/streak_provider.dart';
import '../../providers/settings/default_pair_provider.dart';
import '../../providers/settings/pond_settings_provider.dart';
import '../../providers/settings/settings_provider.dart';
import '../../widgets/pair_sheet.dart';
import '../../widgets/pond_card.dart';
import '../../widgets/pond_dialog.dart';
import '../../widgets/pond_settings.dart';
import '../../widgets/pond_water.dart';
import '../../widgets/scroll_affordance.dart';

/// Me (docs/design/charte-etang.md): three figures of the pair on display, the
/// sessions, then the settings of learning and of display.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // V1 has no account: no name and no sign-out (OFF-12). They come back with
    // accounts (V2).
    final accounts = ref.watch(accountsEnabledProvider);
    final user = accounts ? ref.watch(currentUserProvider) : null;
    final pair = ref.watch(defaultPairProvider);
    final reminders = ref.watch(notificationSettingsProvider);
    final onWater = PondPalette.of(context).onWater;

    return PondWater(
      child: Scaffold(
        key: const ValueKey(WidgetKeys.screenProfile),
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: ScrollAffordance(
            hint: 'v3.scroll_hint'.tr(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Semantics(
                    header: true,
                    child: Text(
                      user?.displayName ?? user?.username ?? 'me.title'.tr(),
                      style: PondText.display.copyWith(color: onWater),
                    ),
                  ),
                ),
                if (user != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      '@${user.username}',
                      key: const Key('profile_username'),
                      style: PondText.body.copyWith(color: onWater),
                    ),
                  ),
                const SizedBox(height: 16),
                _Figures(pair: pair),
                const SizedBox(height: 16),
                PondQuietCard(
                  key: const ValueKey(WidgetKeys.profileTileSessions),
                  onTap: () => context.push('/sessions'),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'me.sessions'.tr(),
                          style: PondText.title.copyWith(color: onWater),
                        ),
                      ),
                      const SizedBox(width: 12),
                      const PondArrow(),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _Card(
                  label: 'me.section_learning'.tr(),
                  children: [
                    PondSettingRow(
                      key: const ValueKey(WidgetKeys.profilePair),
                      label: 'me.languages'.tr(),
                      value: pairName(pair),
                      onTap: () => showPairSheet(context, ref),
                    ),
                    PondSettingRow(
                      key: const ValueKey(WidgetKeys.profileTileNotifications),
                      label: 'me.reminders'.tr(),
                      value: reminders.dailyReminderEnabled
                          ? reminders.reminderTimeLabel
                          : 'me.reminder_off'.tr(),
                      onTap: () => context.push('/notifications'),
                    ),
                    PondSettingRow(
                      key: const ValueKey(WidgetKeys.profileStackSize),
                      label: 'me.stack_size'.tr(),
                      value: _cards(ref.watch(stackSizeProvider)),
                      onTap: () => _pickStackSize(context, ref),
                    ),
                    PondSettingRow(
                      key: const ValueKey(WidgetKeys.profileTileVoice),
                      label: 'me.voice'.tr(),
                      onTap: () => context.push('/voice'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _Card(
                  label: 'me.section_display'.tr(),
                  children: [
                    PondChipSetting<ThemeMode>(
                      label: 'settings.theme_label'.tr(),
                      choices: {
                        ThemeMode.light: 'settings.theme_light'.tr(),
                        ThemeMode.system: 'settings.theme_system'.tr(),
                        ThemeMode.dark: 'settings.theme_dark'.tr(),
                      },
                      selected: ref.watch(themeModeProvider),
                      onSelected: ref.read(themeModeProvider.notifier).set,
                    ),
                    PondSwitchRow(
                      key: const ValueKey(WidgetKeys.profileRipples),
                      label: 'me.ripples'.tr(),
                      value: ref.watch(ripplesProvider),
                      onChanged: ref.read(ripplesProvider.notifier).set,
                    ),
                    PondSettingRow(
                      key: const ValueKey(WidgetKeys.profileLanguage),
                      label: 'settings.language_label'.tr(),
                      // The same as context.locale in the app, without needing
                      // EasyLocalization above the screen in a test.
                      value: Languages.autonym(
                        Localizations.localeOf(context).languageCode,
                      ),
                      onTap: () => showPondDialog<void>(
                        context: context,
                        builder: (_) => const _LanguagePickerDialog(),
                      ),
                    ),
                  ],
                ),
                if (accounts) ...[
                  const SizedBox(height: 16),
                  PondCard(
                    child: PondSettingRow(
                      key: const ValueKey(WidgetKeys.profileSignOut),
                      label: 'profile.nav_signout'.tr(),
                      onTap: () => _confirmSignOut(context, ref),
                    ),
                  ),
                ],
                // STT diagnostics builds only.
                if (sttDiagnosticsEnabled) ...[
                  const SizedBox(height: 16),
                  PondCard(
                    child: PondSettingRow(
                      label: 'Laboratoire STT',
                      detail:
                          'Enregistre des mots pour mesurer la reconnaissance',
                      onTap: () => context.push('/stt-lab'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _cards(int count) =>
      'me.stack_size_value'.tr(namedArgs: {'count': '$count'});

  Future<void> _pickStackSize(BuildContext context, WidgetRef ref) async {
    final picked = await showPondSheet<int>(
      context,
      title: 'me.stack_size'.tr(),
      builder: (sheetContext) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final count in sessionCounts)
            PondChoice(
              key: ValueKey(WidgetKeys.stackSize(count)),
              label: _cards(count),
              selected: count == ref.read(stackSizeProvider),
              onTap: () => Navigator.pop(sheetContext, count),
            ),
        ],
      ),
    );
    if (picked != null) await ref.read(stackSizeProvider.notifier).set(picked);
  }

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await showPondDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('profile.signout_dialog_title'.tr()),
        content: Text('profile.signout_dialog_body'.tr()),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('common.cancel'.tr()),
          ),
          TextButton(
            key: const ValueKey(WidgetKeys.signOutConfirm),
            onPressed: () => Navigator.pop(context, true),
            child: Text('profile.signout_confirm'.tr()),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(authStateProvider.notifier).signOut();
    if (context.mounted) context.go('/welcome');
  }
}

/// A card of settings under its name.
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
        const SizedBox(height: 4),
        ...children,
      ],
    ),
  );
}

/// Words known, rules known and days in a row, then the longest run of days. A
/// figure that is not read is a dash, never a 0.
class _Figures extends ConsumerWidget {
  const _Figures({required this.pair});

  final (String, String) pair;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final words = ref.watch(knownWordsProvider(pair)).valueOrNull?.known;
    final rules = ref
        .watch(ruleStatusesProvider(pair.$2))
        .valueOrNull
        ?.where((rule) => rule.availability == RuleAvailability.mastered)
        .length;
    final streak = ref.watch(displayedStreakProvider);
    final best = ref.watch(bestStreakProvider).valueOrNull;

    final figures = [
      for (final (key, count) in [
        ('me.words_known', words),
        ('me.rules_known', rules),
        ('me.streak', streak),
      ])
        _Figure(
          key: ValueKey(WidgetKeys.profileFigure(key)),
          value: count == null ? '—' : formatCount(context, count),
          label: (count == 1 ? '${key}_one' : key).tr(),
        ),
    ];
    return PondCard(
      child: LayoutBuilder(
        builder: (context, constraints) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isTooNarrow(context, constraints.maxWidth, needed: 250))
              ...figures
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final figure in figures) Expanded(child: figure),
                ],
              ),
            const SizedBox(height: 8),
            Text(
              (best == 1 ? 'me.best_streak_one' : 'me.best_streak').tr(
                namedArgs: {
                  'count': best == null ? '—' : formatCount(context, best),
                },
              ),
              key: const ValueKey(WidgetKeys.profileBestStreak),
              textAlign: TextAlign.center,
              style: PondText.caption.copyWith(color: PondPalette.inkSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({super.key, required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Column(
      children: [
        Text(value, style: PondText.headline.copyWith(color: PondPalette.ink)),
        Text(
          label,
          textAlign: TextAlign.center,
          style: PondText.caption.copyWith(color: PondPalette.inkSecondary),
        ),
      ],
    ),
  );
}

/// The language of the app, each under its own name. A tap switches it at once
/// and keeps the dialog open, so that several can be tried: the mark follows.
/// The button that closes follows the new language, while the name of the
/// barrier for a screen reader is fixed when the dialog opens (recette V1, A9).
class _LanguagePickerDialog extends StatelessWidget {
  const _LanguagePickerDialog();

  static const _codes = ['fr', 'en', 'es', 'de', 'it', 'ja', 'ko'];

  @override
  Widget build(BuildContext context) {
    // Reading context.locale builds this again when the language changes.
    final current = context.locale.languageCode;
    return AlertDialog(
      title: Text('settings.language_label'.tr()),
      scrollable: true,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final code in _codes)
            PondChoice(
              label: Languages.autonym(code),
              selected: current == code,
              onTap: () => context.setLocale(Locale(code)),
            ),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey(WidgetKeys.settingsLanguageClose),
          onPressed: () => Navigator.of(context).pop(),
          child: Text('common.close'.tr()),
        ),
      ],
    );
  }
}
