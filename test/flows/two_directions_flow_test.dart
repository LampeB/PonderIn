// Layer F — Two directions: the learner studies French → Korean and Korean
// → French, and switching between them on the home screen keeps each
// direction's own path (current list, lessons left), its own cards to
// review and its own daily review.
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';

import '../helpers/flow_app.dart';

void main() {
  testWidgets('two studied directions each keep their own path, cards to '
      'review and daily review when switching between them', (tester) async {
    final app = await launchFlowApp(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));

    // One practice in each direction, from its own daily path; each home
    // shows its own path (current list, lessons left) before it is studied.
    final fr = await _studyPair(tester, app, 'fr', 'ko');
    final ko = await _studyPair(tester, app, 'ko', 'fr');
    expect(fr.cards, isNotEmpty);
    expect(ko.cards, isNotEmpty);
    expect(fr.cards.intersection(ko.cards), isEmpty);
    expect(fr.lessons, isNot(ko.lessons), reason: 'lessons tell them apart');

    // A day later, every French → Korean card is due, and only four of the
    // Korean → French ones, so that the two counts differ. The other six,
    // dated tomorrow by their practice, move far ahead: they would fall due
    // too if the test ran across midnight.
    final now = DateTime.now();
    final yesterday = now.subtract(const Duration(days: 1));
    final farAhead = now.add(const Duration(days: 30));
    final koDue = (ko.cards.toList()..sort()).take(4).toSet();
    final dates = {
      for (final card in ko.cards) card: farAhead,
      for (final card in {...fr.cards, ...koDue}) card: yesterday,
    };
    await whileFlowSettles(
      tester,
      app.db.transaction(() async {
        for (final row
            in await app.db.select(app.db.variantProgressTable).get()) {
          if (dates[_key(row)] case final date?) {
            await app.db
                .update(app.db.variantProgressTable)
                .replace(row.copyWith(nextReview: Value(date)));
          }
        }
      }),
    );

    // HOME-01 and HOME-10: the home screen of each direction counts its own
    // cards and shows its own path, and its daily review asks those cards
    // and no other. Switching back finds the first direction as it was.
    await _expectHome(
      tester,
      'fr',
      'ko',
      fr,
      '${fr.cards.length} cartes à revoir',
      other: ko,
    );
    expect(find.text('${koDue.length} cartes à revoir'), findsNothing);
    await _expectHome(
      tester,
      'ko',
      'fr',
      ko,
      '${koDue.length} cartes à revoir',
      other: fr,
    );
    expect(find.text('${fr.cards.length} cartes à revoir'), findsNothing);
    expect(await _reviewDue(tester, app), koDue);
    await _expectHome(
      tester,
      'fr',
      'ko',
      fr,
      '${fr.cards.length} cartes à revoir',
      other: ko,
    );
    expect(await _reviewDue(tester, app), fr.cards);
    // Known a second time, the reviewed cards wait two days or more: they
    // are not due again either if the test runs across midnight.
    for (final row in await app.db.select(app.db.variantProgressTable).get()) {
      if (dates[_key(row)] == yesterday) {
        expect(row.scheduledDays, greaterThan(1), reason: _key(row));
      }
    }
    await _expectHome(
      tester,
      'ko',
      'fr',
      ko,
      'Rien à rattraper aujourd’hui',
      other: fr,
    );
    await closeFlowApp(tester);
  });
}

/// What one direction's home screen showed before it was studied, and the
/// progress rows its practice created.
typedef _Direction = ({String list, String lessons, Set<String> cards});

/// Switches to [langA] → [langB] and checks that the home screen shows
/// [status], and the path of [mine] and not that of [other].
Future<void> _expectHome(
  WidgetTester tester,
  String langA,
  String langB,
  _Direction mine,
  String status, {
  required _Direction other,
}) async {
  await _switchTo(tester, langA, langB);
  await pumpUntilFound(tester, find.text(status));
  expect(find.text(_current(mine.list)), findsOneWidget);
  expect(find.text(mine.lessons), findsOneWidget);
  expect(find.text(_current(other.list)), findsNothing);
  expect(find.text(other.lessons), findsNothing);
}

String _current(String list) => 'En ce moment · $list';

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

/// Switches to [langA] → [langB], notes the path its home screen shows,
/// practises the list its daily path offers once, every card known, and
/// returns that path and the progress rows the practice created.
Future<_Direction> _studyPair(
  WidgetTester tester,
  FlowApp app,
  String langA,
  String langB,
) async {
  await _switchTo(tester, langA, langB);
  final names = {
    for (final list in await (app.db.select(
      app.db.vocabularyListsTable,
    )..where((t) => t.langA.equals(langA) & t.langB.equals(langB))).get())
      list.name,
  };
  // Lists and lessons load after the switch: wait for both in the block.
  await pumpUntilFound(tester, find.textContaining('En ce moment · '));
  await pumpUntilFound(tester, find.textContaining(' LEÇONS À DÉCOUVRIR'));
  final path = _pathTexts(tester);
  final list = names.singleWhere((name) => path.contains(_current(name)));
  final lessons = path.singleWhere(
    (text) => text.endsWith(' LEÇONS À DÉCOUVRIR'),
  );
  final before = await _progressKeys(app);
  await tapFlow(tester, byFlowKey(WidgetKeys.homeDailyPath));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenDailyPath));
  await tapFlow(tester, byFlowKey(WidgetKeys.dailyPathPractice));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
  // The daily path opens the list the home screen names.
  expect(find.text(list), findsWidgets);
  await tapFlow(tester, find.text('Pratique libre'));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));
  await answerFlashcards(tester);
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
  await tapFlow(tester, byFlowKey(WidgetKeys.summaryDone));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
  await tapFlow(tester, byFlowKey(WidgetKeys.listDetailBack));
  final cards = (await _progressKeys(app)).difference(before);
  return (list: list, lessons: lessons, cards: cards);
}

/// The texts of the home screen's "MON PARCOURS" block.
List<String> _pathTexts(WidgetTester tester) => find
    .descendant(
      of: byFlowKey(WidgetKeys.homeGrammar),
      matching: find.byType(Text),
    )
    .evaluate()
    .map((element) => (element.widget as Text).data)
    .whereType<String>()
    .toList();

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
    _key(row),
};

String _key(VariantProgressTableData row) =>
    '${row.variantId} ${row.direction}';
