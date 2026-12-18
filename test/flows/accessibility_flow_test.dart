// Layer F — Accessibility of the main tabs: Flutter's guidelines for screen
// reader names, tap target size and text contrast, measured on each tab of
// the app as it starts (light theme, French).
//
// Known defects, recorded and not fixed here (V1-11): every tab has tappable
// nodes without a screen-reader name, the home avatar and the lesson
// progress bars are smaller than 48 dp, and two texts fall just under the
// contrast ratio. When V1-11 lands, each tab must pass every guideline.
// Measured with the test font of `flutter test`, not the shipped fonts: see
// the launch below.
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/widget_keys.dart';

import '../helpers/flow_app.dart';

void main() {
  testWidgets('the main tabs still miss screen-reader names, tap sizes and '
      'contrast (known defects)', (tester) async {
    final semantics = tester.ensureSemantics();
    // The test font (solid glyphs): with the shipped fonts, the contrast
    // guideline's sampling of thin anti-aliased capitals changes between two
    // runs (home "À TON RYTHME" measured 4.04 or passing), so this test
    // measures colours with the test font of `flutter test`.
    await launchFlowApp(tester, testFont: true);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    await settleFlow(tester);
    final failing = <String, Set<String>>{};
    for (final tab in ['home', 'lists', 'grammar', 'stats', 'profile']) {
      await tapFlow(tester, byFlowKey(WidgetKeys.navTab(tab)));
      await settleFlow(tester);
      for (final (name, guideline) in [
        ('names', labeledTapTargetGuideline),
        ('size', androidTapTargetGuideline),
        ('contrast', textContrastGuideline),
      ]) {
        final evaluation = await guideline.evaluate(tester);
        if (!evaluation.passed) failing.putIfAbsent(tab, () => {}).add(name);
      }
    }
    await closeFlowApp(tester);
    // Disposed here: a tear-down runs after the handle check.
    semantics.dispose();

    // UI-05, UI-06 and UI-07, current behaviour (V1-11).
    expect(failing, {
      'home': {'names', 'size'},
      'lists': {'names', 'contrast'},
      'grammar': {'names', 'size'},
      'stats': {'names'},
      'profile': {'names', 'contrast'},
    });
  });
}
