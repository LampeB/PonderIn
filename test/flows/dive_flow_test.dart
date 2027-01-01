// Layer F — Dive: from Today, the words of the session to come; from a
// summary, the missed words. Each one with its voice, its sentence, its trail
// and a written check, and nothing is graded.
import 'package:drift/drift.dart' show BooleanExpressionOperators, Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';

import '../helpers/flow_app.dart';

void main() {
  testWidgets('from Today then from a summary, a dive shows the words and '
      'changes nothing to what was learned', (tester) async {
    final app = await launchFlowApp(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));

    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
    await scrollListsTo(tester, find.text('Salutations & politesse'));
    await tapFlow(tester, find.text('Salutations & politesse'));
    await tapFlow(tester, byFlowKey(WidgetKeys.listStudy));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));
    await answerFlashcards(tester, miss: (shown) => shown < 2);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
    final before = await _learned(app);

    // From the summary: the missed words, without the tab bar.
    await tapFlow(tester, byFlowKey(WidgetKeys.summaryDive));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.diveInput));
    expect(byFlowKey(WidgetKeys.navTab('home')), findsNothing);
    final events = await app.db.select(app.db.reviewEventsTable).get();
    final missed = {
      for (final event in events)
        if (!event.correct) event.variantId,
    };
    final variants = await (app.db.select(
      app.db.wordVariantsTable,
    )..where((t) => t.id.isIn(missed))).get();
    final concepts = {for (final variant in variants) variant.conceptId};
    expect(find.text('Mot 1 sur ${concepts.length}'), findsOneWidget);
    final word =
        (await (app.db.select(app.db.wordVariantsTable)..where(
                  (t) => t.conceptId.isIn(concepts) & t.langCode.equals('ko'),
                ))
                .get())
            .firstWhere((v) => find.text(v.word).evaluate().isNotEmpty);
    expect(word.example, isNotNull);
    expect(
      find.text(word.example!, findRichText: true, skipOffstage: false),
      findsOneWidget,
    );
    expect(
      find.textContaining('Raté ', findRichText: true, skipOffstage: false),
      findsOneWidget,
    );

    app.audio.spoken.clear();
    await tapFlow(tester, byFlowKey(WidgetKeys.diveListen));
    expect(app.audio.spoken, [(word.word, 'ko')]);
    await _write(tester, 'xyz');
    expect(
      find.text('Pas encore. Relis le mot, puis réessaie.'),
      findsOneWidget,
    );
    await _write(tester, word.word);
    expect(find.text('Correct !'), findsOneWidget);
    for (var i = 0; i < concepts.length; i++) {
      await tapFlow(tester, byFlowKey(WidgetKeys.diveNext));
    }
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
    expect(byFlowKey(WidgetKeys.screenDive), findsNothing);
    expect(await _learned(app), before);
    await tapFlow(tester, byFlowKey(WidgetKeys.summaryDone));

    // From Today, on the cards due: the back gesture leads back to it.
    await app.db
        .update(app.db.variantProgressTable)
        .write(
          VariantProgressTableCompanion(
            nextReview: Value(DateTime.now().subtract(const Duration(days: 1))),
          ),
        );
    final due = await _learned(app);
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('home')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.todayDive));
    await tapFlow(tester, byFlowKey(WidgetKeys.todayDive));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.diveInput));
    await _write(tester, 'xyz');
    await tapFlow(tester, byFlowKey(WidgetKeys.diveNext));
    expect(find.textContaining('Mot 2 sur '), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settleFlow(tester);
    expect(byFlowKey(WidgetKeys.screenHome), findsOneWidget);
    expect(byFlowKey(WidgetKeys.screenDive), findsNothing);
    expect(await _learned(app), due);
    await closeFlowApp(tester);
  });
}

Future<void> _write(WidgetTester tester, String answer) async {
  await tester.ensureVisible(byFlowKey(WidgetKeys.diveInput));
  await tester.enterText(byFlowKey(WidgetKeys.diveInput), answer);
  await tapFlow(tester, byFlowKey(WidgetKeys.diveCheck));
}

/// What a session writes: the review dates, the answers, the sessions and the
/// streak.
Future<List<Object>> _learned(FlowApp app) async => [
  (await app.db.select(app.db.variantProgressTable).get()).toString(),
  (await app.db.select(app.db.reviewEventsTable).get()).toString(),
  (await app.db.select(app.db.quizSessionsTable).get()).toString(),
  (await app.db.select(app.db.quizStudyDaysTable).get()).toString(),
];
