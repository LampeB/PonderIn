// Layer E — A hands-free session on a real Android system when the phone gets
// in the way: the screen is locked, or a call comes in. The answers are
// simulated (SttSimulator) and nothing is read aloud: these tests prove the
// pause and the resume, not the microphone. Run by tool/e2e/run_offline.sh,
// which locks the emulator and places the call when a test asks for it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';
import 'package:ponderin/core/errors/failure.dart';
import 'package:ponderin/core/stt_simulator.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import 'package:ponderin/presentation/providers/quiz/quiz_provider.dart';

import 'offline_app.dart';

/// Five words asked in both directions: the ten cards of a list session.
const _words = [
  ('chat', '고양이'),
  ('chien', '개'),
  ('eau', '물'),
  ('pain', '빵'),
  ('livre', '책'),
];
const _cards = 10;

void main() {
  // HF-24.
  patrolTest(
    'a locked screen pauses the hands-free session until it is unlocked',
    timeout: const Timeout(Duration(minutes: 5)),
    ($) async {
      final db = await _startHandsFree($);
      await waitFor(() async => await _answers(db) >= 2, 'two answers');

      _askPhone('lock');
      await waitFor(() => !appIsOnScreen, 'the lock to hide the app');
      await _expectPaused(db);

      // The lock screen, not only a dark one: the app stays behind it.
      _askPhone('wake');
      await Future<void>.delayed(const Duration(seconds: 2));
      debugPrint('E2E_TRIAL wake ${WidgetsBinding.instance.lifecycleState}');
      _askPhone('look');
      await _expectPaused(db);
      expect(appIsOnScreen, isFalse);

      _askPhone('unlock');
      await waitFor(() => appIsOnScreen, 'the unlocked app');
      await _expectRunsToItsSummary($, db);
    },
  );

  // HF-23.
  patrolTest(
    'a call pauses the hands-free session until it ends',
    timeout: const Timeout(Duration(minutes: 5)),
    ($) async {
      final db = await _startHandsFree($);
      await waitFor(() async => await _answers(db) >= 2, 'two answers');

      _askPhone('call');
      final ring = Stopwatch()..start();
      for (var i = 0; i < 6; i++) {
        if (i == 2) _askPhone('look');
        final views = await $.platform.android.getNativeViews(null);
        final texts = <String>[];
        void walk(AndroidNativeView v) {
          if (v.text != null || v.contentDescription != null) {
            texts.add(
              '${v.applicationPackage}:${v.resourceName}:${v.text}/${v.contentDescription}',
            );
          }
          v.children.forEach(walk);
        }

        views.roots.forEach(walk);
        debugPrint(
          'E2E_TRIAL ring ${ring.elapsedMilliseconds} ms: '
          '${WidgetsBinding.instance.lifecycleState} '
          'answers=${await _answers(db)} ${texts.join(" | ")}',
        );
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      await $.platform.mobile.tap(Selector(text: 'Answer'));
      await waitFor(() => !appIsOnScreen, 'the call to hide the app');
      await _expectPaused(db);
      _askPhone('look');

      _askPhone('hang up');
      await waitFor(() => appIsOnScreen, 'the app after the call');
      await _expectRunsToItsSummary($, db);
    },
  );
}

/// Asks run_offline.sh, which reads the log of the phone, for what a test
/// cannot do from inside it.
void _askPhone(String order) => debugPrint('E2E_PHONE $order');

/// Starts the app and a hands-free session on a new list, from its page.
Future<AppDatabase> _startHandsFree(PatrolIntegrationTester $) async {
  SttSimulator.mode = SttSimulator.correct;
  await openApp($);
  final container = ProviderScope.containerOf($.tester.element(homeScreen));
  final actions = container.read(listActionsProvider.notifier);
  const name = 'Mains libres E2E';
  final list = (await actions.createList(name, null)).valueOrNull!;
  for (final (wordA, wordB) in _words) {
    final added = await actions.addConcept(
      listId: list.id,
      wordA: wordA,
      wordB: wordB,
    );
    expect(added.isSuccess, isTrue, reason: wordA);
  }
  await $(find.byKey(ValueKey(WidgetKeys.navTab('lists')))).tap();
  await $(find.text(name)).tap();
  await $(find.byKey(const ValueKey(WidgetKeys.listDetailHandsFree))).tap();
  return container.read(appDatabaseProvider);
}

Future<List<ReviewEventsTableData>> _reviews(AppDatabase db) => (db.select(
  db.reviewEventsTable,
)..where((e) => e.mode.equals(QuizMode.handsFree.name))).get();

Future<int> _answers(AppDatabase db) async => (await _reviews(db)).length;

/// No card is answered for eight seconds: enough for three of them otherwise.
Future<void> _expectPaused(AppDatabase db) async {
  await Future<void>.delayed(const Duration(seconds: 1));
  final before = await _answers(db);
  expect(before, lessThan(_cards), reason: 'the session was already over');
  await Future<void>.delayed(const Duration(seconds: 8));
  expect(await _answers(db), before, reason: 'answered while paused');
}

/// Without a touch: each card is answered once, none is lost or graded twice.
Future<void> _expectRunsToItsSummary(
  PatrolIntegrationTester $,
  AppDatabase db,
) async {
  await $(
    find.byKey(const ValueKey(WidgetKeys.summary)),
  ).waitUntilVisible(timeout: const Duration(minutes: 1));
  final reviews = await _reviews(db);
  expect(reviews.map((r) => (r.variantId, r.direction)).toSet().length, _cards);
  expect(reviews.map((r) => r.rating), List.filled(_cards, 'good'));
}
