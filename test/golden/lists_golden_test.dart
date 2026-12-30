// Layer G — Home, lists and words: the screens of a first launch, of the
// starter lists and of a list the learner makes, captured at three sizes in
// the light and the dark theme (features 3, 4, 5, 6, 7 and 8).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/widget_keys.dart';

import '../helpers/flow_app.dart';
import '../helpers/golden.dart';

void main() {
  group('a first launch shows Today, the preparation of a session and '
      'the starter lists', () {
    goldenJourney((camera) async {
      final tester = camera.tester;
      await camera.launch();
      await camera.shot(
        '03-home-first-launch',
        ready: find.text('Salutations & politesse'),
      );

      await tapFlow(tester, byFlowKey(WidgetKeys.todayOther));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenStartSession));
      await camera.shot(
        '04-prepare-first-session',
        ready: find.textContaining('Commencer · '),
      );
      await tapFlow(tester, byFlowKey(WidgetKeys.startSource));
      await camera.shot(
        '04-what-to-study',
        ready: find.text('Pas encore étudiées'),
        loadingBehind: true,
      );
      await tester.binding.handlePopRoute();
      await settleFlow(tester);
      await tester.binding.handlePopRoute();
      await settleFlow(tester);

      await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenLists));
      await camera.shot(
        '05-lists',
        ready: find.text('Salutations & politesse'),
      );

      // Import and export of every list (feature 7) start from this menu.
      await tapFlow(
        tester,
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byIcon(Icons.more_vert),
        ),
      );
      await pumpUntilFound(tester, find.text('Importer'));
      await camera.shot('07-lists-menu', ready: find.text('Importer'));
    });
  });

  group('a list made by the learner gets words and is prepared for '
      'a session', () {
    goldenJourney((camera) async {
      final tester = camera.tester;
      await camera.launch(resized: false);
      await openNewFlowList(tester, 'Au marché');
      camera.resize();
      await camera.shot(
        '05-new-list',
        ready: find.textContaining('Aucun mot pour'),
      );

      await tapFlow(tester, byFlowKey(WidgetKeys.listDetailAddWord));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.addWordFr));
      await tester.enterText(byFlowKey(WidgetKeys.addWordFr), 'pomme');
      await tester.enterText(byFlowKey(WidgetKeys.addWordKo), '사과');
      await camera.shot('06-add-word', ready: byFlowKey(WidgetKeys.addWordKo));
      await tapFlow(tester, byFlowKey(WidgetKeys.addWordConfirm));
      await pumpUntilFound(tester, find.text('사과', skipOffstage: false));
      await addFlowWord(tester, 'poire', '배');
      await camera.shot('06-list-words', ready: find.text('배'));

      await tapFlow(tester, byFlowKey(WidgetKeys.listDetailMenu));
      await camera.shot('07-list-menu', ready: find.text('Exporter'));
      await tapFlow(tester, byFlowKey(WidgetKeys.listDetailConfigure));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenStartSession));
      await camera.shot('08-prepare-session', ready: find.text('Au marché'));
    });
  });
}
