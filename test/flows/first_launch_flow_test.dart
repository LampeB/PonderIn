// Layer F — First launch: the learner picks their languages and starts, the
// bundled starter lists of that pair arrive without network, and a first
// flashcard session completes and is recorded, in each of the six V1 directions.
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/presentation/providers/profile/first_launch_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/flow_app.dart';

/// The language pairs that have lists.
Future<Set<(String, String)>> _pairs(AppDatabase db) async => {
  for (final list in await db.select(db.vocabularyListsTable).get())
    (list.langA, list.langB),
};

void main() {
  // OFF-01 and OFF-03.
  testWidgets('a first launch offline asks for the languages, then opens the '
      'alphabet with the French to Korean lists ready', (tester) async {
    final app = await launchFlowApp(
      tester,
      profileId: null,
      databaseFile: flowDatabaseFile(),
    );
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenFirstLaunch));
    expect(find.text('Français'), findsOneWidget);
    expect(find.text('한국어'), findsOneWidget);
    expect(find.text('first_launch.alphabet'.tr()), findsOneWidget);
    // Nothing is prepared for a pair that is not chosen yet.
    await settleFlow(tester);
    expect(await _pairs(app.db), isEmpty);

    await tapFlow(tester, byFlowKey(WidgetKeys.firstLaunchStart));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenPath));
    // The first letters are open and in view, not the first lesson.
    await pumpUntilFound(
      tester,
      byFlowKey(WidgetKeys.scriptPractice('basic-vowels')).hitTestable(),
    );
    expect(await _pairs(app.db), {('fr', 'ko')});
    expect(
      (await app.db.select(app.db.vocabularyListsTable).get()).map(
        (list) => list.name,
      ),
      contains('Salutations & politesse'),
    );

    // Only once: the next launches open Today.
    await relaunchFlowApp(tester, app);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    expect(find.text('FR → KO'), findsOneWidget);
    await closeFlowApp(tester);
  });

  testWidgets('a first launch left before the start asks again', (
    tester,
  ) async {
    final app = await launchFlowApp(
      tester,
      profileId: null,
      databaseFile: flowDatabaseFile(),
    );
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenFirstLaunch));
    await relaunchFlowApp(tester, app);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenFirstLaunch));
    await closeFlowApp(tester);
  });

  // An app updated from a version without that screen.
  testWidgets('a learner who already has their own list never sees the first '
      'launch screen', (tester) async {
    final app = await launchFlowApp(tester, databaseFile: flowDatabaseFile());
    await openNewFlowList(tester, 'Au marché');
    await tester.runAsync(
      () async => (await SharedPreferences.getInstance()).remove(
        FirstLaunchNotifier.doneKey,
      ),
    );
    await relaunchFlowApp(tester, app);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    await closeFlowApp(tester);
  });

  testWidgets('a learner who only practised the alphabet never sees the first '
      'launch screen', (tester) async {
    await launchFlowApp(
      tester,
      profileId: null,
      preferences: {'script.best.ko.vowels': 60},
    );
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    await closeFlowApp(tester);
  });

  // Every other pair, chosen on that screen: its lists and no others.
  for (final (langA, langB) in [
    ('en', 'ko'),
    ('ko', 'fr'),
    ('ko', 'en'),
    ('fr', 'en'),
    ('en', 'fr'),
  ]) {
    testWidgets('a first launch in $langA→$langB prepares the lists of that '
        'pair only', (tester) async {
      final app = await launchFlowApp(tester, profileId: null);
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenFirstLaunch));
      await tapFlow(tester, byFlowKey(WidgetKeys.firstLaunchPair));
      await tapFlow(tester, byFlowKey(WidgetKeys.homePair(langA, langB)));
      await tapFlow(tester, byFlowKey(WidgetKeys.firstLaunchStart));
      // Korean starts with its alphabet; the others have none to learn.
      await pumpUntilFound(
        tester,
        byFlowKey(
          langB == 'ko' ? WidgetKeys.screenPath : WidgetKeys.screenHome,
        ),
      );
      await settleFlow(tester);
      expect(await _pairs(app.db), {(langA, langB)});
      await closeFlowApp(tester);
    });
  }

  for (final (langA, langB) in [
    ('fr', 'ko'),
    ('en', 'ko'),
    ('ko', 'fr'),
    ('ko', 'en'),
    ('fr', 'en'),
    ('en', 'fr'),
  ]) {
    testWidgets('choosing $langA→$langB seeds its lists and runs a first '
        'session on them', (tester) async {
      final app = await launchFlowApp(tester);
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));

      await tapFlow(tester, byFlowKey(WidgetKeys.homePairPicker));
      await tapFlow(tester, byFlowKey(WidgetKeys.homePair(langA, langB)));
      final label = '${langA.toUpperCase()} → ${langB.toUpperCase()}';
      await pumpUntilFound(tester, find.text(label));

      final pairLists = await (app.db.select(
        app.db.vocabularyListsTable,
      )..where((t) => t.langA.equals(langA) & t.langB.equals(langB))).get();
      expect(pairLists, isNotEmpty, reason: 'starter lists for $label');

      // One tap on Today: its first list, with cards to turn.
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.todayStart));
      await tapFlow(tester, byFlowKey(WidgetKeys.todayStart));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));

      final cards = await answerFlashcards(tester);
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
      // The French interface's score: no-break space before "%".
      expect(find.text('100\u00a0%'), findsOneWidget);
      expect(find.text('$cards / $cards corrects'), findsOneWidget);

      final sessions = await app.db.select(app.db.quizSessionsTable).get();
      expect(sessions, hasLength(1));
      expect(sessions.single.userId, flowUserId);
      expect(sessions.single.cardCount, cards);
      expect(sessions.single.correctCount, cards);
      expect(
        pairLists.map((list) => list.id),
        contains(sessions.single.listId),
      );

      await tapFlow(tester, byFlowKey(WidgetKeys.summaryDone));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
      await closeFlowApp(tester);
    });
  }
}
