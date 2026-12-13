// Layer F — Spaced review over several days: the learner studies a list, and
// the cards come back on the day they are due, after a long absence too, and
// even when the phone's clock is set back.
//
// Time passes by moving the review dates of the learner back (or forward for
// a clock set back): to the due cards and their scheduling, which only
// compare those dates with the current time, it is the same as the days
// going by. Study days and the streak are not moved.
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';

import '../helpers/flow_app.dart';

void main() {
  testWidgets('a card known today is not due before its date and comes back '
      'on the home screen and in the review on its date', (tester) async {
    // Every check below compares dates with today, read from the system
    // clock: the test does not start close to midnight.
    await _clearOfMidnight(tester);
    final app = await launchFlowApp(tester);
    await _studyGreetings(tester);
    final rows = await _progress(app);
    expect(rows, isNotEmpty);
    final now = DateTime.now();
    // A new card known once waits a day: every date is on a later day.
    for (final row in rows) {
      expect(
        row.nextReview!.isBefore(_startOfTomorrow()),
        isFalse,
        reason: row.variantId,
      );
    }
    final first = rows
        .map((row) => row.nextReview!)
        .reduce((a, b) => a.isBefore(b) ? a : b);

    // SRS-01: the same day, before the day of its date, nothing is due.
    await _openHome(tester);
    await pumpUntilFound(tester, find.text('Rien à rattraper aujourd’hui'));

    // SRS-02 and SRS-03: once the day of that date has come, the home screen
    // counts exactly the cards scheduled for that day, before the first one's
    // exact time (an hour ahead, or less late in the evening). Cards answered
    // a few seconds apart fall due a few seconds apart; the count is read
    // from the moved dates.
    final lastMinute = _startOfTomorrow().subtract(const Duration(minutes: 1));
    var later = now.add(const Duration(hours: 1));
    if (later.isAfter(lastMinute)) {
      later = lastMinute.isAfter(now) ? lastMinute : now;
    }
    final ahead = first.difference(later);
    await _passTime(tester, app, ahead);
    final cardsOnFirstDay = (await _dueKeys(app)).length;
    expect(cardsOnFirstDay, greaterThan(0));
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
      expect(row.nextReview!.isBefore(_startOfTomorrow()), isFalse);
    }
    await closeFlowApp(tester);
  });

  testWidgets('after 30 days away every card is due and the review runs to '
      'its summary when the app is opened again', (tester) async {
    var app = await launchFlowApp(tester, databaseFile: flowDatabaseFile());
    // Three practices leave the cards learned (review) and one card
    // forgotten again (relearning), as a learner who comes back would have.
    await _openMarketList(tester);
    await _practiceOpenList(tester);
    await _practiceOpenList(tester);
    await _practiceOpenList(tester, miss: (shown) => shown == 0);
    final rows = await _progress(app);
    expect(rows, hasLength(10));
    expect(rows.map((row) => row.state).toSet(), {'review', 'relearning'});

    // SRS-08: a month later the learner opens the app again; all the cards
    // are late and all are counted.
    await _passTime(tester, app, const Duration(days: 30));
    app = await relaunchFlowApp(tester, app);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    await pumpUntilFound(tester, find.text('10 cartes à revoir'));
    expect(await _dueKeys(app), hasLength(10));

    final shown = await _reviewDue(tester);
    expect(shown, 10);
    _expectSoundSchedule(await _progress(app), reps: 4);
    await closeFlowApp(tester);
  });

  testWidgets('with the phone clock set two days back, a new review never '
      'schedules a card in the past after the app is opened again', (
    tester,
  ) async {
    var app = await launchFlowApp(tester, databaseFile: flowDatabaseFile());
    // Two practices leave every card learned (review), the state whose
    // schedule depends on the time since the last review.
    await _openMarketList(tester);
    await _practiceOpenList(tester);
    await _practiceOpenList(tester);
    expect(
      (await _progress(app)).map((row) => row.state),
      everyElement('review'),
    );

    // SRS-12: the learner opens the app again with the clock two days behind
    // the dates written so far, and practises once more.
    await _passTime(tester, app, const Duration(days: -2));
    app = await relaunchFlowApp(tester, app);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
    await pumpUntilFound(tester, find.text('Au marché'));
    await tapUncovered(tester, find.text('Au marché'));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
    await _practiceOpenList(tester);
    _expectSoundSchedule(await _progress(app), reps: 3);
    await closeFlowApp(tester);
  });
}

/// Each card was asked [reps] times, and its next review is a whole number
/// of days ahead, with a finite positive stability.
void _expectSoundSchedule(
  List<VariantProgressTableData> rows, {
  required int reps,
}) {
  final now = DateTime.now();
  expect(rows, hasLength(10));
  for (final row in rows) {
    expect(row.reps, reps, reason: row.variantId);
    expect(row.elapsedDays, greaterThanOrEqualTo(0), reason: row.variantId);
    expect(row.scheduledDays, greaterThan(0), reason: row.variantId);
    expect(row.stability.isFinite, isTrue, reason: row.variantId);
    expect(row.stability, greaterThan(0), reason: row.variantId);
    expect(row.difficulty.isFinite, isTrue, reason: row.variantId);
    expect(row.nextReview!.isAfter(now), isTrue, reason: row.variantId);
    expect(row.lastReview!.isAfter(now), isFalse, reason: row.variantId);
    // Stored to the second, so allow the second the two dates may straddle.
    final gap = row.nextReview!.difference(row.lastReview!);
    final planned = Duration(days: row.scheduledDays);
    expect(
      (gap - planned).inSeconds.abs(),
      lessThanOrEqualTo(1),
      reason: '${row.variantId}: $gap for ${row.scheduledDays} days',
    );
  }
}

/// Creates "Au marché" with five words and opens it. Ten cards make one
/// practice, so each practice asks every card exactly once.
Future<void> _openMarketList(WidgetTester tester) async {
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
}

/// Practises the open list once with flashcards. [miss] picks the cards
/// answered "Pas encore", by position.
Future<void> _practiceOpenList(
  WidgetTester tester, {
  bool Function(int shown)? miss,
}) async {
  await tapFlow(tester, find.text('Pratique libre'));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));
  await answerFlashcards(tester, miss: miss);
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
  await tapFlow(tester, byFlowKey(WidgetKeys.summaryDone));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
}

/// Studies "Salutations & politesse" once with flashcards, every card known.
Future<void> _studyGreetings(WidgetTester tester) async {
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
  await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
  await tapFlow(tester, find.text('Salutations & politesse'));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
  await tapFlow(tester, find.text('Pratique libre'));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));
  await answerFlashcards(tester);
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

/// Moves the stored dates of the learner's progress, sessions and answers
/// back by [elapsed], as if that much time had passed for the review
/// schedule. Study days, the streak and list or word dates are not moved:
/// this stands in for a clock only on the paths of spaced review.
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

/// Waits, in real time, for the next day when it begins within
/// [margin], far longer than the test lasts: the app reads the due cards
/// against the system clock, which a test cannot set.
Future<void> _clearOfMidnight(
  WidgetTester tester, {
  Duration margin = const Duration(minutes: 2),
}) async {
  final left = _startOfTomorrow().difference(DateTime.now());
  if (left < margin) {
    await tester.runAsync(
      () => Future<void>.delayed(left + const Duration(seconds: 1)),
    );
  }
}

/// The start of tomorrow: a card is due from the start of its day.
DateTime _startOfTomorrow() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day + 1);
}

/// The progress rows due now, by variant and direction.
Future<Set<String>> _dueKeys(FlowApp app) async {
  final dueBefore = _startOfTomorrow();
  return {
    for (final row in await _progress(app))
      if (row.nextReview != null && row.nextReview!.isBefore(dueBefore))
        _key(row),
  };
}
