// Layer F — Spaced review over several days: the learner studies a list, and
// the cards come back on the day they are due, after a long absence too, and
// even when the phone's clock is set back.
//
// Time passes by moving every stored date of the learner back (or forward
// for a clock set back): to the app, which only compares those dates with
// the current time, it is the same as the days going by.
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_kr/core/widget_keys.dart';
import 'package:vocab_kr/data/datasources/local/app_database.dart';

import '../helpers/flow_app.dart';

void main() {
  testWidgets('a card known today is not due before its date and comes back '
      'on the home screen and in the review on its date', (tester) async {
    final app = await launchFlowApp(tester);
    await _studyGreetings(tester);
    final rows = await _progress(app);
    expect(rows, isNotEmpty);
    final now = DateTime.now();
    for (final row in rows) {
      expect(row.nextReview!.isAfter(now), isTrue, reason: row.variantId);
    }
    final first = rows
        .map((row) => row.nextReview!)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    final wait = first.difference(now);
    // Cards answered a few seconds apart fall due a few seconds apart: count
    // those due by the time the test reaches, an hour after the first date.
    final cardsOnFirstDay = rows
        .where(
          (row) =>
              !row.nextReview!.isAfter(first.add(const Duration(hours: 1))),
        )
        .length;

    // SRS-01: an hour before the first date, nothing is due yet.
    await _passTime(tester, app, wait - const Duration(hours: 1));
    await _openHome(tester);
    await pumpUntilFound(tester, find.text('Rien à rattraper aujourd’hui'));

    // SRS-02 and SRS-03: once that date has passed, the home screen counts
    // exactly the cards scheduled for it.
    await _passTime(tester, app, const Duration(hours: 2));
    await _openHome(tester);
    await pumpUntilFound(tester, find.text('$cardsOnFirstDay cartes à revoir'));

    // SRS-04: the daily review proposes those cards and no other.
    final due = await _dueKeys(app);
    expect(due, hasLength(cardsOnFirstDay));
    final shown = await _reviewDue(tester);
    expect(shown, cardsOnFirstDay);
    final reviewed = (await _progress(
      app,
    )).where((row) => due.contains(_key(row))).toList();
    for (final row in reviewed) {
      expect(row.nextReview!.isAfter(DateTime.now()), isTrue);
    }
    await closeFlowApp(tester);
  });

  testWidgets('after 30 days away every card is due and the review runs to '
      'its summary', (tester) async {
    final app = await launchFlowApp(tester);
    // One card missed, so the cards were left in different states.
    await _studyGreetings(tester, miss: (shown) => shown == 0);
    final rows = await _progress(app);

    // SRS-08: a month later, all of them are late and all are counted.
    await _passTime(tester, app, const Duration(days: 30));
    await _openHome(tester);
    await pumpUntilFound(tester, find.text('${rows.length} cartes à revoir'));
    expect(await _dueKeys(app), hasLength(rows.length));

    final shown = await _reviewDue(tester);
    expect(shown, greaterThanOrEqualTo(rows.length));
    final now = DateTime.now();
    for (final row in await _progress(app)) {
      expect(row.nextReview!.isAfter(now), isTrue, reason: row.variantId);
      expect(row.lastReview!.isAfter(now), isFalse, reason: row.variantId);
    }
    await closeFlowApp(tester);
  });

  testWidgets('with the phone clock set two days back, a new review never '
      'schedules a card in the past', (tester) async {
    final app = await launchFlowApp(tester);
    // Five words make the ten cards of one practice: the second practice
    // asks each card exactly once more.
    await openNewFlowList(tester, 'Au marché');
    for (final (french, korean) in [
      ('pomme', '사과'),
      ('poire', '배'),
      ('raisin', '포도'),
      ('fraise', '딸기'),
      ('pêche', '복숭아'),
    ]) {
      await addFlowWord(tester, french, korean);
    }
    await _practiceOpenList(tester);
    expect(await _progress(app), hasLength(10));

    // SRS-12: the dates written so far are two days ahead of the clock.
    await _passTime(tester, app, const Duration(days: -2));
    await _practiceOpenList(tester);
    final now = DateTime.now();
    final rows = await _progress(app);
    expect(rows.map((row) => row.reps), everyElement(2));
    for (final row in rows) {
      expect(row.elapsedDays, greaterThanOrEqualTo(0), reason: row.variantId);
      expect(row.scheduledDays, greaterThan(0), reason: row.variantId);
      expect(row.stability, greaterThan(0), reason: row.variantId);
      expect(row.nextReview!.isAfter(now), isTrue, reason: row.variantId);
    }
    await closeFlowApp(tester);
  });
}

/// Practises the open list once with flashcards, every card known.
Future<void> _practiceOpenList(WidgetTester tester) async {
  await tapFlow(tester, find.text('Pratique libre'));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));
  await answerFlashcards(tester);
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
  await tapFlow(tester, byFlowKey(WidgetKeys.summaryDone));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
}

/// Studies "Salutations & politesse" once with flashcards. [miss] picks the
/// cards answered "Pas encore", by position.
Future<void> _studyGreetings(
  WidgetTester tester, {
  bool Function(int shown)? miss,
}) async {
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
  await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
  await tapFlow(tester, find.text('Salutations & politesse'));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
  await tapFlow(tester, find.text('Pratique libre'));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));
  await answerFlashcards(tester, miss: miss);
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
  await tapFlow(tester, byFlowKey(WidgetKeys.summaryDone));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
  await tapFlow(tester, byFlowKey(WidgetKeys.listDetailBack));
}

Future<void> _openHome(WidgetTester tester) async {
  await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
  await tapFlow(tester, byFlowKey(WidgetKeys.navTab('home')));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
}

/// Opens the due review from the daily path in flashcard mode, answers every
/// card "Je savais" and returns how many were shown.
Future<int> _reviewDue(WidgetTester tester) async {
  await tapFlow(tester, byFlowKey(WidgetKeys.homeDailyPath));
  await pumpUntilFound(tester, find.text('Choisir le mode'));
  await tapFlow(tester, find.text('Choisir le mode'));
  await tapFlow(tester, find.text('Cartes à retourner'));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));
  final shown = await answerFlashcards(tester);
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
  await tapFlow(tester, byFlowKey(WidgetKeys.summaryDone));
  return shown;
}

/// Moves every stored date of the learner's progress, sessions and answers
/// back by [elapsed], as if that much time had passed.
Future<void> _passTime(WidgetTester tester, FlowApp app, Duration elapsed) =>
    whileFlowSettles(
      tester,
      app.db.transaction(() async {
        DateTime? back(DateTime? date) => date?.subtract(elapsed);
        for (final row
            in await app.db.select(app.db.variantProgressTable).get()) {
          await app.db
              .update(app.db.variantProgressTable)
              .replace(
                row.copyWith(
                  lastReview: Value(back(row.lastReview)),
                  nextReview: Value(back(row.nextReview)),
                  createdAt: back(row.createdAt),
                  updatedAt: back(row.updatedAt),
                ),
              );
        }
        for (final row in await app.db.select(app.db.quizSessionsTable).get()) {
          await app.db
              .update(app.db.quizSessionsTable)
              .replace(row.copyWith(completedAt: back(row.completedAt)));
        }
        for (final row in await app.db.select(app.db.reviewEventsTable).get()) {
          await app.db
              .update(app.db.reviewEventsTable)
              .replace(row.copyWith(createdAt: back(row.createdAt)));
        }
      }),
    );

Future<List<VariantProgressTableData>> _progress(FlowApp app) =>
    app.db.select(app.db.variantProgressTable).get();

String _key(VariantProgressTableData row) =>
    '${row.variantId} ${row.direction}';

/// The progress rows due now, by variant and direction.
Future<Set<String>> _dueKeys(FlowApp app) async {
  final now = DateTime.now();
  return {
    for (final row in await _progress(app))
      if (row.nextReview != null && !row.nextReview!.isAfter(now)) _key(row),
  };
}
