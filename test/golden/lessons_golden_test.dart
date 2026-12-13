// Layer G — Grammar lessons and the Hangul course: the lessons tab, a lesson
// opened from it and the Level 0 course, captured at three sizes in the
// light and the dark theme (features 16 and 17).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/widget_keys.dart';

import '../helpers/flow_app.dart';
import '../helpers/golden.dart';

/// A lesson of the French → Korean path, opened without its vocabulary
/// (the developer unlock of the lessons, as in the flows).
const _ruleId = 'particules-sujet-objet-i-ga-eul-reul';

void main() {
  group('the lessons tab opens a grammar lesson and the Hangul '
      'course', () {
    goldenJourney((camera) async {
      final tester = camera.tester;
      await camera.launch(preferences: {'dev_grammar_unlock': true});
      await tapFlow(tester, byFlowKey(WidgetKeys.navTab('grammar')));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenGrammar));
      await camera.shot(
        '16-lessons',
        ready: byFlowKey(WidgetKeys.grammarScriptEntry),
      );

      await tester.scrollUntilVisible(
        byFlowKey(WidgetKeys.grammarRuleOpenLesson(_ruleId)),
        300,
        scrollable: find
            .descendant(
              of: byFlowKey(WidgetKeys.screenGrammar),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tapFlow(
        tester,
        byFlowKey(WidgetKeys.grammarRuleOpenLesson(_ruleId)),
      );
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenGrammarLesson));
      await camera.shot(
        '16-lesson',
        ready: find.textContaining('Les particules de sujet'),
      );
      await tester.binding.handlePopRoute();
      await settleFlow(tester);

      await tester.scrollUntilVisible(
        byFlowKey(WidgetKeys.grammarScriptEntry),
        -300,
        scrollable: find
            .descendant(
              of: byFlowKey(WidgetKeys.screenGrammar),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tapFlow(
        tester,
        find
            .descendant(
              of: byFlowKey(WidgetKeys.grammarScriptEntry),
              matching: find.byType(Text),
            )
            .first,
      );
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenScriptCourse));
      await camera.shot(
        '17-hangul-course',
        ready: find.text('Voyelles de base'),
      );
    });
  });
}
