// Layer F — App routes: the real router in PonderinApp keeps a signed-out
// learner on the public screens and shows a page for an unknown address
// instead of crashing.
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:vocab_kr/core/widget_keys.dart';

import '../helpers/flow_app.dart';

GoRouter _router(WidgetTester tester, String screenKey) =>
    GoRouter.of(tester.element(byFlowKey(screenKey)));

void main() {
  testWidgets('a signed-out learner lands on Welcome and cannot open a '
      'private screen', (tester) async {
    await launchFlowApp(tester, signedIn: false);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenWelcome));

    _router(tester, WidgetKeys.screenWelcome).go('/stats');
    await settleFlow(tester);
    expect(byFlowKey(WidgetKeys.screenStats), findsNothing);
    expect(byFlowKey(WidgetKeys.screenWelcome), findsOneWidget);
    await closeFlowApp(tester);
  });

  testWidgets('an unknown address shows the not-found page', (tester) async {
    await launchFlowApp(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));

    _router(tester, WidgetKeys.screenHome).go('/nowhere');
    await settleFlow(tester);
    // Current behaviour, not the target: the page is not translated and shows
    // the raw router error (recorded in the test plan's known defects).
    expect(find.textContaining('Page not found'), findsOneWidget);
    await closeFlowApp(tester);
  });
}
