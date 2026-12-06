// Layer F — Reminders: from the profile, the learner moves the daily
// reminder to another time, then turns it off, and grants the permission;
// each choice reaches the OS scheduler and survives in the saved settings.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vocab_kr/core/widget_keys.dart';

import '../helpers/flow_app.dart';

void main() {
  testWidgets('the daily reminder can be moved, turned off and allowed '
      'from the profile', (tester) async {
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
    await tapFlow(tester, find.text('Heure du rappel'));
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
      find.text("Rappel d'étude"),
      -200,
      scrollable: find
          .descendant(
            of: byFlowKey(WidgetKeys.screenNotifications),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    final dailySwitch = find.descendant(
      of: find.ancestor(
        of: find.text("Rappel d'étude"),
        matching: find.byWidgetPredicate(
          (widget) => widget.runtimeType.toString() == '_SwitchTile',
        ),
      ),
      matching: find.byType(Switch),
    );
    await tapFlow(tester, dailySwitch);
    expect(reminders.cancelledDaily, greaterThan(cancelled));
    expect(find.text('Heure du rappel'), findsNothing);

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
    await tapFlow(tester, _dailySwitch());
    expect(find.text('Heure du rappel'), findsNothing);

    app = await relaunchFlowApp(tester, app);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    // Opened again: nothing is scheduled, the reminder is cleared instead.
    expect(app.reminders.daily, isEmpty);
    expect(app.reminders.cancelledDaily, greaterThan(0));
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('profile')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenProfile));
    await tapFlow(tester, byFlowKey(WidgetKeys.profileTileNotifications));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenNotifications));
    expect(tester.widget<Switch>(_dailySwitch()).value, isFalse);
    expect(find.text('Heure du rappel'), findsNothing);
    await closeFlowApp(tester);
  });
}

Finder _dailySwitch() => find.descendant(
  of: find.ancestor(
    of: find.text("Rappel d'étude"),
    matching: find.byWidgetPredicate(
      (widget) => widget.runtimeType.toString() == '_SwitchTile',
    ),
  ),
  matching: find.byType(Switch),
);
