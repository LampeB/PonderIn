// Layer F — App routes: the real router in PonderInApp never shows the
// sign-in screens in V1 (no account) and shows a translated page for an
// unknown address instead of crashing; the system Back on a tab root still closes the app
// (known defect, V1-25).
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ponderin/core/widget_keys.dart';

import '../helpers/flow_app.dart';

GoRouter _router(WidgetTester tester, String screenKey) =>
    GoRouter.of(tester.element(byFlowKey(screenKey)));

void main() {
  testWidgets('with no account, the sign-in screens are never shown and '
      'every screen opens', (tester) async {
    await launchFlowApp(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));

    _router(tester, WidgetKeys.screenHome).go('/welcome');
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    expect(byFlowKey(WidgetKeys.screenWelcome), findsNothing);

    _router(tester, WidgetKeys.screenHome).go('/stats');
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenStats));
    await closeFlowApp(tester);
  });

  testWidgets('an unknown address shows the not-found page', (tester) async {
    await launchFlowApp(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));

    _router(tester, WidgetKeys.screenHome).go('/nowhere');
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenNotFound));
    // UI-11 (V1-06): the page speaks the interface language and never shows
    // the router's raw error.
    expect(find.text("Cette page n'existe pas."), findsOneWidget);
    expect(find.textContaining('Page not found'), findsNothing);
    expect(find.textContaining('/nowhere'), findsNothing);

    // Its button leads back to the home screen.
    await tapFlow(tester, byFlowKey(WidgetKeys.notFoundHome));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    expect(byFlowKey(WidgetKeys.screenNotFound), findsNothing);
    await closeFlowApp(tester);
  });

  // UI-10, current behaviour (V1-25): the Android Back button on the root of
  // a tab, here Lists, asks the system to close the app instead of going back
  // to home. With V1-25 it must stay in the app on the home tab.
  testWidgets('system Back on a tab root closes the app (known defect)', (
    tester,
  ) async {
    await launchFlowApp(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenLists));

    final systemCalls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        systemCalls.add(call.method);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tester.binding.handlePopRoute();
    await settleFlow(tester);
    expect(systemCalls, contains('SystemNavigator.pop'));
    await closeFlowApp(tester);
  });
}
