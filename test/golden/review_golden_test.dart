// Layer G — Spaced review and relaunch: a starter list is studied; once its
// cards fall due, the home
// screen counts them and the daily path offers a mode; the app opened again
// keeps them. Captured at three sizes in the light and the dark theme
// (features 1, 2, 14 and 22).
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';

import '../helpers/flow_app.dart';
import '../helpers/golden.dart';

void main() {
  group('cards due are counted on the home screen, offered in a '
      'mode, and still there after a relaunch', () {
    goldenJourney((camera) async {
      final tester = camera.tester;
      var app = await camera.launch(databaseFile: flowDatabaseFile());
      await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
      await tapFlow(tester, find.text('Salutations & politesse'));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
      // The starter content in French and Hangul, as it ships with the app.
      await camera.shot(
        '22-starter-list',
        ready: find.text('Salutations & politesse'),
      );
      await tapFlow(tester, find.text('Pratique libre'));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));
      await answerFlashcards(tester);
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
      await tapFlow(tester, byFlowKey(WidgetKeys.summaryDone));

      // As if a day had passed: every card studied is due.
      final yesterday = DateTime.now().subtract(const Duration(days: 1));
      await whileFlowSettles(
        tester,
        app.db
            .update(app.db.variantProgressTable)
            .write(VariantProgressTableCompanion(nextReview: Value(yesterday))),
      );
      await tapFlow(tester, byFlowKey(WidgetKeys.navTab('home')));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
      await camera.shot(
        '14-home-cards-due',
        ready: find.textContaining('10 cartes'),
      );

      await tapFlow(tester, byFlowKey(WidgetKeys.homeDailyPath));
      await pumpUntilFound(tester, find.text('Choisir le mode'));
      await tapFlow(tester, find.text('Choisir le mode'));
      await pumpUntilFound(tester, find.text('Comment veux-tu réviser ?'));
      await camera.shot(
        '14-review-modes',
        ready: find.text('Comment veux-tu réviser ?'),
        loadingBehind: true,
      );

      app = await camera.relaunch(app);
      await camera.shot(
        '02-home-after-relaunch',
        ready: find.textContaining('10 cartes'),
      );
    });
  });
}
