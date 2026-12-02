// Layer F — Quiz to history: a learner opens a list from the Vocabulary tab,
// finishes a flashcard session with mistakes, reads the result, and finds the
// session and its score in the Progress history.
import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_kr/core/widget_keys.dart';

import '../helpers/flow_app.dart';

void main() {
  testWidgets('a session with mistakes shows its score, then appears in '
      'the progress history', (tester) async {
    final app = await launchFlowApp(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));

    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenLists));
    await tapFlow(tester, find.text('Salutations & politesse'));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
    await tapFlow(tester, find.text('Pratique libre'));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));

    var shown = 0;
    var missed = 0;
    while (byFlowKey(WidgetKeys.cartesCard).evaluate().isNotEmpty) {
      expect(shown, lessThan(40), reason: 'the session never ended');
      await tester.tap(byFlowKey(WidgetKeys.cartesCard));
      await tester.pump(const Duration(milliseconds: 600));
      // The first two cards are missed, every other one is known.
      final miss = shown < 2;
      await tester.tap(
        byFlowKey(miss ? WidgetKeys.gradeAgain : WidgetKeys.gradeKnew),
      );
      if (miss) missed++;
      await settleFlow(tester, rounds: 4);
      shown++;
    }

    await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
    final sessions = await app.db.select(app.db.quizSessionsTable).get();
    expect(sessions, hasLength(1));
    final session = sessions.single;
    expect(session.listName, 'Salutations & politesse');
    expect(session.cardCount - session.correctCount, missed);
    final percent = (100 * session.correctCount / session.cardCount).round();
    expect(percent, lessThan(100));
    expect(find.text('$percent %'), findsOneWidget);
    expect(
      find.text('${session.correctCount} / ${session.cardCount} corrects'),
      findsOneWidget,
    );

    await tapFlow(tester, byFlowKey(WidgetKeys.summaryDone));
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('stats')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenStats));
    expect(find.text('SESSIONS RÉCENTES'), findsOneWidget);
    expect(find.text('Salutations & politesse'), findsOneWidget);
    expect(find.text('$percent %'), findsOneWidget);
    expect(find.textContaining('${session.cardCount} cartes'), findsOneWidget);
    await closeFlowApp(tester);
  });
}
