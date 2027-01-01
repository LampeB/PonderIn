// Layer G — The Path: its lily pads, a lesson opened from it (an example, its
// summary, a check and the set-up of its exercises), a group of Level 0, the
// hangul table and an exercise, captured at three sizes in the light and the
// dark theme (features 16 and 17).
import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/presentation/screens/script/script_practice_screen.dart';

import '../helpers/flow_app.dart';
import '../helpers/golden.dart';

/// A lesson of the French → Korean path, opened without its vocabulary
/// (the developer unlock of the lessons, as in the flows).
const _ruleId = 'particules-sujet-objet-i-ga-eul-reul';
const _group = 'basic-vowels';

/// A practice that starts with a choice answered wrong by the first one.
const _seed = 21;

void main() {
  group('the Path opens a grammar lesson, Level 0 and its hangul '
      'table', () {
    goldenJourney((camera) async {
      final tester = camera.tester;
      await camera.launch(preferences: {'dev_grammar_unlock': true});
      await tapFlow(tester, byFlowKey(WidgetKeys.navTab('path')));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenPath));
      await camera.shot(
        '16-path',
        ready: byFlowKey(
          WidgetKeys.grammarRuleCard('particule-theme-eun-neun'),
        ),
      );

      await tapFlow(tester, byFlowKey(WidgetKeys.pathPad(_ruleId)));
      await tapFlow(
        tester,
        byFlowKey(WidgetKeys.grammarRuleOpenLesson(_ruleId)),
      );
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenGrammarLesson));
      await camera.shot(
        '16-lesson',
        ready: byFlowKey(WidgetKeys.grammarLessonNext),
      );
      await tapFlow(
        tester,
        find.descendant(
          of: byFlowKey(WidgetKeys.screenGrammarLesson),
          matching: find.text('Voir le détail'),
        ),
      );
      await camera.shot('16-lesson-example', ready: find.byType(BottomSheet));
      await tester.binding.handlePopRoute();
      await settleFlow(tester);
      await tapFlow(tester, byFlowKey(WidgetKeys.lessonSummaryOpen));
      await camera.shot(
        '16-lesson-summary',
        ready: byFlowKey(WidgetKeys.lessonSummary),
      );
      await tester.binding.handlePopRoute();
      await settleFlow(tester);
      while (byFlowKey(WidgetKeys.grammarLessonNext).evaluate().isNotEmpty) {
        await tapFlow(tester, byFlowKey(WidgetKeys.grammarLessonNext));
      }
      // The last check, answered wrong: the right answer is the second one.
      await tapFlow(tester, byFlowKey(WidgetKeys.lessonCheckChoice(0)));
      await camera.shot(
        '16-lesson-check',
        ready: byFlowKey(WidgetKeys.lessonCheckVerdict),
      );
      await tapFlow(tester, byFlowKey(WidgetKeys.grammarLessonPractice));
      await camera.shot(
        '16-prepare-lesson',
        ready: byFlowKey(WidgetKeys.startSessionStart),
      );
      await tester.binding.handlePopRoute();
      await settleFlow(tester);
      await tester.binding.handlePopRoute();
      await settleFlow(tester);

      await tapFlow(tester, byFlowKey(WidgetKeys.pathPad(_group)));
      await camera.shot(
        '17-hangul-group',
        ready: byFlowKey(WidgetKeys.scriptCluster(_group)),
      );
      await tapFlow(tester, byFlowKey(WidgetKeys.pathHangulTable));
      await camera.shot(
        '17-hangul-table',
        ready: byFlowKey(WidgetKeys.scriptLettersSheet),
      );
      await tester.binding.handlePopRoute();
      await settleFlow(tester);
    });
  });

  group('a hangul exercise', () {
    goldenJourney((camera) async {
      final tester = camera.tester;
      await camera.launch();
      await tapFlow(tester, byFlowKey(WidgetKeys.navTab('path')));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenPath));
      // No word is known yet: the first lesson is closed.
      await camera.shot(
        '16-path-closed',
        ready: byFlowKey(
          WidgetKeys.grammarRuleClosedLesson('particule-theme-eun-neun'),
        ),
      );
      // The route draws its exercises at random: open the screen with a seed.
      unawaited(
        Navigator.of(tester.element(byFlowKey(WidgetKeys.screenPath))).push(
          MaterialPageRoute<void>(
            builder: (_) => const ScriptPracticeScreen(
              lang: 'ko',
              clusterId: _group,
              seed: _seed,
            ),
          ),
        ),
      );
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenScriptPractice));
      await camera.shot(
        '17-hangul-exercise',
        ready: byFlowKey(WidgetKeys.scriptChoice(0)),
      );
      await tapFlow(tester, byFlowKey(WidgetKeys.scriptChoice(0)));
      await camera.shot(
        '17-hangul-verdict',
        ready: byFlowKey(WidgetKeys.scriptVerdict),
      );
    });
  });
}
