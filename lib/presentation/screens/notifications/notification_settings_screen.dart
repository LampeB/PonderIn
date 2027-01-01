import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/widget_keys.dart';
import '../../providers/notifications/notification_provider.dart';
import '../../widgets/pond_card.dart';
import '../../widgets/pond_dialog.dart';
import '../../widgets/pond_settings.dart';

/// Reminders, opened from Me: the daily one and its time, the one that protects
/// the streak, what is received, and the permission of the phone.
class NotificationSettingsScreen extends ConsumerWidget {
  const NotificationSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(notificationSettingsProvider);
    final notifier = ref.read(notificationSettingsProvider.notifier);
    final approximate =
        ref.watch(exactAlarmsAllowedProvider).valueOrNull == false &&
        (settings.dailyReminderEnabled || settings.streakWarningEnabled);

    return PondSubpage(
      screenKey: WidgetKeys.screenNotifications,
      title: 'notifications.title'.tr(),
      slivers: [
        SliverToBoxAdapter(
          child: PondCard(
            child: Column(
              children: [
                PondSwitchRow(
                  key: const ValueKey(WidgetKeys.reminderDaily),
                  label: 'notifications.daily_reminder_label'.tr(),
                  value: settings.dailyReminderEnabled,
                  onChanged: (on) => notifier.setDailyReminder(enabled: on),
                ),
                if (settings.dailyReminderEnabled)
                  PondSettingRow(
                    label: 'notifications.reminder_time_label'.tr(),
                    value: settings.reminderTimeLabel,
                    onTap: () => _pickTime(context, ref, settings),
                  ),
              ],
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
        SliverToBoxAdapter(
          child: PondCard(
            child: PondSwitchRow(
              key: const ValueKey(WidgetKeys.reminderStreak),
              label: 'notifications.streak_warning_label'.tr(),
              detail: 'notifications.streak_warning_subtitle'.tr(),
              value: settings.streakWarningEnabled,
              onChanged: notifier.setStreakWarning,
            ),
          ),
        ),
        if (settings.dailyReminderEnabled) ...[
          const SliverToBoxAdapter(child: SizedBox(height: 16)),
          const SliverToBoxAdapter(child: _Preview()),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
        SliverToBoxAdapter(
          child: PondCard(
            child: Column(
              children: [
                if (approximate)
                  PondSettingRow(
                    label: 'notifications.approximate_label'.tr(),
                    detail: 'notifications.approximate_subtitle'.tr(),
                    onTap: () => _askPermission(context, ref),
                  ),
                PondSettingRow(
                  label: 'notifications.permission_label'.tr(),
                  detail: 'notifications.permission_subtitle'.tr(),
                  onTap: () => _askPermission(context, ref),
                ),
                PondSettingRow(
                  label: 'notifications.test_label'.tr(),
                  detail: 'notifications.test_subtitle'.tr(),
                  onTap: () => _sendTest(context, ref),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  static void _say(BuildContext context, String key) =>
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(key.tr()), behavior: SnackBarBehavior.floating),
      );

  Future<void> _sendTest(BuildContext context, WidgetRef ref) async {
    final scheduled = await ref
        .read(notificationServiceProvider)
        .scheduleTestNotification(locale: EasyLocalization.of(context)?.locale);
    if (!context.mounted) return;
    _say(
      context,
      scheduled ? 'notifications.test_scheduled' : 'notifications.test_failed',
    );
  }

  Future<void> _askPermission(BuildContext context, WidgetRef ref) async {
    final granted = await ref
        .read(notificationServiceProvider)
        .requestPermissions();
    if (!context.mounted) return;
    ref.invalidate(exactAlarmsAllowedProvider);
    _say(
      context,
      granted
          ? 'notifications.permission_granted'
          : 'notifications.permission_denied',
    );
  }

  Future<void> _pickTime(
    BuildContext context,
    WidgetRef ref,
    StudyNotifSettings settings,
  ) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: settings.reminderHour,
        minute: settings.reminderMinute,
      ),
      helpText: 'notifications.time_picker_help'.tr(),
      builder: (context, picker) =>
          Theme(data: pondPaperTheme(context), child: picker!),
    );
    if (picked == null) return;
    await ref
        .read(notificationSettingsProvider.notifier)
        .setDailyReminder(
          enabled: true,
          hour: picked.hour,
          minute: picked.minute,
        );
  }
}

/// The daily reminder as the phone will show it: the very texts it sends.
class _Preview extends StatelessWidget {
  const _Preview();

  @override
  Widget build(BuildContext context) => PondCard(
    key: const ValueKey(WidgetKeys.reminderPreview),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PondLabel('notifications.preview'.tr()),
        const SizedBox(height: 8),
        Text(
          'notifications.daily_title'.tr(),
          style: PondText.button.copyWith(color: PondPalette.ink),
        ),
        Text(
          'notifications.daily_body'.tr(),
          style: PondText.caption.copyWith(color: PondPalette.inkSecondary),
        ),
      ],
    ),
  );
}
