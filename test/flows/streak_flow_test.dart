// Layer F — Streak: the streak shown is computed on the device from the
// study days recorded locally for the local profile, and only from them: V1
// keeps no server chain (decision 3 of Thomas, 18 December 2026,
// docs/plans/2026-12-18-local-identity.md). A session counts at once, with no
// network. The home screen shows it.
//
// The app reads the study day from a clock that stays at noon of the day the
// tests start: a session after midnight would otherwise count one more day.
// Noon, not the current time: the home screen re-reads the day at midnight,
// and a clock stopped just before it would wake the screen again and again.
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';

import '../helpers/flow_app.dart';

void main() {
  final today = DateTime.now();
  final now = DateTime(today.year, today.month, today.day, 12);
  DateTime clock() => now;

  /// Today's civil date plus [offset] days, as the app records it.
  String day(int offset) => DateTime.utc(
    now.year,
    now.month,
    now.day + offset,
  ).toIso8601String().substring(0, 10);

  /// Records the local profile's study days [from] to [to] (offsets).
  Future<void> Function(AppDatabase) studied(int from, int to) => (db) async {
    for (var offset = from; offset <= to; offset++) {
      await db
          .into(db.quizStudyDaysTable)
          .insert(
            QuizStudyDaysTableCompanion.insert(
              userId: flowUserId,
              studyDate: day(offset),
              isSynced: const Value(false),
            ),
          );
    }
  };

  testWidgets('a first session starts a 1-day streak and a second session '
      'the same day keeps it at 1', (tester) async {
    final app = await launchFlowApp(tester, clock: clock);
    await _expectHomeStreak(tester, 0);

    await _study(tester, firstTime: true);
    await _expectHomeStreak(tester, 1);
    await _study(tester);
    await _expectHomeStreak(tester, 1);
    expect(await app.db.select(app.db.quizStudyDaysTable).get(), [
      isA<QuizStudyDaysTableData>().having((d) => d.studyDate, 'day', day(0)),
    ]);
    await closeFlowApp(tester);
  });

  testWidgets('four days studied up to yesterday grow to five with a '
      'session today', (tester) async {
    await launchFlowApp(tester, clock: clock, seed: studied(-4, -1));
    await _expectHomeStreak(tester, 4);

    await _study(tester, firstTime: true);
    await _expectHomeStreak(tester, 5);
    await closeFlowApp(tester);
  });

  testWidgets('after a missed day the streak is lost, and a session '
      'restarts it at 1', (tester) async {
    await launchFlowApp(tester, clock: clock, seed: studied(-6, -3));
    await _expectHomeStreak(tester, 0);

    await _study(tester, firstTime: true);
    await _expectHomeStreak(tester, 1);
    await closeFlowApp(tester);
  });
}

const _list = 'Au marché';

/// A flashcard session on [_list] to its summary, then back to the home
/// screen. The first time, the list is created with two words.
Future<void> _study(WidgetTester tester, {bool firstTime = false}) async {
  if (firstTime) {
    await openNewFlowList(tester, _list);
    await addFlowWord(tester, 'pomme', '사과');
    await addFlowWord(tester, 'poire', '배');
  } else {
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
    await pumpUntilFound(tester, find.text(_list));
    await settleFlow(tester);
    await tapUncovered(tester, find.text(_list));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
  }
  await tapFlow(tester, byFlowKey(WidgetKeys.listStudy));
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
