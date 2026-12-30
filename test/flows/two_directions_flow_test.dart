// Layer F — Two directions: the learner studies French → Korean and Korean
// → French, and switching between them on the home screen keeps each
// direction's own path (current list, lesson left), its own cards to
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

    // One practice in each direction, from its own Today screen; each one
    // shows its own path (current list, lesson left) before it is studied.
    final fr = await _studyPair(tester, app, 'fr', 'ko');
    final ko = await _studyPair(tester, app, 'ko', 'fr');
    expect(fr.cards, isNotEmpty);
    expect(ko.cards, isNotEmpty);
    expect(fr.cards.intersection(ko.cards), isEmpty);
    expect(fr.lesson, isNot(ko.lesson), reason: 'lesson tell them apart');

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
    await _expectHome(tester, 'ko', 'fr', ko, null, other: fr);
    await closeFlowApp(tester);
  });
}

/// What one direction's home screen showed before it was studied, and the
/// progress rows its practice created.
typedef _Direction = ({String list, String lesson, Set<String> cards});

/// Switches to [langA] → [langB] and checks that the home screen shows
/// [status], and the path of [mine] and not that of [other].
Future<void> _expectHome(
  WidgetTester tester,
  String langA,
  String langB,
  _Direction mine,
  String? status, {
  required _Direction other,
}) async {
  await _switchTo(tester, langA, langB);
  await pumpUntilFound(
    tester,
    status == null ? find.textContaining('Rien à revoir') : find.text(status),
  );
  // With nothing to review, Today names the list studied last.
  if (status == null) expect(find.text(mine.list), findsOneWidget);
  expect(find.text(other.list), findsNothing);
  expect(find.text(mine.lesson), findsOneWidget);
  expect(find.text(other.lesson), findsNothing);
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

/// Switches to [langA] → [langB], notes the path its home screen shows,
/// practises once the list it offers, every card known, and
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
  // Lists and lesson load after the switch: wait for both.
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.todayStart));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.todayLesson));
  await settleFlow(tester);
  final list = names.singleWhere(
    (name) => find.text(name).evaluate().isNotEmpty,
  );
  final lesson = _lessonTitle(tester);
  final before = await _progressKeys(app);
  await tapFlow(tester, byFlowKey(WidgetKeys.todayStart));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));
  await answerFlashcards(tester);
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
  await tapFlow(tester, byFlowKey(WidgetKeys.summaryDone));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
  final cards = (await _progressKeys(app)).difference(before);
  return (list: list, lesson: lesson, cards: cards);
}

/// The title of the lesson Today shows, under its position.
String _lessonTitle(WidgetTester tester) => tester
    .widgetList<Text>(
      find.descendant(
        of: byFlowKey(WidgetKeys.todayLesson),
        matching: find.byType(Text),
      ),
    )
    .last
    .data!;

/// Starts the due review from Today in flashcard mode, answers
/// every card "Je savais" and returns the cards it asked, as progress keys.
Future<Set<String>> _reviewDue(WidgetTester tester, FlowApp app) async {
  final seen = {
    for (final event in await app.db.select(app.db.reviewEventsTable).get())
      event.id,
  };
  await pumpUntilFound(tester, find.text('Cartes à retourner'));
  await tapFlow(tester, byFlowKey(WidgetKeys.todayStart));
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
