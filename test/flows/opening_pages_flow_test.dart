// Layer F — The pages outside the tabs (pond charter, PR 13): the opening and
// its failure, the first launch and the page for an unknown address. In French,
// English and Korean on a small phone with doubled text (UI-09), then their
// names, targets and colours in both themes (UI-05 to UI-07).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ponderin/core/widget_keys.dart';

import '../helpers/cut_texts.dart';
import '../helpers/flow_app.dart';
import '../helpers/rendered_text_contrast.dart';

/// Shows each page in turn and calls [check] on it. The storage refuses the
/// first starter list, which stops the opening; then it has room again.
Future<void> _walk(
  WidgetTester tester, {
  required Map<String, Object> preferences,
  required bool testFont,
  required Future<void> Function(String screen) check,
}) async {
  final storage = FlowStorage();
  await launchFlowApp(
    tester,
    profileId: null,
    preferences: preferences,
    storage: storage,
    testFont: testFont,
  );
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenFirstLaunch));
  await settleFlow(tester);
  await check(WidgetKeys.screenFirstLaunch);

  storage.full = true;
  await tapFlow(tester, byFlowKey(WidgetKeys.firstLaunchStart));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.splashRetry));
  await settleFlow(tester);
  await check(WidgetKeys.screenSplash);

  storage.full = false;
  await tapFlow(tester, byFlowKey(WidgetKeys.splashRetry));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenPath));
  GoRouter.of(tester.element(byFlowKey(WidgetKeys.screenPath))).go('/nowhere');
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenNotFound));
  await settleFlow(tester);
  await check(WidgetKeys.screenNotFound);
  await closeFlowApp(tester);
}

void main() {
  for (final language in ['fr', 'en', 'ko']) {
    testWidgets('the opening pages fit a small phone with doubled text '
        '($language)', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final cut = <String>{};
      await _walk(
        tester,
        preferences: {'locale': language},
        testFont: false,
        check: (screen) async {
          final size = tester.view.physicalSize;
          tester.view.physicalSize = const Size(960, 1704); // 320 × 568 at 3x
          await settleFlow(tester);
          cut.addAll(cutTexts(byFlowKey(screen)));
          // The button at the bottom can be reached.
          final button = find.descendant(
            of: byFlowKey(screen),
            matching: find.byType(FilledButton),
          );
          await tester.ensureVisible(button);
          await settleFlow(tester);
          expect(button.hitTestable(), findsOneWidget, reason: screen);
          tester.view.physicalSize = size;
          await settleFlow(tester);
        },
      );
      expect(cut, isEmpty);
    });
  }

  for (final theme in ['light', 'dark']) {
    testWidgets('the opening pages give every button a name, a 48 dp target '
        'and readable text ($theme theme)', (tester) async {
      final semantics = tester.ensureSemantics();
      await _walk(
        tester,
        preferences: {'settings_theme_mode': theme},
        testFont: true,
        check: (screen) async {
          for (final guideline in [
            labeledTapTargetGuideline,
            androidTapTargetGuideline,
          ]) {
            await expectLater(tester, meetsGuideline(guideline));
          }
          // Not the contrast guideline: under a short text it takes two
          // shades of the water for the ink and its ground.
          final texts = find.descendant(
            of: byFlowKey(screen),
            matching: find.byType(RichText).hitTestable(),
          );
          expect(texts, findsAtLeast(2), reason: screen);
          for (var i = 0; i < texts.evaluate().length; i++) {
            final text = texts.at(i);
            expect(
              await renderedTextContrast(tester, text),
              greaterThanOrEqualTo(4.5),
              reason: tester.widget<RichText>(text).text.toPlainText(),
            );
          }
        },
      );
      semantics.dispose();
    });
  }
}
