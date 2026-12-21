// Layer F — App routes: the real router in PonderInApp never shows the
// sign-in screens in V1 (no account) and shows a translated page for an
// unknown address instead of crashing; the system Back on a tab root returns
// to home, on home it closes the app, and on a stacked screen it returns to
// the previous one (UI-10, V1-25).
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

  // UI-10 (V1-25): the Android Back button on the root of each tab other
  // than home returns to home and never asks the system to close the app.
  testWidgets('system Back on a tab root returns to home', (tester) async {
    await launchFlowApp(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    final systemCalls = _recordSystemCalls(tester);

    const tabs = {
      'lists': WidgetKeys.screenLists,
      'grammar': WidgetKeys.screenGrammar,
      'stats': WidgetKeys.screenStats,
      'profile': WidgetKeys.screenProfile,
    };
    for (final MapEntry(key: tab, value: screen) in tabs.entries) {
      await tapFlow(tester, byFlowKey(WidgetKeys.navTab(tab)));
      await pumpUntilFound(tester, byFlowKey(screen));
      await _systemBack(tester);
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
      expect(byFlowKey(screen), findsNothing, reason: tab);
      expect(systemCalls, isNot(contains('SystemNavigator.pop')), reason: tab);
    }
    await closeFlowApp(tester);
  });

  // UI-10: on home, Back keeps the standard Android behaviour and closes the
  // app (V1-25 adds no confirmation).
  testWidgets('system Back on home closes the app', (tester) async {
    await launchFlowApp(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    final systemCalls = _recordSystemCalls(tester);

    await _systemBack(tester);
    expect(systemCalls, contains('SystemNavigator.pop'));
    await closeFlowApp(tester);
  });

  // UI-10: a stacked screen returns to the screen it was opened from, then
  // the tab root returns to home.
  testWidgets('system Back on a stacked screen returns to the previous one', (
    tester,
  ) async {
    await launchFlowApp(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    final systemCalls = _recordSystemCalls(tester);
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('profile')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenProfile));
    await tapUncovered(tester, byFlowKey(WidgetKeys.profileTileSettings));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenSettings));

    await _systemBack(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenProfile));
    expect(byFlowKey(WidgetKeys.screenSettings), findsNothing);

    await _systemBack(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    expect(systemCalls, isNot(contains('SystemNavigator.pop')));
    await closeFlowApp(tester);
  });
}

/// Records the methods the app sends to the platform, such as
/// `SystemNavigator.pop`, the request to close the app.
List<String> _recordSystemCalls(WidgetTester tester) {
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
  return systemCalls;
}

/// The Android Back button, as the system sends it to the app.
Future<void> _systemBack(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await settleFlow(tester);
}
