// Layer F — Accessibility of the V1 screens: Flutter's guidelines for screen
// reader names, tap target size and text contrast, measured on each main tab
// of the app as it starts, then on the screens a learner opens from them, in
// the light and the dark theme (French). V1-11: every screen passes every
// guideline (UI-05, UI-06, UI-07).
// Measured with the test font of `flutter test`, not the shipped fonts: see
// the launch below.
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/stt_simulator.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/presentation/providers/quiz/quiz_provider.dart';
import 'package:ponderin/presentation/screens/pond/pond_pads.dart';
import 'package:ponderin/presentation/widgets/pond_words.dart';

import '../helpers/flow_app.dart';
import '../helpers/interface_language.dart';

/// Measures the guidelines on the screen on display and records, for
/// [screen], the reason of each one that fails. A screen that scrolls is
/// measured at each height, down to its end: a node off screen is not
/// measured by the guidelines.
Future<void> _measure(
  WidgetTester tester,
  String screen,
  Map<String, String> failures,
) async {
  ScrollPosition? page;
  for (final state in tester.stateList<ScrollableState>(
    find.byType(Scrollable),
  )) {
    final position = state.position;
    if (state.axisDirection != AxisDirection.down ||
        !position.hasContentDimensions ||
        position.maxScrollExtent <= 0) {
      continue;
    }
    if (page == null || position.viewportDimension > page.viewportDimension) {
      page = position;
    }
  }
  for (var step = 0; ; step++) {
    for (final (name, guideline) in [
      ('names', labeledTapTargetGuideline),
      ('size', androidTapTargetGuideline),
      ('contrast', textContrastGuideline),
      ('keyboard', const _KeyboardReachable()),
    ]) {
      final evaluation = await guideline.evaluate(tester);
      if (!evaluation.passed) {
        failures['$screen $name${step == 0 ? '' : ' (scrolled $step)'}'] =
            evaluation.reason!;
      }
    }
    if (page == null || page.pixels >= page.maxScrollExtent) break;
    page.jumpTo(
      (page.pixels + page.viewportDimension * 0.7).clamp(
        0,
        page.maxScrollExtent,
      ),
    );
    await settleFlow(tester);
  }
}

void main() {
  for (final theme in ['light', 'dark']) {
    testWidgets('the main tabs give every button a name, a 48 dp target and '
        'readable text ($theme theme)', (tester) async {
      final semantics = tester.ensureSemantics();
      // The test font (solid glyphs): with the shipped fonts, the contrast
      // guideline's sampling of thin anti-aliased capitals changes between
      // two runs (home "À TON RYTHME" measured 4.04 or passing), so this
      // test measures colours with the test font of `flutter test`.
      await launchFlowApp(
        tester,
        testFont: true,
        preferences: {'settings_theme_mode': theme},
      );
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
      await settleFlow(tester);
      final failures = <String, String>{};
      for (final tab in ['home', 'lists', 'path', 'pond', 'profile']) {
        await tapFlow(tester, byFlowKey(WidgetKeys.navTab(tab)));
        await settleFlow(tester);
        if (tab == 'path') {
          // A locked lesson shows the rows that open its lists (UI-06).
          expect(
            byFlowKey(WidgetKeys.grammarPrerequisiteList('starter-greetings')),
            findsWidgets,
          );
          // The Path opens scrolled to its current lesson: measured from its
          // top, so that Level 0 is too.
          tester
              .state<ScrollableState>(
                find
                    .descendant(
                      of: byFlowKey(WidgetKeys.screenPath),
                      matching: find.byType(Scrollable),
                    )
                    .first,
              )
              .position
              .jumpTo(0);
          await settleFlow(tester);
        }
        await _measure(tester, tab, failures);
      }
      await closeFlowApp(tester);
      // Disposed here: a tear-down runs after the handle check.
      semantics.dispose();

      // UI-05, UI-06 and UI-07 (V1-11).
      expect(failures, isEmpty);
    });
  }

  for (final theme in ['light', 'dark']) {
    testWidgets('the screens opened from the tabs give every button a name, '
        'a 48 dp target and readable text ($theme theme)', (tester) async {
      final semantics = tester.ensureSemantics();
      await launchFlowApp(
        tester,
        testFont: true,
        preferences: {'settings_theme_mode': theme, 'dev_grammar_unlock': true},
      );
      final failures = <String, String>{};
      Future<void> measure(String screen) async {
        await settleFlow(tester);
        await _measure(tester, screen, failures);
      }

      // A list of one's own, its page, the session set-up, a typed question,
      // a wrong then a right answer, and the summary.
      await openNewFlowList(tester, 'Au marché');
      await measure('empty list page');
      await addFlowWord(tester, 'pomme', '사과');
      await measure('list page');
      await tapFlow(tester, byFlowKey(WidgetKeys.listDetailMenu));
      await measure('list menu');
      await tapFlow(tester, byFlowKey(WidgetKeys.listDetailConfigure));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenStartSession));
      // Until the first scroll by hand, the "scroll to continue" cue covers
      // the bottom of the set-up on purpose (recette V1, A3): the text under
      // it is measured once it is gone.
      await tester.drag(
        find
            .descendant(
              of: byFlowKey(WidgetKeys.screenStartSession),
              matching: find.byType(Scrollable),
            )
            .first,
        const Offset(0, -40),
      );
      await measure('session set-up');
      await tapFlow(tester, byFlowKey(WidgetKeys.startQuizType('typing')));
      await tapFlow(
        tester,
        byFlowKey(WidgetKeys.startDirection(QuizDirectionChoice.frToKo.name)),
      );
      await tapFlow(tester, byFlowKey(WidgetKeys.startCount(10)));
      await tapFlow(tester, byFlowKey(WidgetKeys.startSessionStart));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.ecrireInput));
      await measure('write question');
      var wrong = true;
      while (byFlowKey(WidgetKeys.ecrireInput).evaluate().isNotEmpty) {
        await tester.enterText(
          byFlowKey(WidgetKeys.ecrireInput),
          wrong ? 'xyz' : '사과',
        );
        await tapFlow(tester, byFlowKey(WidgetKeys.ecrireValidate));
        await measure(wrong ? 'wrong answer' : 'right answer');
        wrong = false;
        await tapFlow(tester, byFlowKey(WidgetKeys.feedbackContinue));
      }
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
      await measure('summary');
      // Dive, before and after a check.
      await tapFlow(tester, byFlowKey(WidgetKeys.summaryDive));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.diveInput));
      await measure('dive');
      for (final (answer, verdict) in [('xyz', 'wrong'), ('사과', 'right')]) {
        await tester.ensureVisible(byFlowKey(WidgetKeys.diveInput));
        await tester.enterText(byFlowKey(WidgetKeys.diveInput), answer);
        await tapFlow(tester, byFlowKey(WidgetKeys.diveCheck));
        await measure('dive, $verdict check');
      }
      await tapFlow(tester, byFlowKey(WidgetKeys.diveSurface));
      await tapFlow(tester, byFlowKey(WidgetKeys.summaryDone));
      await settleFlow(tester);
      while (byFlowKey(WidgetKeys.screenHome).evaluate().isEmpty &&
          byFlowKey(WidgetKeys.screenLists).evaluate().isEmpty) {
        await tester.binding.handlePopRoute();
        await settleFlow(tester);
      }

      // The same list in the cards mode: a card, turned, then graded.
      await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
      await measure('lists with a list of ones own');
      await scrollListsTo(tester, find.text('Au marché'));
      await tapUncovered(tester, find.text('Au marché'));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
      await tapFlow(tester, byFlowKey(WidgetKeys.listDetailMenu));
      await tapFlow(tester, byFlowKey(WidgetKeys.listDetailConfigure));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenStartSession));
      await tapFlow(
        tester,
        byFlowKey(WidgetKeys.startQuizType(QuizMode.flashcard.name)),
      );
      await tapFlow(
        tester,
        byFlowKey(WidgetKeys.startDirection(QuizDirectionChoice.frToKo.name)),
      );
      await tapFlow(tester, byFlowKey(WidgetKeys.startCount(10)));
      await tapFlow(tester, byFlowKey(WidgetKeys.startSessionStart));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));
      await measure('card question');
      await tapFlow(tester, byFlowKey(WidgetKeys.cartesCard));
      await measure('card answer');
      while (byFlowKey(WidgetKeys.cartesCard).evaluate().isNotEmpty) {
        if (byFlowKey(WidgetKeys.gradeKnew).evaluate().isEmpty) {
          await tapFlow(tester, byFlowKey(WidgetKeys.cartesCard));
        }
        await tapFlow(tester, byFlowKey(WidgetKeys.gradeKnew));
      }
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
      await tapFlow(tester, byFlowKey(WidgetKeys.summaryDone));
      await settleFlow(tester);
      while (byFlowKey(WidgetKeys.screenHome).evaluate().isEmpty &&
          byFlowKey(WidgetKeys.screenLists).evaluate().isEmpty) {
        await tester.binding.handlePopRoute();
        await settleFlow(tester);
      }

      // Aloud, with its answer, then hands-free, playing and paused.
      SttSimulator.mode = SttSimulator.correct;
      addTearDown(() => SttSimulator.mode = '');
      Future<void> start(QuizMode mode) async {
        await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
        await scrollListsTo(tester, find.text('Au marché'));
        await tapUncovered(tester, find.text('Au marché'));
        await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
        await tapFlow(tester, byFlowKey(WidgetKeys.listDetailMenu));
        await tapFlow(tester, byFlowKey(WidgetKeys.listDetailConfigure));
        await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenStartSession));
        await tapFlow(tester, byFlowKey(WidgetKeys.startQuizType(mode.name)));
        await tapFlow(tester, byFlowKey(WidgetKeys.startSessionStart));
      }

      Future<void> leave() async {
        await tapFlow(tester, find.byTooltip(interfaceText('fr', 'v3.quit')));
        await settleFlow(tester);
        while (byFlowKey(WidgetKeys.screenHome).evaluate().isEmpty &&
            byFlowKey(WidgetKeys.screenLists).evaluate().isEmpty) {
          await tester.binding.handlePopRoute();
          await settleFlow(tester);
        }
      }

      await start(QuizMode.voice);
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.micButton));
      await measure('aloud question');
      await tapFlow(tester, byFlowKey(WidgetKeys.voiceReveal));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.feedbackWrong));
      await measure('aloud answer');
      await leave();

      await start(QuizMode.handsFree);
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.hfPause));
      await _measure(tester, 'hands-free question', failures);
      // At once: the simulator answers in less than a second.
      await tester.ensureVisible(byFlowKey(WidgetKeys.hfPause));
      await tester.pump();
      await tester.tap(byFlowKey(WidgetKeys.hfPause));
      await settleFlow(tester);
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.hfResume));
      await measure('hands-free pause');
      await leave();

      // The sessions, the mastered words, a past session, then Me.
      await openFlowSessions(tester);
      await measure('my sessions');
      await tapFlow(tester, byFlowKey(WidgetKeys.sessionsMastered));
      await measure('mastered words');
      await tester.binding.handlePopRoute();
      await settleFlow(tester);
      await tapFlow(tester, find.byType(PondShareBar).first);
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
      await measure('a past session');
      await tapFlow(tester, byFlowKey(WidgetKeys.navTab('profile')));
      await measure('me with a streak');
      await tapFlow(tester, byFlowKey(WidgetKeys.profileStackSize));
      await measure('stack size');
      await tester.binding.handlePopRoute();
      await settleFlow(tester);

      // Both ponds, with a leaf named on the card.
      await tapFlow(tester, byFlowKey(WidgetKeys.navTab('pond')));
      await tapFlow(tester, find.byType(PondPad).first);
      await measure('word pond');
      // The title and its buttons scroll away with the leaves.
      await tester.scrollUntilVisible(
        byFlowKey(WidgetKeys.pondRules),
        -200,
        scrollable: find
            .descendant(
              of: byFlowKey(WidgetKeys.screenPond),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tapFlow(tester, byFlowKey(WidgetKeys.pondRules));
      await tapFlow(tester, find.byType(PondPad).first);
      await measure('grammar pond');

      // The voice settings and the reminders.
      await tapFlow(tester, byFlowKey(WidgetKeys.navTab('profile')));
      await tapFlow(tester, byFlowKey(WidgetKeys.profileTileVoice));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenVoice));
      await measure('voice and listening');
      await tester.binding.handlePopRoute();
      await settleFlow(tester);
      await tapFlow(tester, byFlowKey(WidgetKeys.profileTileNotifications));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenNotifications));
      await measure('reminders');
      await tester.binding.handlePopRoute();
      await settleFlow(tester);

      // A group of Level 0 and its exercise, then a grammar lesson.
      await tapFlow(tester, byFlowKey(WidgetKeys.navTab('path')));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenPath));
      await tapFlow(tester, byFlowKey(WidgetKeys.pathPad('basic-vowels')));
      await measure('a group of letters');
      await tapFlow(tester, byFlowKey(WidgetKeys.pathHangulTable));
      await measure('hangul table');
      await tester.binding.handlePopRoute();
      await settleFlow(tester);
      await tapFlow(
        tester,
        byFlowKey(WidgetKeys.scriptPractice('basic-vowels')),
      );
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenScriptPractice));
      await measure('hangul exercise');
      await answerScriptExercise(tester);
      await measure('hangul verdict');
      await tester.binding.handlePopRoute();
      await settleFlow(tester);
      await tapFlow(tester, byFlowKey(WidgetKeys.pathPad(_ruleId)));
      await measure('a lesson of the path');
      await tapFlow(
        tester,
        byFlowKey(WidgetKeys.grammarRuleOpenLesson(_ruleId)),
      );
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenGrammarLesson));
      await measure('grammar lesson');
      await tapFlow(tester, byFlowKey(WidgetKeys.lessonSummaryOpen));
      // The same cue covers the bottom of a long summary. Then back near the
      // top, where the close button is whole.
      final sheet = find
          .ancestor(
            of: byFlowKey(WidgetKeys.lessonSummary),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.drag(sheet, const Offset(0, -50));
      await tester.drag(sheet, const Offset(0, 40));
      await measure('lesson summary');
      await tester.binding.handlePopRoute();
      await settleFlow(tester);
      while (byFlowKey(WidgetKeys.grammarLessonNext).evaluate().isNotEmpty) {
        await tapFlow(tester, byFlowKey(WidgetKeys.grammarLessonNext));
      }
      await tapFlow(tester, byFlowKey(WidgetKeys.lessonCheckChoice(0)));
      await measure('lesson check');
      await tapFlow(tester, byFlowKey(WidgetKeys.grammarLessonPractice));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenStartSession));
      await measure('set-up of a lesson');
      await tapFlow(tester, byFlowKey(WidgetKeys.startSource));
      await measure('choice of a lesson');
      await closeFlowApp(tester);
      semantics.dispose();

      // UI-05, UI-06 and UI-07 (V1-11).
      expect(failures, isEmpty);
    });
  }
}

const _ruleId = 'particules-sujet-objet-i-ga-eul-reul';

/// Every node a finger can tap is also one the keyboard's Tab key stops on:
/// a node with a tap or long-press action is focusable (UI-08).
class _KeyboardReachable extends AccessibilityGuideline {
  const _KeyboardReachable();

  @override
  String get description => 'Tappable nodes can take the keyboard focus';

  @override
  Evaluation evaluate(WidgetTester tester) {
    var result = const Evaluation.pass();
    void visit(SemanticsNode node) {
      node.visitChildren((child) {
        visit(child);
        return true;
      });
      if (node.isMergedIntoParent ||
          node.isInvisible ||
          node.flagsCollection.isHidden ||
          node.flagsCollection.isTextField) {
        return;
      }
      final data = node.getSemanticsData();
      // A menu's barrier closes with the Escape key: not a Tab stop.
      if (data.hasAction(ui.SemanticsAction.dismiss) ||
          (!data.hasAction(ui.SemanticsAction.tap) &&
              !data.hasAction(ui.SemanticsAction.longPress))) {
        return;
      }
      if (data.flagsCollection.isFocused == ui.Tristate.none) {
        result += Evaluation.fail(
          '$node: a tappable node the keyboard cannot reach.',
        );
      }
    }

    for (final view in tester.binding.renderViews) {
      visit(view.owner!.semanticsOwner!.rootSemanticsNode!);
    }
    return result;
  }
}
