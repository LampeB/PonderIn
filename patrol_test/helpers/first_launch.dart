import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';
import 'package:ponderin/core/widget_keys.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

/// Waits for the opening of the app, then brings it to Today. On a new install,
/// keeps the languages offered, taps Start and leaves the page it opens (the
/// Path for a Korean learner). Returns whether the first launch screen showed.
Future<bool> reachToday(PatrolIntegrationTester $) async {
  final home = _key(WidgetKeys.screenHome);
  final start = _key(WidgetKeys.firstLaunchStart);
  final deadline = DateTime.now().add(const Duration(minutes: 2));
  while (home.evaluate().isEmpty && start.evaluate().isEmpty) {
    if (DateTime.now().isAfter(deadline)) fail('The app did not open.');
    await $.pump(const Duration(milliseconds: 200));
  }
  final first = start.evaluate().isNotEmpty;
  if (first) {
    await $(start).scrollTo().tap();
    // The starter lists are prepared first.
    await $(
      _key(WidgetKeys.navTab('home')),
    ).waitUntilVisible(timeout: const Duration(minutes: 2));
    await $(_key(WidgetKeys.navTab('home'))).tap();
  }
  await $(home).waitUntilVisible(timeout: const Duration(minutes: 2));
  return first;
}
