import 'package:flutter_test/flutter_test.dart';

import 'helpers/steps.dart';
import 'helpers/test_helpers.dart';

// Today starts a session in one tap and opens the lessons.

const _list = 'E2E Today List';

void main() {
  isolatedPatrolTest(
    'Today — one tap studies the list, with cards to turn',
    timeout: const Timeout(Duration(minutes: 3)),
    config: kFastSettle,
    ($) async {
      final app = Steps($);
      addTearDown(() => cleanupAfterTest($));

      await app.given.appOpen();
      await app.given.aCleanSlate();
      await app.given.aListWithOneWord(
        name: _list,
        french: 'bonjour',
        korean: '안녕',
      );

      await app.then.onScreen(Screen.home);
      await app.then.seesText(_list);
      await app.when.startsTodaysSession();
      await app.when.answersEachCardAsKnown();
      await app.then.sessionScoreIs(percent: 100);
    },
  );

  isolatedPatrolTest(
    'Today — the current lesson opens the grammar hub',
    timeout: const Timeout(Duration(minutes: 3)),
    config: kFastSettle,
    ($) async {
      final app = Steps($);
      addTearDown(() => cleanupAfterTest($));

      await app.given.appOpen();
      await app.given.aCleanSlate();

      await app.then.onScreen(Screen.home);
      await app.when.opensTodaysLesson();
      await app.then.onScreen(Screen.grammar);
    },
  );
}
