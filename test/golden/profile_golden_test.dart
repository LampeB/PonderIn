// Layer G — Me, the voice settings, the reminders and the app language: the
// screens of the Me tab, captured at three sizes in the light and the
// dark theme (features 19, 20 and 21).
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/widget_keys.dart';

import '../helpers/flow_app.dart';
import '../helpers/golden.dart';

void main() {
  group('Me opens the reminders, the voice settings and the app '
      'language', () {
    goldenJourney((camera) async {
      final tester = camera.tester;
      await camera.launch();
      await tapFlow(tester, byFlowKey(WidgetKeys.navTab('profile')));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenProfile));
      await camera.shot('20-me', ready: find.text('Vaguelettes'));

      await tapFlow(tester, byFlowKey(WidgetKeys.profileTileNotifications));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenNotifications));
      await camera.shot('19-reminders', ready: find.text('Rappel du jour'));
      await tester.binding.handlePopRoute();
      await settleFlow(tester);

      await tapFlow(tester, byFlowKey(WidgetKeys.profileTileVoice));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenVoice));
      await camera.shot('20-voice', ready: find.text('Vitesse de lecture'));
      await tester.binding.handlePopRoute();
      await settleFlow(tester);

      await tapFlow(tester, byFlowKey(WidgetKeys.profileLanguage));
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
