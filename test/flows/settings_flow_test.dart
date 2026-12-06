// Layer F — Settings: from the profile, the learner switches the whole app
// to the dark theme and to English, and both choices apply at once, the
// daily reminder included (its texts follow the interface language).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_kr/core/widget_keys.dart';

import '../helpers/flow_app.dart';

ThemeMode _appThemeMode(WidgetTester tester) =>
    tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode!;

void main() {
  testWidgets('the dark theme and the English language apply to the whole '
      'app from the settings', (tester) async {
    final app = await launchFlowApp(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    expect(app.reminders.dailyLanguages.last, 'fr');

    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('profile')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenProfile));
    await tapFlow(tester, byFlowKey(WidgetKeys.profileTileSettings));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenSettings));

    expect(_appThemeMode(tester), isNot(ThemeMode.dark));
    await tapFlow(tester, find.byIcon(Icons.dark_mode_outlined));
    expect(_appThemeMode(tester), ThemeMode.dark);
    await tapFlow(tester, find.byIcon(Icons.light_mode_outlined));
    expect(_appThemeMode(tester), ThemeMode.light);
    await tapFlow(tester, find.byIcon(Icons.brightness_auto_outlined));
    expect(_appThemeMode(tester), ThemeMode.system);

    await tester.scrollUntilVisible(
      find.text("Langue de l'application"),
      300,
      scrollable: find
          .descendant(
            of: byFlowKey(WidgetKeys.screenSettings),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tapFlow(tester, find.text("Langue de l'application"));
    await tapFlow(tester, find.text('English'));
    // The picker stays open so another language can be tried: close it.
    await tester.tapAt(const Offset(8, 8));
    await settleFlow(tester);
    expect(find.text('App language'), findsOneWidget);
    expect(find.text("Langue de l'application"), findsNothing);
    // REM-13: the daily reminder is scheduled again, in English.
    expect(app.reminders.dailyLanguages.last, 'en');
    await closeFlowApp(tester);
  });
}
