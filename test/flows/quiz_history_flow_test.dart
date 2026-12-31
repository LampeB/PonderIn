// Layer F — Quiz to history: a learner opens a list from the Lists tab,
// finishes a flashcard session with mistakes, reads the result, and finds the
// session and its score in the sessions of Me.
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/widget_keys.dart';

import '../helpers/flow_app.dart';

void main() {
  testWidgets('a session with mistakes shows its score, then appears in '
      'the sessions of Me', (tester) async {
    final app = await launchFlowApp(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));

    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenLists));
    await scrollListsTo(tester, find.text('Salutations & politesse'));
    await tapFlow(tester, find.text('Salutations & politesse'));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
    await tapFlow(tester, byFlowKey(WidgetKeys.listStudy));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));

    // The first two cards are missed, every other one is known.
    const missed = 2;
    await answerFlashcards(tester, miss: (shown) => shown < missed);

    await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
    final sessions = await app.db.select(app.db.quizSessionsTable).get();
    expect(sessions, hasLength(1));
    final session = sessions.single;
    expect(session.listName, 'Salutations & politesse');
    expect(session.cardCount - session.correctCount, missed);
    final percent = (100 * session.correctCount / session.cardCount).round();
    expect(percent, lessThan(100));
    expect(find.text('$percent\u00a0%'), findsOneWidget);
    expect(
      find.text('${session.correctCount} / ${session.cardCount} corrects'),
      findsOneWidget,
    );

    await tapFlow(tester, byFlowKey(WidgetKeys.summaryDone));
    await openFlowSessions(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenSessions));
    final score = '${session.correctCount} sur ${session.cardCount}';
    expect(
      find.text(
        '1 séance, réponses justes : ${session.correctCount} '
        'sur ${session.cardCount}',
      ),
      findsOneWidget,
    );
    expect(find.text('Salutations & politesse'), findsOneWidget);
    expect(find.text('Cartes à retourner, $score'), findsOneWidget);

    // The session opens again on its summary, whose Back returns to the list.
    await tapFlow(tester, find.text('Salutations & politesse'));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
    expect(find.text('$percent\u00a0%'), findsOneWidget);
    expect(byFlowKey(WidgetKeys.summaryToStudy), findsOneWidget);
    expect(byFlowKey(WidgetKeys.summaryStudyMissed), findsNothing);
    expect(byFlowKey(WidgetKeys.summaryRestart), findsNothing);
    await tapFlow(tester, byFlowKey(WidgetKeys.summaryDone));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenSessions));
    await closeFlowApp(tester);
  });
}
