// Layer G — A session in each mode, its summary, the progress it leaves and
// the streak it starts: a list of two words studied with cards, by writing,
// by voice and hands free, captured at three sizes in the light and the dark
// theme (features 9, 10, 11, 12, 13, 15 and 18).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/stt_simulator.dart';
import 'package:ponderin/core/widget_keys.dart';

import '../helpers/flow_app.dart';
import '../helpers/golden.dart';

void main() {
  group('a card session runs to its summary, then shows in the '
      'progress and starts the streak', () {
    goldenJourney((camera) async {
      final tester = camera.tester;
      final app = await _launchOnTwoWords(camera);
      await tapFlow(tester, find.text('Pratique libre'));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));
      await camera.shot('10-card-question');
      await tester.tap(byFlowKey(WidgetKeys.cartesCard));
      await tester.pump(const Duration(milliseconds: 600));
      await camera.shot('10-card-answer');
      await tester.tap(byFlowKey(WidgetKeys.gradeKnew));
      await settleFlow(tester, rounds: 4);
      await answerFlashcards(tester, miss: (shown) => shown == 0);
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
      await _fixSessionTimes(camera, app);
      await camera.shot('09-summary');

      await tapFlow(tester, byFlowKey(WidgetKeys.summaryDone));
      await settleFlow(tester);
      if (byFlowKey(WidgetKeys.screenListDetail).evaluate().isNotEmpty) {
        await tapFlow(tester, byFlowKey(WidgetKeys.listDetailBack));
      }
      await tapFlow(tester, byFlowKey(WidgetKeys.navTab('home')));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
      await camera.shot('15-home-streak');

      await tapFlow(tester, byFlowKey(WidgetKeys.navTab('stats')));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenStats));
      await camera.shot('18-progress');
    });
  });

  group('a written session shows the question, a wrong answer and '
      'a right one', () {
    goldenJourney((camera) async {
      final tester = camera.tester;
      await _launchOnTwoWords(camera);
      await _startMode(camera, 'typing');
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.ecrireInput));
      await tester.enterText(
        byFlowKey(WidgetKeys.ecrireInput),
        _answerFor(tester),
      );
      await camera.shot('11-write-question');
      await tapFlow(tester, byFlowKey(WidgetKeys.ecrireValidate));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.feedbackCorrect));
      await camera.shot('11-write-right');
      await tapFlow(tester, byFlowKey(WidgetKeys.feedbackContinue));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.ecrireInput));
      await tester.enterText(byFlowKey(WidgetKeys.ecrireInput), 'banane');
      await tapFlow(tester, byFlowKey(WidgetKeys.ecrireValidate));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.feedbackWrong));
      await camera.shot('11-write-wrong');
    });
  });

  group('a voice session asks its first word', () {
    goldenJourney((camera) async {
      final tester = camera.tester;
      await _launchOnTwoWords(camera);
      SttSimulator.mode = SttSimulator.correct;
      addTearDown(() => SttSimulator.mode = '');
      await _startMode(camera, 'voice');
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.micButton));
      await camera.shot('12-voice-question');
    });
  });

  group('a hands-free session pauses', () {
    goldenJourney((camera) async {
      final tester = camera.tester;
      await _launchOnTwoWords(camera);
      SttSimulator.mode = SttSimulator.correct;
      addTearDown(() => SttSimulator.mode = '');
      await _startMode(camera, 'handsFree');
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.hfPause));
      // Paused on its first card, before the simulator answers it.
      await tester.tap(byFlowKey(WidgetKeys.hfPause));
      await settleFlow(tester);
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.hfResume));
      await camera.shot('13-hands-free-paused');
    });
  });
}

/// Launches the app on a new list of two words, open on its page.
Future<FlowApp> _launchOnTwoWords(GoldenCamera camera) async {
  final tester = camera.tester;
  final app = await camera.launch(resized: false);
  await openNewFlowList(tester, 'Au marché');
  await addFlowWord(tester, 'pomme', '사과');
  await addFlowWord(tester, 'poire', '배');
  camera.resize();
  await settleFlow(tester);
  return app;
}

/// Opens the session set-up of the open list and starts [mode] in both
/// directions.
Future<void> _startMode(GoldenCamera camera, String mode) async {
  final tester = camera.tester;
  if (byFlowKey(WidgetKeys.screenStartSession).evaluate().isEmpty) {
    await tapFlow(tester, byFlowKey(WidgetKeys.listDetailMenu));
    await tapFlow(tester, byFlowKey(WidgetKeys.listDetailConfigure));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenStartSession));
  }
  final scrollable = find
      .descendant(
        of: byFlowKey(WidgetKeys.screenStartSession),
        matching: find.byType(Scrollable),
      )
      .first;
  await tester.scrollUntilVisible(
    byFlowKey(WidgetKeys.startQuizType(mode)),
    200,
    scrollable: scrollable,
  );
  await tapFlow(tester, byFlowKey(WidgetKeys.startQuizType(mode)));
  await tapFlow(tester, find.text('Les deux sens'));
  final count = byFlowKey(WidgetKeys.startCount(10));
  if (count.evaluate().isNotEmpty) await tapFlow(tester, count);
  await tapFlow(tester, byFlowKey(WidgetKeys.startSessionStart));
}

/// The session just finished took a real, varying time and happened today:
/// give it a fixed length and date, so its summary and history show the
/// same text on every run.
Future<void> _fixSessionTimes(GoldenCamera camera, FlowApp app) async {
  await whileFlowSettles(
    camera.tester,
    app.db.customUpdate(
      // 15 January 2026, 10:00 UTC: the same day in every time zone of
      // the runners. Drift stores a date as seconds since 1970.
      'UPDATE quiz_sessions SET duration_seconds = 75, '
      'completed_at = 1768471200',
      updates: {app.db.quizSessionsTable},
    ),
  );
}

/// The right answer to the prompt on screen.
String _answerFor(WidgetTester tester) {
  final prompt = find
      .byType(Text)
      .evaluate()
      .map((element) => (element.widget as Text).data)
      .whereType<String>()
      .firstWhere(_pairs.containsKey);
  return _pairs[prompt]!;
}

const _pairs = {'pomme': '사과', 'poire': '배', '사과': 'pomme', '배': 'poire'};
