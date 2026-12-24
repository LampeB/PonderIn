import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/core/errors/failure.dart';
import 'reset_app.dart';
import 'package:ponderin/main.dart' as app;
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';

bool _scenarioStarted = false;

/// All E2E scenarios must use this wrapper. Android Test Orchestrator must
/// provide a fresh process for each scenario; [prepare] then resets the data
/// the previous scenario left (the system no longer wipes it). The scenarios
/// of accounts/ (outside V1) also prepare their server account there.
void isolatedPatrolTest(
  String description,
  Future<void> Function(PatrolIntegrationTester) body, {
  Future<void> Function() prepare = resetLocalData,
  Timeout timeout = const Timeout(Duration(minutes: 3)),
  PatrolTesterConfig config = const PatrolTesterConfig(printLogs: true),
}) {
  patrolTest(
    description,
    ($) async {
      if (_scenarioStarted) {
        throw StateError(
          'E2E requires a fresh process per scenario. Use Patrol with Android Test Orchestrator.',
        );
      }
      _scenarioStarted = true;
      final ready = await $.tester.runAsync(() async {
        await prepare().timeout(const Duration(seconds: 90));
        return true;
      });
      if (ready != true) throw StateError('E2E baseline preparation failed.');
      await body($);
    },
    timeout: timeout,
    config: config,
  );
}

/// Opens the app and waits for its home screen: V1 has no welcome or sign-in
/// screen. The first start creates the local profile.
Future<void> launchApp(PatrolIntegrationTester $) async {
  unawaited(app.main());
  await $(
    find.byKey(const ValueKey(WidgetKeys.screenHome)),
  ).waitUntilVisible(timeout: const Duration(minutes: 2));
}

/// Deletes all lists named [name] via Riverpod (bypasses the UI).
Future<void> deleteListsByName(PatrolIntegrationTester $, String name) =>
    _deleteLists($, (l) => l.name == name);

/// Deletes EVERY list via Riverpod (bypasses the UI).
Future<void> deleteAllLists(PatrolIntegrationTester $) =>
    _deleteLists($, (_) => true);

/// Cleanup must not hide the original test failure; the next test resets first.
Future<void> cleanupAfterTest(PatrolIntegrationTester $) async {
  try {
    await deleteAllLists($).timeout(const Duration(seconds: 20));
  } catch (_) {
    debugPrint('E2E teardown incomplete; next scenario performs a full reset.');
  }
}

/// Shared core: deletes the lists matching [where] through the provider layer.
Future<void> _deleteLists(
  PatrolIntegrationTester $,
  bool Function(dynamic list) where,
) async {
  final context = $.tester.element(find.byType(MaterialApp));
  final container = ProviderScope.containerOf(context);
  final lists = await container
      .read(myListsProvider.future)
      .timeout(const Duration(seconds: 15));
  for (final list in lists.where(where)) {
    final result = await container
        .read(listActionsProvider.notifier)
        .deleteList(list.id)
        .timeout(const Duration(seconds: 15));
    if (!result.isSuccess) {
      throw StateError('Could not remove E2E list ${list.id}.');
    }
  }
  container.invalidate(myListsProvider);
  final remaining = await container
      .read(myListsProvider.future)
      .timeout(const Duration(seconds: 15));
  if (remaining.any(where)) throw StateError('E2E lists remain after cleanup.');
  await $.pump(const Duration(milliseconds: 500));
}
