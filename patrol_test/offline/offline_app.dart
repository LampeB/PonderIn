// Shared by the offline suite (patrol_test/offline/): the app started with no
// account, and waits that still work while it is hidden.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/main.dart' as app;

/// Named here: run_offline.sh does not go through `patrol test`, which sets it.
const offlineAppId = 'com.lampeb.ponderin.debug';

final homeScreen = find.byKey(const ValueKey(WidgetKeys.screenHome));

bool get appIsOnScreen =>
    WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

Future<void> openApp(PatrolIntegrationTester $) async {
  // Without TEST_MODE, main() takes over the errors, which the test must see.
  final onError = FlutterError.onError;
  unawaited(app.main());
  FlutterError.onError = onError;
  await $(homeScreen).waitUntilVisible(timeout: const Duration(minutes: 2));
}

/// The end of a test kills the app before Android has written what the app just
/// saved: leave it first, as a learner does. Android writes what is pending
/// before the app counts as stopped. Then back on screen: the end of a test
/// needs a frame.
Future<void> leaveAndComeBack(PatrolIntegrationTester $) async {
  await $.platform.mobile.pressHome();
  await waitFor(
    () => WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused,
    'the app to stop',
  );
  await $.platform.mobile.openApp(appId: offlineAppId);
  await waitFor(() => appIsOnScreen, 'the app to come back');
}

/// Polls without pumping: Flutter draws no frame while the app is hidden.
Future<void> waitFor(
  FutureOr<bool> Function() condition,
  String what, {
  int seconds = 20,
}) async {
  final deadline = DateTime.now().add(Duration(seconds: seconds));
  while (!await condition()) {
    if (DateTime.now().isAfter(deadline)) fail('Waited $seconds s for $what.');
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
}
