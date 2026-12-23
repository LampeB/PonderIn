// Layer E — Reminders on a real Android system, with no account and no
// network: the notification arrives at its time and opens the app, and it
// survives a phone restart. Run by tool/e2e/run_offline.sh, which clears the
// app data, grants the permissions and restarts the emulator between the two
// restart tests.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/main.dart' as app;
import 'package:ponderin/presentation/providers/notifications/notification_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Written by the test before the restart, read by the one after it.
const _armedForKey = 'e2e_restart_reminder_at';

/// Named here: run_offline.sh does not go through `patrol test`, which sets it.
const _appId = 'com.lampeb.ponderin.debug';

final _home = find.byKey(const ValueKey(WidgetKeys.screenHome));

void main() {
  // REM-15, REM-16.
  patrolTest(
    'the daily reminder is shown at its time and a tap on it opens the app',
    timeout: const Timeout(Duration(minutes: 5)),
    ($) async {
      await _openApp($);
      final at = await _armReminder($, minutesAhead: 1);
      await $.platform.mobile.pressHome();
      await _waitFor(() => !_appIsOnScreen, 'the app to leave the screen');

      await $.platform.mobile.openNotifications();
      final title = await _reminderTitle();
      await _waitForReminder($, title, at);
      expect(_appIsOnScreen, isFalse);

      await $.platform.mobile.tap(Selector(text: title));
      await _waitFor(() => _appIsOnScreen, 'the tap to open the app');
      await $(_home).waitUntilVisible();
    },
  );

  patrolTest(
    'before a phone restart the daily reminder is armed',
    timeout: const Timeout(Duration(minutes: 3)),
    ($) async {
      await _openApp($);
      // Late enough for the restart to end first: the test after it must see
      // the reminder arrive at its time, not a late one.
      final at = await _armReminder($, minutesAhead: 4);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_armedForKey, at.millisecondsSinceEpoch);
      final pending = await FlutterLocalNotificationsPlugin()
          .pendingNotificationRequests();
      expect(pending.map((r) => r.title), [await _reminderTitle()]);

      // The plugin saves the reminder on disk a moment later, and the end of a
      // test kills the app: leave it first, as a learner does. Android writes
      // what is pending before the app counts as stopped.
      await $.platform.mobile.pressHome();
      await _waitFor(
        () =>
            WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused,
        'the app to stop',
      );
      // Back on screen: the end of a test needs a frame.
      await $.platform.mobile.openApp(appId: _appId);
      await _waitFor(() => _appIsOnScreen, 'the app to come back');
    },
  );

  // REM-14. PonderIn itself never starts here (no app.main()): it would arm
  // the reminder again and hide a reminder lost by the restart.
  patrolTest(
    'after a phone restart the daily reminder is still shown at its time',
    timeout: const Timeout(Duration(minutes: 9)),
    ($) async {
      final prefs = await SharedPreferences.getInstance();
      final at = DateTime.fromMillisecondsSinceEpoch(
        prefs.getInt(_armedForKey)!,
      );
      final title = await _reminderTitle();
      await $.platform.mobile.openNotifications();
      await _waitForReminder($, title, at);
    },
  );
}

bool get _appIsOnScreen =>
    WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

Future<void> _openApp(PatrolIntegrationTester $) async {
  unawaited(app.main());
  await $(_home).waitUntilVisible(timeout: const Duration(minutes: 2));
}

/// Moves the daily reminder to a whole minute, more than [minutesAhead]
/// minutes from now, as the Notifications screen does.
Future<DateTime> _armReminder(
  PatrolIntegrationTester $, {
  required int minutesAhead,
}) async {
  final now = DateTime.now();
  final at = DateTime(
    now.year,
    now.month,
    now.day,
    now.hour,
    now.minute + minutesAhead + 1,
  );
  await ProviderScope.containerOf($.tester.element(_home))
      .read(notificationSettingsProvider.notifier)
      .setDailyReminder(enabled: true, hour: at.hour, minute: at.minute);
  return at;
}

/// The title of the daily reminder in French, the language of the run.
Future<String> _reminderTitle() async {
  final strings =
      jsonDecode(await rootBundle.loadString('assets/translations/fr.json'))
          as Map<String, dynamic>;
  return strings['notifications.daily_title'] as String;
}

Future<bool> _isOnScreen(PatrolIntegrationTester $, String text) async {
  final views = await $.platform.android.getNativeViews(
    AndroidSelector(text: text),
  );
  return views.roots.isNotEmpty;
}

/// Checks in the open notification shade that the reminder is absent before
/// [at] and shown within the minute after it. Polls: one Patrol call may not
/// wait longer than its connection, one minute.
Future<void> _waitForReminder(
  PatrolIntegrationTester $,
  String title,
  DateTime at,
) async {
  final early = await _isOnScreen($, title);
  expect(DateTime.now().isBefore(at), isTrue, reason: 'first look too late');
  expect(early, isFalse, reason: 'shown before its time');
  final deadline = at.add(const Duration(minutes: 1));
  while (!await _isOnScreen($, title)) {
    if (DateTime.now().isAfter(deadline)) {
      fail('No reminder in the notification shade one minute after $at.');
    }
    await Future<void>.delayed(const Duration(seconds: 1));
  }
  final shown = DateTime.now();
  expect(shown.isBefore(at), isFalse, reason: 'shown too early');
  expect(shown.isAfter(deadline), isFalse, reason: 'shown too late');
}

/// Polls without pumping: Flutter draws no frame while the app is hidden.
Future<void> _waitFor(bool Function() condition, String what) async {
  final deadline = DateTime.now().add(const Duration(seconds: 20));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) fail('Waited 20 s for $what.');
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
}
