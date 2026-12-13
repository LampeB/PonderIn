// Layer F — Streak: the streak shown is computed on the device, from the
// profile's chain as the server last confirmed it and the study days
// recorded locally, so a session counts at once, offline too. The server
// catches up when the days are replayed (decision of 4 December 2026,
// docs/decisions/2026-12-04-offline-streak.md). The home screen shows it.
//
// The app reads the study day from a clock that stays at noon of the day the
// tests start: a session after midnight would otherwise count one more day.
// Noon, not the current time: the home screen re-reads the day at midnight,
// and a clock stopped just before it would wake the screen again and again.
import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_kr/core/widget_keys.dart';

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

  testWidgets('offline, a first session starts a 1-day streak and a second '
      'session the same day keeps it at 1', (tester) async {
    final server = FlowServer()..reachable = false;
    await launchFlowApp(tester, server: server, clock: clock);
    await _expectHomeStreak(tester, 0);

    await _study(tester, firstTime: true);
    await _expectHomeStreak(tester, 1);
    await _study(tester);
    await _expectHomeStreak(tester, 1);

    // Back online, the next session replays the day once.
    server.reachable = true;
    await _study(tester);
    await _waitForServer(tester, server, 1);
    expect(server.studyDays, [day(0)]);
    await _expectHomeStreak(tester, 1);
    await closeFlowApp(tester);
  });

  testWidgets('a streak confirmed yesterday grows by one with a session '
      'today, offline, and the server agrees after the sync', (tester) async {
    final server = FlowServer(currentStreak: 4, lastStudyDate: day(-1));
    await launchFlowApp(tester, server: server, clock: clock);
    await _expectHomeStreak(tester, 4);

    server.reachable = false;
    await _study(tester, firstTime: true);
    await _expectHomeStreak(tester, 5);

    server.reachable = true;
    await _study(tester);
    await _waitForServer(tester, server, 5);
    await _expectHomeStreak(tester, 5);
    await closeFlowApp(tester);
  });

  testWidgets('after a missed day the streak is lost, and a session offline '
      'restarts it at 1', (tester) async {
    final server = FlowServer(currentStreak: 4, lastStudyDate: day(-3));
    await launchFlowApp(tester, server: server, clock: clock);
    await _expectHomeStreak(tester, 0);

    server.reachable = false;
    await _study(tester, firstTime: true);
    await _expectHomeStreak(tester, 1);

    server.reachable = true;
    await _study(tester);
    await _waitForServer(tester, server, 1);
    expect(server.profile['last_study_date'], day(0));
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

/// The replay runs after the session: wait for the server's streak.
Future<void> _waitForServer(
  WidgetTester tester,
  FlowServer server,
  int streak,
) async {
  for (var i = 0; i < 50 && server.currentStreak != streak; i++) {
    await settleFlow(tester);
  }
  expect(server.currentStreak, streak);
}
