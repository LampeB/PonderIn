// Layer F — First launch: the bundled starter lists arrive without network,
// the learner picks one of the six V1 directions, and a first flashcard
// session on that direction completes and is recorded.
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_kr/core/widget_keys.dart';

import '../helpers/flow_app.dart';

/// Answers every flashcard with "Je savais" until the summary shows.
Future<int> _knowEveryCard(WidgetTester tester) async {
  var cards = 0;
  while (byFlowKey(WidgetKeys.cartesCard).evaluate().isNotEmpty) {
    expect(cards, lessThan(30), reason: 'the session never ended');
    await tester.tap(byFlowKey(WidgetKeys.cartesCard));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(byFlowKey(WidgetKeys.gradeKnew));
    await settleFlow(tester, rounds: 4);
    cards++;
  }
  return cards;
}

void main() {
  testWidgets('first launch lands on the French to Korean path with its '
      'starter lists, offline', (tester) async {
    final app = await launchFlowApp(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));

    expect(find.text('FR → KO'), findsOneWidget);
    final lists = await app.db.select(app.db.vocabularyListsTable).get();
    expect(lists, isNotEmpty);
    expect(
      lists.map((list) => (list.ownerId, list.langA, list.langB)).toSet(),
      {(flowUserId, 'fr', 'ko')},
    );
    expect(lists.map((list) => list.name), contains('Salutations & politesse'));
    expect(find.text('${lists.length}'), findsWidgets);
    await closeFlowApp(tester);
  });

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

      await tapFlow(tester, byFlowKey(WidgetKeys.homeDailyPath));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenDailyPath));
      await tapFlow(tester, byFlowKey(WidgetKeys.dailyPathPractice));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
      await tapFlow(tester, find.text('Pratique libre'));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));

      final cards = await _knowEveryCard(tester);
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
      expect(find.text('100 %'), findsOneWidget);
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
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
      await closeFlowApp(tester);
    });
  }
}
