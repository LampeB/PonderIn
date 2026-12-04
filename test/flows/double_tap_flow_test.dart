// Layer F — Double taps while grading: a learner who taps twice on a grade
// or a button records one answer, and no card is skipped or graded unseen.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_kr/core/widget_keys.dart';
import 'package:vocab_kr/data/datasources/local/app_database.dart';
import 'package:vocab_kr/presentation/providers/quiz/quiz_provider.dart';

import '../helpers/flow_app.dart';

void main() {
  testWidgets('a grade tapped twice on a flashcard records one grade only', (
    tester,
  ) async {
    final app = await launchFlowApp(tester);
    await _openMarketList(tester);
    await tapFlow(tester, find.text('Pratique libre'));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));

    // QUIZ-02: each card is turned, then "Je savais" is tapped twice with no
    // frame between, so both taps reach the button (the screen and the quiz
    // both guard against the second). A third tap while the card leaves
    // checks that the button is disabled meanwhile.
    var shown = 0;
    while (byFlowKey(WidgetKeys.cartesCard).evaluate().isNotEmpty) {
      expect(shown, lessThan(10), reason: 'the session never ended');
      await tester.tap(byFlowKey(WidgetKeys.cartesCard));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(byFlowKey(WidgetKeys.gradeKnew));
      await tester.tap(byFlowKey(WidgetKeys.gradeKnew));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(byFlowKey(WidgetKeys.gradeKnew), warnIfMissed: false);
      await settleFlow(tester, rounds: 4);
      shown++;
    }
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));

    // Five words, both ways: ten cards, each shown and graded once.
    expect(shown, 10);
    final events = await _events(app);
    expect(events, hasLength(10));
    expect(events.map(_key).toSet(), hasLength(10));
    final rows = await app.db.select(app.db.variantProgressTable).get();
    expect(rows, hasLength(10));
    expect(rows.map((row) => row.reps), everyElement(1));
    await closeFlowApp(tester);
  });

  testWidgets('"Valider" and "Continuer" tapped twice in a typed session '
      'record one answer and skip no card', (tester) async {
    final app = await launchFlowApp(tester);
    await _openMarketList(tester);
    await tapFlow(tester, byFlowKey(WidgetKeys.listDetailMenu));
    await tapFlow(tester, byFlowKey(WidgetKeys.listDetailConfigure));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenStartSession));
    await tapFlow(tester, byFlowKey(WidgetKeys.startQuizType('typing')));
    await tapFlow(
      tester,
      byFlowKey(WidgetKeys.startDirection(QuizDirectionChoice.koToFr.name)),
    );
    await tapFlow(tester, byFlowKey(WidgetKeys.startCount(10)));
    await tapFlow(tester, byFlowKey(WidgetKeys.startSessionStart));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.ecrireInput));

    // QUIZ-02 in typing: the right answer is validated with two taps, and
    // the feedback is left with two taps too.
    final asked = <String>[];
    while (byFlowKey(WidgetKeys.ecrireInput).evaluate().isNotEmpty) {
      expect(asked.length, lessThan(10), reason: 'the session never ended');
      final prompt = _prompt(tester);
      asked.add(prompt);
      await tester.enterText(
        byFlowKey(WidgetKeys.ecrireInput),
        _market[prompt]!,
      );
      await tester.tap(byFlowKey(WidgetKeys.ecrireValidate));
      await tester.tap(
        byFlowKey(WidgetKeys.ecrireValidate),
        warnIfMissed: false,
      );
      await settleFlow(tester);
      expect(byFlowKey(WidgetKeys.feedbackCorrect), findsOneWidget);
      await tester.tap(byFlowKey(WidgetKeys.feedbackContinue));
      await tester.tap(
        byFlowKey(WidgetKeys.feedbackContinue),
        warnIfMissed: false,
      );
      await settleFlow(tester, rounds: 4);
    }
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));

    // Five Korean prompts, each asked twice in a session of ten: had a
    // second "Continuer" skipped a card, fewer than ten would be asked.
    expect(asked, hasLength(10));
    expect(asked.toSet(), _market.keys.toSet());
    final events = await _events(app);
    expect(events, hasLength(10));
    expect(events.map((event) => event.correct), everyElement(isTrue));
    await closeFlowApp(tester);
  });
}

/// Korean prompt → French answer of the market list.
const _market = {
  '사과': 'pomme',
  '배': 'poire',
  '포도': 'raisin',
  '딸기': 'fraise',
  '복숭아': 'pêche',
};

/// Creates "Au marché" with five words and opens it: ten cards make one
/// session, so each card is asked once in a flashcard practice.
Future<void> _openMarketList(WidgetTester tester) async {
  await openNewFlowList(tester, 'Au marché');
  for (final MapEntry(key: korean, value: french) in _market.entries) {
    await addFlowWord(tester, french, korean);
  }
}

Future<List<ReviewEventsTableData>> _events(FlowApp app) =>
    app.db.select(app.db.reviewEventsTable).get();

String _key(ReviewEventsTableData event) =>
    '${event.variantId} ${event.direction}';

/// The Korean word the current typed card asks about.
String _prompt(WidgetTester tester) {
  final texts = find
      .descendant(
        of: byFlowKey(WidgetKeys.quizPrompt),
        matching: find.byType(Text),
      )
      .evaluate()
      .map((element) => (element.widget as Text).data)
      .whereType<String>()
      .where(_market.containsKey)
      .toList();
  expect(texts, hasLength(1), reason: 'one prompt on screen');
  return texts.single;
}
