// Layer F — Accessibility of the main tabs: Flutter's guidelines for screen
// reader names, tap target size and text contrast, measured on each tab of
// the app as it starts (light theme, French).
//
// Known defects, recorded and not fixed here (V1-11): every tab has tappable
// nodes without a screen-reader name, the home avatar and the lesson
// progress bars are smaller than 48 dp, and texts of Lists, Statistics and
// Profile fall under the contrast ratio. When V1-11 lands, each tab must pass
// every guideline. Measured with the fonts the app ships (V1-07): the small
// thin capitals of Statistics ("MOTS MAÎTRISÉS", Space Mono 10 px) fail
// there, not with the test font of `flutter test`.
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/widget_keys.dart';

import '../helpers/flow_app.dart';

void main() {
  testWidgets('the main tabs still miss screen-reader names, tap sizes and '
      'contrast (known defects)', (tester) async {
    final semantics = tester.ensureSemantics();
    await launchFlowApp(tester);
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
      'stats': {'names', 'contrast'},
      'profile': {'names', 'contrast'},
    });
  });
}
