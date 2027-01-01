// Layer F — Reminders: from Me, the learner moves the daily
// reminder to another time, then turns it off, and grants the permission;
// each choice reaches the OS scheduler and survives in the saved settings.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ponderin/core/widget_keys.dart';

import '../helpers/flow_app.dart';

/// A lesson of the French to Korean path.
const _ruleId = 'particules-sujet-objet-i-ga-eul-reul';

void main() {
  testWidgets('the daily reminder can be moved, turned off and allowed '
      'from Me', (tester) async {
    final app = await launchFlowApp(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    final reminders = app.reminders;
    // The default reminder is armed at start-up, at 09:00.
    expect(reminders.daily, isNotEmpty);
    expect(reminders.daily.last, (9, 0));

    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('profile')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenProfile));
    await tapFlow(tester, byFlowKey(WidgetKeys.profileTileNotifications));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenNotifications));
    expect(find.text('09:00'), findsOneWidget);

    // Move it to 07:45 with the time picker's keyboard entry.
    await tapFlow(tester, find.text('Heure'));
    await tapFlow(tester, find.byIcon(Icons.keyboard_outlined));
    final fields = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.first, '07');
    await tester.enterText(fields.last, '45');
    await tapFlow(tester, find.text('OK'));
    expect(find.text('07:45'), findsOneWidget);
    expect(reminders.daily.last, (7, 45));

    // Turn it off: the scheduled reminder is cancelled.
    final cancelled = reminders.cancelledDaily;
    // The list scrolled down to the time tile: scroll back to the switch.
    await tester.scrollUntilVisible(
      flowDailyReminderSwitch(),
      -200,
      scrollable: find
          .descendant(
            of: byFlowKey(WidgetKeys.screenNotifications),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tapFlow(tester, flowDailyReminderSwitch());
    expect(reminders.cancelledDaily, greaterThan(cancelled));
    expect(find.text('Heure'), findsNothing);

    // Ask the OS for the permission.
    await tapFlow(tester, find.text('Autoriser les notifications'));
    expect(reminders.permissionRequests, 1);
    expect(find.text('Notifications activées !'), findsOneWidget);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('notif_daily_enabled'), isFalse);
    // The streak warning was never touched, so it was never written.
    expect(prefs.getBool('notif_streak_enabled'), isNull);
    expect(prefs.getInt('notif_hour'), 7);
    expect(prefs.getInt('notif_minute'), 45);
    await closeFlowApp(tester);
  });

  // REM-05: a reminder turned off stays off when the app is opened again.
  testWidgets('a reminder turned off stays off after a relaunch', (
    tester,
  ) async {
    var app = await launchFlowApp(tester, databaseFile: flowDatabaseFile());
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    expect(app.reminders.daily, isNotEmpty);
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('profile')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenProfile));
    await tapFlow(tester, byFlowKey(WidgetKeys.profileTileNotifications));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenNotifications));
    await tapFlow(tester, flowDailyReminderSwitch());
    expect(find.text('Heure'), findsNothing);

    app = await relaunchFlowApp(tester, app);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    // Opened again: nothing is scheduled, the reminder is cleared instead.
    expect(app.reminders.daily, isEmpty);
    expect(app.reminders.cancelledDaily, greaterThan(0));
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('profile')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenProfile));
    await tapFlow(tester, byFlowKey(WidgetKeys.profileTileNotifications));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenNotifications));
    expect(tester.widget<Switch>(flowDailyReminderSwitch()).value, isFalse);
    expect(find.text('Heure'), findsNothing);
    await closeFlowApp(tester);
  });

  // REM-21: the learner still has to choose their languages.
  testWidgets('a reminder touched on the first launch screen leaves it open', (
    tester,
  ) async {
    final app = await launchFlowApp(tester, profileId: null);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenFirstLaunch));
    app.reminders.taps.add(1);
    await settleFlow(tester);
    expect(byFlowKey(WidgetKeys.screenFirstLaunch), findsOneWidget);
    await closeFlowApp(tester);
  });

  // REM-21: from any screen, but never out of a session, a dive, an exercise of
  // Level 0 or a lesson, which would start again from the beginning.
  testWidgets('a reminder touched in the open app shows Today, unless a '
      'session, a dive, a hangul exercise, a lesson or a dialog is on', (
    tester,
  ) async {
    final app = await launchFlowApp(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    for (var tap = 1; tap <= 2; tap++) {
      await tapFlow(tester, byFlowKey(WidgetKeys.navTab('profile')));
      await tapFlow(tester, byFlowKey(WidgetKeys.profileTileNotifications));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenNotifications));
      app.reminders.taps.add(tap);
      await settleFlow(tester);
      expect(byFlowKey(WidgetKeys.screenHome), findsOneWidget);
      expect(byFlowKey(WidgetKeys.screenNotifications), findsNothing);
    }

    // A dialog stays, with what is typed in it.
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
    await tapFlow(tester, byFlowKey(WidgetKeys.listsFab));
    app.reminders.taps.add(6);
    await settleFlow(tester);
    expect(byFlowKey(WidgetKeys.listNameField), findsOneWidget);
    expect(byFlowKey(WidgetKeys.screenLists), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settleFlow(tester);

    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('path')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenPath));
    await tapFlow(tester, byFlowKey(WidgetKeys.pathPad('basic-vowels')));
    await tapFlow(tester, byFlowKey(WidgetKeys.scriptPractice('basic-vowels')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenScriptPractice));
    app.reminders.taps.add(3);
    await settleFlow(tester);
    expect(byFlowKey(WidgetKeys.screenScriptPractice), findsOneWidget);
    GoRouter.of(
      tester.element(byFlowKey(WidgetKeys.screenScriptPractice)),
    ).go('/grammar/$_ruleId');
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenGrammarLesson));
    app.reminders.taps.add(4);
    await settleFlow(tester);
    expect(byFlowKey(WidgetKeys.screenGrammarLesson), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settleFlow(tester);

    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
    await scrollListsTo(tester, find.text('Salutations & politesse'));
    await tapFlow(tester, find.text('Salutations & politesse'));
    await tapFlow(tester, byFlowKey(WidgetKeys.listStudy));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));
    app.reminders.taps.add(5);
    await settleFlow(tester);
    expect(byFlowKey(WidgetKeys.cartesCard), findsOneWidget);

    await answerFlashcards(tester, miss: (shown) => shown == 0);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
    await tapFlow(tester, byFlowKey(WidgetKeys.summaryDive));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenDive));
    app.reminders.taps.add(7);
    await settleFlow(tester);
    expect(byFlowKey(WidgetKeys.screenDive), findsOneWidget);
    await closeFlowApp(tester);
  });
}
