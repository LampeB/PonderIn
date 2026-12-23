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
  unawaited(app.main());
  await $(homeScreen).waitUntilVisible(timeout: const Duration(minutes: 2));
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
