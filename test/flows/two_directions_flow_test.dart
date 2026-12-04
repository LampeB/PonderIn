// Layer F — Two directions: the learner studies French → Korean and Korean
// → French, and switching between them on the home screen keeps each
// direction's own cards to review and its own daily review.
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_kr/core/widget_keys.dart';
import 'package:vocab_kr/data/datasources/local/app_database.dart';

import '../helpers/flow_app.dart';

void main() {
  testWidgets('two studied directions each keep their own cards to review '
      'and their own daily review when switching between them', (tester) async {
    final app = await launchFlowApp(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));

    // One practice in each direction, from its own daily path.
    final frKo = await _studyPair(tester, app, 'fr', 'ko');
    final koFr = await _studyPair(tester, app, 'ko', 'fr');
    expect(frKo, isNotEmpty);
    expect(koFr, isNotEmpty);
    expect(frKo.intersection(koFr), isEmpty);

    // A day later, every card studied is due.
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    await whileFlowSettles(
      tester,
      app.db
          .update(app.db.variantProgressTable)
          .write(VariantProgressTableCompanion(nextReview: Value(yesterday))),
    );

    // HOME-10: the home screen of each direction counts its own cards, and
    // its daily review asks those cards and no other. Switching back finds
    // the first direction as it was left.
    await _switchTo(tester, 'fr', 'ko');
    await pumpUntilFound(tester, find.text('${frKo.length} cartes à revoir'));
    await _switchTo(tester, 'ko', 'fr');
    await pumpUntilFound(tester, find.text('${koFr.length} cartes à revoir'));
    expect(await _reviewDue(tester, app), koFr);
    await _switchTo(tester, 'fr', 'ko');
    await pumpUntilFound(tester, find.text('${frKo.length} cartes à revoir'));
    expect(await _reviewDue(tester, app), frKo);
    await _switchTo(tester, 'ko', 'fr');
    await pumpUntilFound(tester, find.text('Rien à rattraper aujourd’hui'));
    await closeFlowApp(tester);
  });
}

/// Switches the home screen to [langA] → [langB].
Future<void> _switchTo(WidgetTester tester, String langA, String langB) async {
  await tapFlow(tester, byFlowKey(WidgetKeys.navTab('home')));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
  await tapFlow(tester, byFlowKey(WidgetKeys.homePairPicker));
  await tapFlow(tester, byFlowKey(WidgetKeys.homePair(langA, langB)));
  await pumpUntilFound(
    tester,
    find.text('${langA.toUpperCase()} → ${langB.toUpperCase()}'),
  );
}

/// Switches to [langA] → [langB], practises the list its daily path offers
/// once, every card known, and returns the progress rows it created.
Future<Set<String>> _studyPair(
  WidgetTester tester,
  FlowApp app,
  String langA,
  String langB,
) async {
  await _switchTo(tester, langA, langB);
  final before = await _progressKeys(app);
  await tapFlow(tester, byFlowKey(WidgetKeys.homeDailyPath));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenDailyPath));
  await tapFlow(tester, byFlowKey(WidgetKeys.dailyPathPractice));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
  await tapFlow(tester, find.text('Pratique libre'));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));
  await answerFlashcards(tester);
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
  await tapFlow(tester, byFlowKey(WidgetKeys.summaryDone));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
  await tapFlow(tester, byFlowKey(WidgetKeys.listDetailBack));
  return (await _progressKeys(app)).difference(before);
}

/// Opens the due review from the daily path in flashcard mode, answers
/// every card "Je savais" and returns the cards it asked, as progress keys.
Future<Set<String>> _reviewDue(WidgetTester tester, FlowApp app) async {
  final seen = {
    for (final event in await app.db.select(app.db.reviewEventsTable).get())
      event.id,
  };
  await tapFlow(tester, byFlowKey(WidgetKeys.homeDailyPath));
  await pumpUntilFound(tester, find.text('Choisir le mode'));
  await tapFlow(tester, find.text('Choisir le mode'));
  await tapFlow(tester, find.text('Cartes à retourner'));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));
  await answerFlashcards(tester);
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
  await tapFlow(tester, byFlowKey(WidgetKeys.summaryDone));
  return {
    for (final event in await app.db.select(app.db.reviewEventsTable).get())
      if (!seen.contains(event.id)) '${event.variantId} ${event.direction}',
  };
}

Future<Set<String>> _progressKeys(FlowApp app) async => {
  for (final row in await app.db.select(app.db.variantProgressTable).get())
    '${row.variantId} ${row.direction}',
};
