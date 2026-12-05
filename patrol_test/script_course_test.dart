import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vocab_kr/core/widget_keys.dart';

import 'helpers/steps.dart';
import 'helpers/test_helpers.dart';

// Niveau 0 (hangul without audio), on a real device: the optional entry on the
// Korean lessons hub, the five clusters and one full practice down to the
// kept best score. Answer correctness is covered by widget tests; this
// scenario proves the flow and its persistence end to end.
const _clusters = [
  'basic-vowels',
  'basic-consonants',
  'aspirated-tense',
  'compound-vowels',
  'final-consonants',
];
const _practised = 'final-consonants';

void main() {
  isolatedPatrolTest(
    'Niveau 0 — the hangul course opens from Lessons and keeps a best score',
    scenarioId:
        'script_course.niveau_0_the_hangul_course_opens_from_lessons_and_keeps_a_best_score',
    timeout: const Timeout(Duration(minutes: 3)),
    config: kFastSettle,
    ($) async {
      final app = Steps($);
      addTearDown(() => cleanupAfterTest($));

      await app.given.signedIn();
      await app.given.theFrenchKoreanStarterCurriculum();

      await app.when.tapsNavTab(NavTab.grammar);
      await $(const ValueKey(WidgetKeys.grammarScriptEntry)).tap();
      await $(const ValueKey(WidgetKeys.screenScriptCourse)).waitUntilVisible();

      for (final id in _clusters) {
        await $(ValueKey(WidgetKeys.scriptCluster(id))).scrollTo();
      }
      await $(ValueKey(WidgetKeys.scriptPractice(_practised))).scrollTo();
      await $(ValueKey(WidgetKeys.scriptPractice(_practised))).tap();
      await $(
        const ValueKey(WidgetKeys.screenScriptPractice),
      ).waitUntilVisible();

      // Twelve exercises: a choice, or for an assembly one chip then Check.
      for (var i = 0; i < 12; i++) {
        final choice = $(ValueKey(WidgetKeys.scriptChoice(0)));
        if (choice.exists) {
          await choice.scrollTo();
          await choice.tap();
        } else {
          await $(ValueKey(WidgetKeys.scriptChip(0))).scrollTo();
          await $(ValueKey(WidgetKeys.scriptChip(0))).tap();
          await $(const ValueKey(WidgetKeys.scriptCheck)).scrollTo();
          await $(const ValueKey(WidgetKeys.scriptCheck)).tap();
        }
        await $(const ValueKey(WidgetKeys.scriptVerdict)).waitUntilVisible();
        await $(const ValueKey(WidgetKeys.scriptNext)).scrollTo();
        await $(const ValueKey(WidgetKeys.scriptNext)).tap();
      }

      await $(const ValueKey(WidgetKeys.scriptResult)).waitUntilVisible();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('script.best.ko.$_practised'), isNotNull);
      await $(const ValueKey(WidgetKeys.scriptDone)).tap();
      await $(const ValueKey(WidgetKeys.screenScriptCourse)).waitUntilVisible();
    },
  );
}
