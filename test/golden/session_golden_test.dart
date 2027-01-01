// Layer G — A session in each mode, its summary, the progress it leaves and
// the streak it starts: a list of two words studied with cards, by writing,
// by voice and hands free, then a dive, captured at three sizes in the light
// and the dark theme (features 9, 10, 11, 12, 13, 15, 18 and 23).
import 'package:drift/drift.dart' show Value;
import 'package:fl_chart/fl_chart.dart' show LineChart;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/stt_simulator.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/presentation/screens/pond/pond_pads.dart';
import 'package:ponderin/presentation/widgets/pond_words.dart';

import '../helpers/flow_app.dart';
import '../helpers/golden.dart';

void main() {
  group('a card session runs to its summary, then shows in the '
      'progress and starts the streak', () {
    goldenJourney((camera) async {
      final tester = camera.tester;
      final app = await _launchOnTwoWords(camera);
      await tapFlow(tester, byFlowKey(WidgetKeys.listStudy));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));
      await camera.shot('10-card-question', ready: find.text('pomme'));
      await tester.tap(byFlowKey(WidgetKeys.cartesCard));
      await tester.pump(const Duration(milliseconds: 600));
      await camera.shot('10-card-answer', ready: find.text('사과'));
      await tester.tap(byFlowKey(WidgetKeys.gradeKnew));
      await settleFlow(tester, rounds: 4);
      await answerFlashcards(tester, miss: (shown) => shown == 0);
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
      await _fixSessionTimes(camera, app);
      await camera.shot('09-summary', ready: find.text('3 / 4 corrects'));

      await tapFlow(tester, byFlowKey(WidgetKeys.summaryDone));
      await settleFlow(tester);
      if (byFlowKey(WidgetKeys.screenListDetail).evaluate().isNotEmpty) {
        await tapFlow(tester, byFlowKey(WidgetKeys.listDetailBack));
      }
      await tapFlow(tester, byFlowKey(WidgetKeys.navTab('home')));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
      await camera.shot('15-home-streak', ready: find.text('Au marché'));

      await openFlowSessions(tester);
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenSessions));
      await camera.shot(
        '18-my-sessions',
        ready: find.text('Au marché', skipOffstage: false),
      );
      await tapFlow(tester, byFlowKey(WidgetKeys.sessionsMastered));
      await camera.shot('18-mastered-words', ready: find.byType(LineChart));
      await tester.binding.handlePopRoute();
      await settleFlow(tester);
      await tapFlow(tester, find.text('Au marché'));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
      await camera.shot('18-past-session', ready: find.text('Retour'));

      await tapFlow(tester, byFlowKey(WidgetKeys.navTab('pond')));
      await tester.tap(find.byType(PondPad).at(2));
      await camera.shot('18-pond-words', ready: find.byType(PondWordRow));
      await tapFlow(tester, byFlowKey(WidgetKeys.pondRules));
      await tester.tap(find.byType(PondPad).first);
      await camera.shot('18-pond-rules', ready: find.byType(PondWordRow));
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
      await camera.shot(
        '11-write-question',
        ready: byFlowKey(WidgetKeys.ecrireInput),
      );
      await tapFlow(tester, byFlowKey(WidgetKeys.ecrireValidate));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.feedbackCorrect));
      await camera.shot(
        '11-write-right',
        ready: byFlowKey(WidgetKeys.feedbackCorrect),
      );
      await tapFlow(tester, byFlowKey(WidgetKeys.feedbackContinue));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.ecrireInput));
      await tester.enterText(byFlowKey(WidgetKeys.ecrireInput), 'banane');
      await tapFlow(tester, byFlowKey(WidgetKeys.ecrireValidate));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.feedbackWrong));
      await camera.shot(
        '11-write-wrong',
        ready: byFlowKey(WidgetKeys.feedbackWrong),
      );
    });
  });

  group('a voice session asks its first word, then says what it heard', () {
    goldenJourney((camera) async {
      final tester = camera.tester;
      await _launchOnTwoWords(camera);
      SttSimulator.mode = SttSimulator.correct;
      addTearDown(() => SttSimulator.mode = '');
      await _startMode(camera, 'voice');
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.micButton));
      await camera.shot(
        '12-voice-question',
        ready: byFlowKey(WidgetKeys.micButton),
      );
      await tapFlow(tester, byFlowKey(WidgetKeys.micButton));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.feedbackCorrect));
      await camera.shot(
        '12-voice-answer',
        ready: byFlowKey(WidgetKeys.feedbackCorrect),
      );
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
      await camera.shot(
        '13-hands-free-paused',
        ready: byFlowKey(WidgetKeys.hfResume),
      );
    });
  });

  group('a dive from Today shows the first word of the session to come', () {
    goldenJourney((camera) async {
      final tester = camera.tester;
      await camera.launch();
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.todayDive));
      await tapFlow(tester, byFlowKey(WidgetKeys.todayDive));
      await camera.shot('23-dive', ready: byFlowKey(WidgetKeys.diveInput));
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
    app.db
        .update(app.db.quizSessionsTable)
        .write(
          QuizSessionsTableCompanion(
            durationSeconds: const Value(75),
            // 15 January 2026, 10:00 on the machine's clock: the same day
            // whatever its time zone.
            completedAt: Value(DateTime(2026, 1, 15, 10)),
          ),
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
