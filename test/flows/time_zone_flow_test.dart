// Layer F — The learner travels (SRS-11): the app is closed in one time zone
// and opened again in another, on the same database file. No card is lost, no
// review date moves, and the streak follows the local days.
//
// The study day and the streak read a clock set by the test; the review dates
// read the system's, so time passes for them by moving the stored dates.
import 'package:drift/drift.dart' show OrderingTerm;
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';

import '../helpers/flow_app.dart';
import '../helpers/time_zone.dart';

void main() {
  testWidgets('from Paris to Tokyo then New York, every card comes back with '
      'its review date and the streak goes on', (tester) async {
    if (!canChangeTimeZone) return markTestSkipped('no TZ on this platform');
    late DateTime instant;
    DateTime clock() => instant.toLocal();

    // 21 December, 19:00 in Paris: five words, both directions. Ten cards
    // make one practice, so each practice asks every card once.
    travelTo('Europe/Paris');
    instant = DateTime.utc(2026, 12, 21, 18);
    var app = await launchFlowApp(
      tester,
      databaseFile: flowDatabaseFile(),
      clock: clock,
    );
    await openNewFlowList(tester, _list);
    for (final (french, korean) in [
      ('pomme', '사과'),
      ('poire', '배'),
      ('raisin', '포도'),
      ('fraise', '딸기'),
      ('pêche', '복숭아'),
    ]) {
      await addFlowWord(tester, french, korean);
    }
    await _practise(tester);
    await _expectHomeStreak(tester, 1);
    final inParis = await _reviewDates(app);
    expect(inParis, hasLength(10));

    // 22 December, 21:00 in Tokyo: the ten cards, at the same instants.
    travelTo('Asia/Tokyo');
    instant = DateTime.utc(2026, 12, 22, 12);
    app = await relaunchFlowApp(tester, app, clock: clock);
    await _expectHomeStreak(tester, 1);
    expect(await _reviewDates(app), inParis);

    // Once their day has come, the home screen counts them all.
    await passFlowTime(tester, app, const Duration(days: 2));
    await pumpUntilFound(tester, find.text('10 cartes à revoir'));
    await _openList(tester);
    await _practise(tester);
    await _expectHomeStreak(tester, 2);
    expectSoundSchedule(await _progress(app), cards: 10, reps: 2);
    final inTokyo = await _reviewDates(app);

    // Five hours later it is still 22 December in New York, 14 hours behind.
    travelTo('America/New_York');
    instant = DateTime.utc(2026, 12, 22, 17);
    app = await relaunchFlowApp(tester, app, clock: clock);
    await _expectHomeStreak(tester, 2);
    expect(await _reviewDates(app), inTokyo);
    await _openList(tester);
    await _practise(tester);
    await _expectHomeStreak(tester, 2);
    expectSoundSchedule(await _progress(app), cards: 10, reps: 3);
    expect(await _studyDays(app), ['2026-12-21', '2026-12-22']);
    await closeFlowApp(tester);
  });

  testWidgets('landing on the day before, the streak counts up to the local '
      'day and the day studied ahead counts the next day', (tester) async {
    if (!canChangeTimeZone) return markTestSkipped('no TZ on this platform');
    late DateTime instant;
    DateTime clock() => instant.toLocal();

    // 23 December, 08:00 in Tokyo, after a session the day before.
    travelTo('Asia/Tokyo');
    instant = DateTime.utc(2026, 12, 22, 23);
    var app = await launchFlowApp(
      tester,
      databaseFile: flowDatabaseFile(),
      clock: clock,
      seed: (db) => db
          .into(db.quizStudyDaysTable)
          .insert(
            QuizStudyDaysTableCompanion.insert(
              userId: flowUserId,
              studyDate: '2026-12-22',
            ),
          ),
    );
    await openNewFlowList(tester, _list);
    await addFlowWord(tester, 'pomme', '사과');
    await _practise(tester);
    await _expectHomeStreak(tester, 2);

    // Three hours later, 22 December, 21:00 in New York: local days count up
    // to today (docs/decisions/2026-12-04-offline-streak.md).
    travelTo('America/New_York');
    instant = DateTime.utc(2026, 12, 23, 2);
    app = await relaunchFlowApp(tester, app, clock: clock);
    await _expectHomeStreak(tester, 1);

    // The next day there: the day studied in Tokyo was not lost.
    instant = DateTime.utc(2026, 12, 23, 17);
    app = await relaunchFlowApp(tester, app, clock: clock);
    await _expectHomeStreak(tester, 2);
    expect(await _studyDays(app), ['2026-12-22', '2026-12-23']);
    await closeFlowApp(tester);
  });
}

const _list = 'Au marché';

Future<void> _openList(WidgetTester tester) async {
  await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
  await pumpUntilFound(tester, find.text(_list));
  await settleFlow(tester);
  await tapUncovered(tester, find.text(_list));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
}

/// Practises the open list with flashcards, every card known, then goes back
/// to the home screen.
Future<void> _practise(WidgetTester tester) async {
  await tapFlow(tester, find.text('Pratique libre'));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));
  await answerFlashcards(tester);
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
  await tapFlow(tester, byFlowKey(WidgetKeys.summaryDone));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
  await tapFlow(tester, byFlowKey(WidgetKeys.listDetailBack));
  await tapFlow(tester, byFlowKey(WidgetKeys.navTab('home')));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
}

Future<void> _expectHomeStreak(WidgetTester tester, int days) async {
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
  await pumpUntilFound(tester, find.text(days == 1 ? '1 JOUR' : '$days JOURS'));
}

Future<List<VariantProgressTableData>> _progress(FlowApp app) =>
    app.db.select(app.db.variantProgressTable).get();

/// Last and next review of each card, as instants: a local time would read
/// differently in each zone.
Future<Map<String, (DateTime, DateTime)>> _reviewDates(FlowApp app) async => {
  for (final row in await _progress(app))
    '${row.variantId} ${row.direction}': (
      row.lastReview!.toUtc(),
      row.nextReview!.toUtc(),
    ),
};

Future<List<String>> _studyDays(FlowApp app) async {
  final days = app.db.select(app.db.quizStudyDaysTable)
    ..orderBy([(day) => OrderingTerm.asc(day.studyDate)]);
  return [for (final day in await days.get()) day.studyDate];
}
