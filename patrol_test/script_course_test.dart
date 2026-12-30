import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ponderin/core/widget_keys.dart';

import 'helpers/steps.dart';
import 'helpers/test_helpers.dart';

// Niveau 0 (hangul without audio), on a real device: the five optional
// groups at the start of the Path and one full practice down to the kept best
// score. Answer correctness is covered by widget tests; this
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
    'Niveau 0 — the hangul course opens from the Path and keeps a best score',
    timeout: const Timeout(Duration(minutes: 3)),
    config: kFastSettle,
    ($) async {
      final app = Steps($);
      addTearDown(() => cleanupAfterTest($));

      await app.given.appOpen();
      await app.given.theFrenchKoreanStarterCurriculum();

      await app.when.tapsNavTab(NavTab.path);
      // The Path opens on its current lesson, below Level 0.
      await $(
        ValueKey(WidgetKeys.pathPad(_clusters.first)),
      ).scrollTo(scrollDirection: AxisDirection.up);
      for (final id in _clusters) {
        await $(ValueKey(WidgetKeys.pathPad(id))).scrollTo();
        await $(ValueKey(WidgetKeys.pathPad(id))).tap();
        await $(ValueKey(WidgetKeys.scriptCluster(id))).waitUntilVisible();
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
      await $(const ValueKey(WidgetKeys.screenPath)).waitUntilVisible();
    },
  );
}
