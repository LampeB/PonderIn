import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/presentation/providers/notifications/notification_provider.dart';
import 'package:ponderin/presentation/screens/notifications/notification_settings_screen.dart';
import 'package:ponderin/services/notifications/notification_service.dart';
import '../../helpers/pump_screen.dart';

/// Notification settings screen driving the REAL notifier (mocked prefs) with
/// a recording fake NotificationService — covers the screen wiring and the
/// notifier's persistence/scheduling paths in one go.

class _RecordingNotifService implements NotificationService {
  final calls = <String>[];
  bool grantPermission = true;

  @override
  Future<bool> requestPermissions() async {
    calls.add('requestPermissions');
    return grantPermission;
  }

  @override
  Future<void> scheduleDailyReminder({
    int hour = 9,
    int minute = 0,
    Locale? locale,
  }) async {
    calls.add('schedule:$hour:$minute');
  }

  bool exactAllowed = true;

  @override
  Future<bool> exactAlarmsAllowed() async => exactAllowed;

  @override
  Future<void> scheduleStreakWarning(int streakDays, {Locale? locale}) async =>
      calls.add('streak:$streakDays');

  bool testScheduled = true;

  @override
  Future<bool> scheduleTestNotification({Locale? locale}) async {
    calls.add('test');
    return testScheduled;
  }

  @override
  Future<void> cancelDailyReminder() async => calls.add('cancelDaily');
  @override
  Future<void> cancelStreakWarning() async => calls.add('cancelStreak');
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(initTestLocalization);

  late _RecordingNotifService svc;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    svc = _RecordingNotifService();
  });

  Future<void> pump(WidgetTester tester) => pumpScreen(
    tester,
    screen: const NotificationSettingsScreen(),
    overrides: [notificationServiceProvider.overrideWithValue(svc)],
  );

  ProviderContainer container(WidgetTester tester) => ProviderScope.containerOf(
    tester.element(find.byKey(const ValueKey(WidgetKeys.screenNotifications))),
  );

  testWidgets('renders with both toggles on by default and schedules 09:00', (
    tester,
  ) async {
    await pump(tester);

    expect(
      find.byKey(const ValueKey(WidgetKeys.screenNotifications)),
      findsOneWidget,
    );
    final s = container(tester).read(notificationSettingsProvider);
    expect(s.dailyReminderEnabled, isTrue);
    expect(s.streakWarningEnabled, isTrue);
    // The notifier's load applies the enabled reminder on build.
    expect(svc.calls, contains('schedule:9:0'));
  });

  testWidgets('turning the daily reminder off persists and cancels it', (
    tester,
  ) async {
    await pump(tester);

    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();

    expect(
      container(tester).read(notificationSettingsProvider).dailyReminderEnabled,
      isFalse,
    );
    expect(svc.calls, contains('cancelDaily'));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('notif_daily_enabled'), isFalse);
  });

  testWidgets('turning the streak warning off cancels the pending warning', (
    tester,
  ) async {
    await pump(tester);

    await tester.tap(find.byType(Switch).last);
    await tester.pumpAndSettle();

    expect(
      container(tester).read(notificationSettingsProvider).streakWarningEnabled,
      isFalse,
    );
    expect(svc.calls, contains('cancelStreak'));
  });

  testWidgets('picking a reminder time reschedules at the chosen time', (
    tester,
  ) async {
    await pump(tester);

    // Open the time tile (shows the current 09:00 label).
    await tester.tap(find.text('09:00'));
    await tester.pumpAndSettle();
    // Confirm the picker with its default value.
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(
      svc.calls.where((c) => c.startsWith('schedule:')).length,
      greaterThanOrEqualTo(2),
    ); // initial apply + reschedule
  });

  Future<void> tapTile(WidgetTester tester, String labelKey) async {
    final tile = find.text(labelKey.tr());
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    // The rings on the water outlast the message at the bottom.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  for (final granted in [true, false]) {
    testWidgets('the permission tile asks the OS and reports '
        '${granted ? 'a grant' : 'a refusal'}', (tester) async {
      svc.grantPermission = granted;
      await pump(tester);

      await tapTile(tester, 'notifications.permission_label');

      expect(svc.calls, contains('requestPermissions'));
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.text(
            (granted
                    ? 'notifications.permission_granted'
                    : 'notifications.permission_denied')
                .tr(),
          ),
        ),
        findsOneWidget,
      );
    });
  }

  // M11, fixed by V1-14: the test tile has its own one-off slot (timing in
  // unit/notifications/notification_schedule#the test notification takes its
  // own slot), so it never reschedules or cancels the daily reminder.
  for (final (dailyOn, scheduled) in [
    (true, true),
    (false, true),
    (true, false),
  ]) {
    testWidgets('the test tile leaves the daily reminder alone and reports '
        '${scheduled ? 'the test' : 'a refused exact alarm'} '
        '(daily reminder ${dailyOn ? 'on' : 'off'})', (tester) async {
      SharedPreferences.setMockInitialValues({'notif_daily_enabled': dailyOn});
      svc.testScheduled = scheduled;
      await pump(tester);
      svc.calls.clear();

      await tapTile(tester, 'notifications.test_label');

      expect(svc.calls, ['test']);
      expect(
        container(tester).read(notificationSettingsProvider),
        isA<StudyNotifSettings>()
            .having((s) => s.dailyReminderEnabled, 'daily', dailyOn)
            .having((s) => s.reminderHour, 'hour', 9)
            .having((s) => s.reminderMinute, 'minute', 0),
      );
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.text(
            (scheduled
                    ? 'notifications.test_scheduled'
                    : 'notifications.test_failed')
                .tr(),
          ),
        ),
        findsOneWidget,
      );
    });
  }

  // V1-14, REM-18: without exact alarms the reminders are approximate, and the
  // screen says so for as long as it is true.
  group('approximate reminders notice', () {
    Finder notice() => find.text('notifications.approximate_label'.tr());

    /// The app goes to the background, the learner allows or refuses exact
    /// alarms in the system settings, then comes back.
    Future<void> visitSystemSettings(
      WidgetTester tester, {
      required bool allow,
    }) async {
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      svc.exactAllowed = allow;
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
    }

    testWidgets('is shown when Android refuses exact alarms', (tester) async {
      svc.exactAllowed = false;
      await pump(tester);

      expect(notice(), findsOneWidget);
      expect(
        find.text('notifications.approximate_subtitle'.tr()),
        findsOneWidget,
      );
    });

    testWidgets('is absent when exact alarms are allowed', (tester) async {
      await pump(tester);

      expect(notice(), findsNothing);
    });

    for (final (daily, streak) in [(true, false), (false, true)]) {
      testWidgets('stays with one reminder on (daily: $daily)', (tester) async {
        SharedPreferences.setMockInitialValues({
          'notif_daily_enabled': daily,
          'notif_streak_enabled': streak,
        });
        svc.exactAllowed = false;
        await pump(tester);

        expect(notice(), findsOneWidget);
      });
    }

    testWidgets('is absent when both reminders are off', (tester) async {
      SharedPreferences.setMockInitialValues({
        'notif_daily_enabled': false,
        'notif_streak_enabled': false,
      });
      svc.exactAllowed = false;
      await pump(tester);

      expect(notice(), findsNothing);
    });

    testWidgets('its tap asks for the permission; once allowed, it goes away '
        'and the reminder is scheduled again', (tester) async {
      svc.exactAllowed = false;
      await pump(tester);
      svc.calls.clear();

      svc.exactAllowed = true;
      await tapTile(tester, 'notifications.approximate_label');

      expect(svc.calls, ['requestPermissions', 'schedule:9:0']);
      expect(notice(), findsNothing);
    });

    testWidgets('still refused after the tap, it stays and nothing is '
        'scheduled again', (tester) async {
      svc
        ..exactAllowed = false
        ..grantPermission = false;
      await pump(tester);
      svc.calls.clear();

      await tapTile(tester, 'notifications.approximate_label');

      expect(svc.calls, ['requestPermissions']);
      expect(notice(), findsOneWidget);
    });

    testWidgets('allowed in the system settings, it goes away on return', (
      tester,
    ) async {
      svc.exactAllowed = false;
      await pump(tester);
      svc.calls.clear();

      await visitSystemSettings(tester, allow: true);

      expect(notice(), findsNothing);
      expect(svc.calls, ['schedule:9:0']);
    });

    for (final (from, to, calls) in [
      (false, true, ['schedule:9:0']),
      (true, false, ['schedule:9:0']),
      (true, true, <String>[]),
      (false, false, <String>[]),
    ]) {
      testWidgets('back on another screen, the reminder is scheduled again '
          'only if the answer changed ($from, then $to)', (tester) async {
        svc.exactAllowed = from;
        await pumpScreen(
          tester,
          // Any other screen: the app keeps the notifier alive from start-up.
          screen: Consumer(
            builder: (_, ref, _) {
              ref.watch(notificationSettingsProvider);
              return const SizedBox();
            },
          ),
          overrides: [notificationServiceProvider.overrideWithValue(svc)],
        );
        svc.calls.clear();

        await visitSystemSettings(tester, allow: to);

        expect(svc.calls, calls);
      });
    }
  });
}
