// Layer G — Profile, settings, reminders and the app language: the screens
// reached from the profile tab, captured at three sizes in the light and the
// dark theme (features 19, 20 and 21).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/widget_keys.dart';

import '../helpers/flow_app.dart';
import '../helpers/golden.dart';

void main() {
  group('the profile opens the reminders, the settings and the app '
      'language', () {
    goldenJourney((camera) async {
      final tester = camera.tester;
      await camera.launch();
      await tapFlow(tester, byFlowKey(WidgetKeys.navTab('profile')));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenProfile));
      await camera.shot('20-profile', ready: find.text('Meilleure série'));

      await tapFlow(tester, byFlowKey(WidgetKeys.profileTileNotifications));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenNotifications));
      await camera.shot('19-reminders', ready: find.text("Rappel d'étude"));
      await tester.binding.handlePopRoute();
      await settleFlow(tester);

      await tapFlow(tester, byFlowKey(WidgetKeys.profileTileSettings));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenSettings));
      await camera.shot('20-settings', ready: find.text('Paramètres'));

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
      await pumpUntilFound(tester, find.text('English'));
      await camera.shot('21-app-language', ready: find.text('English'));
      await tapFlow(tester, find.text('English'));
      await tester.tapAt(const Offset(8, 8));
      await settleFlow(tester);
      await tapFlow(tester, byFlowKey(WidgetKeys.navTab('home')));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
      await camera.shot(
        '21-home-in-english',
        ready: find.text('Salutations & politesse'),
      );
    });
  });
}
