// Layer E — V1 with no network on a real Android system: a fresh install opens,
// a whole journey works, and everything is still there when the app opens
// again. The same journey, with the network on, must ask nothing of it.
// tool/e2e/run_offline.sh runs these tests: it cuts the network, puts the file
// to import on the phone, and counts what the app sends, Dart and native code
// alike (docs/tests/offline-proof.md).
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'offline_app.dart';

const _list = 'Au café E2E';
const _words = [('café', '커피'), ('thé', '차')];

/// patrol_test/offline/imported_list.json, in the Downloads of the phone.
const _importedFile = 'imported_list.json';
const _importedList = 'Au marché E2E';

/// The app runs without TEST_MODE here: some of its animations never end.
const _config = PatrolTesterConfig(settleTimeout: Duration(seconds: 2));

/// Written by the journey, read by the test that opens the app again.
const _studiedKey = 'e2e_no_network_studied';

void main() {
  // OFF-01.
  patrolTest(
    'a first launch and a whole journey work with no network',
    config: _config,
    timeout: const Timeout(Duration(minutes: 8)),
    ($) async {
      expect(await Connectivity().checkConnectivity(), [
        ConnectivityResult.none,
      ]);
      await _journey($);
    },
  );

  // LIFE-01 to LIFE-04.
  patrolTest(
    'what was made with no network is there when the app opens again',
    config: _config,
    timeout: const Timeout(Duration(minutes: 5)),
    ($) async {
      expect(await openApp($), isFalse, reason: 'the first launch screen');
      final db = _database($);
      final prefs = await SharedPreferences.getInstance();
      expect(jsonEncode(await _studied(db)), prefs.getString(_studiedKey));
      expect(
        Theme.of($.tester.element(homeScreen)).brightness,
        Brightness.dark,
      );

      await _openTab($, 'lists', WidgetKeys.screenLists);
      await $(find.text(_importedList)).waitUntilVisible();
      await $(find.text(_list)).tap();
      for (final (french, korean) in _words) {
        await $(find.text(french)).waitUntilVisible();
        await $(find.text(korean)).waitUntilVisible();
      }
      await _byKey($, WidgetKeys.listDetailBack).tap();
      await _expectInHistory($);
    },
  );

  // OFF-05: run_offline.sh fails this test when the app sent anything.
  patrolTest(
    'a whole journey with the network on asks nothing of it',
    config: _config,
    timeout: const Timeout(Duration(minutes: 8)),
    ($) async {
      expect(
        await Connectivity().checkConnectivity(),
        isNot(contains(ConnectivityResult.none)),
      );
      await _journey($);
      // The app closes with the test: leave it the time to ask something late.
      await Future<void>.delayed(const Duration(seconds: 10));
    },
  );
}

/// A new install to its home screen and starter lists, a new list, a flashcard
/// session, the history, a file import and a setting, all by touch.
Future<void> _journey(PatrolIntegrationTester $) async {
  expect(await openApp($), isTrue, reason: 'the first launch screen');
  final db = _database($);
  await waitFor(
    () async => (await db.select(db.vocabularyListsTable).get()).isNotEmpty,
    'the starter lists',
  );

  await _openTab($, 'lists', WidgetKeys.screenLists);
  await _byKey($, WidgetKeys.listsFab).tap();
  await _byKey($, WidgetKeys.listNameField).enterText(_list);
  await _byKey($, WidgetKeys.listNameConfirm).tap();
  await $(find.text(_list)).tap();
  for (final (french, korean) in _words) {
    await _byKey($, WidgetKeys.listDetailAddWord).tap();
    await _byKey($, WidgetKeys.addWordFr).enterText(french);
    await _byKey($, WidgetKeys.addWordKo).enterText(korean);
    await _byKey($, WidgetKeys.addWordConfirm).tap();
    await $(find.text(korean)).waitUntilVisible();
  }

  await $(find.byKey(const ValueKey(WidgetKeys.listStudy))).tap();
  await _answerFlashcards($);
  final studied = await _studied(db);
  expect(studied, hasLength(2 * _words.length)); // both directions
  expect(studied.values, everyElement(isNotNull));
  await _byKey($, WidgetKeys.summaryDone).tap();
  await _byKey($, WidgetKeys.listDetailBack).tap();

  await _importFile($);
  await _expectInHistory($);

  await _openTab($, 'profile', WidgetKeys.screenProfile);
  await $(find.text('Sombre')).scrollTo().tap();

  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(_studiedKey, jsonEncode(studied));
  await leaveAndComeBack($);
}

PatrolFinder _byKey(PatrolIntegrationTester $, String key) =>
    $(find.byKey(ValueKey(key)));

Future<void> _openTab(
  PatrolIntegrationTester $,
  String tab,
  String screen,
) async {
  await _byKey($, WidgetKeys.navTab(tab)).tap();
  await _byKey($, screen).waitUntilVisible();
}

AppDatabase _database(PatrolIntegrationTester $) => ProviderScope.containerOf(
  $.tester.element(homeScreen),
).read(appDatabaseProvider);

/// The next review of each card studied so far.
Future<Map<String, String?>> _studied(AppDatabase db) async {
  final rows = await db.select(db.variantProgressTable).get();
  rows.sort((a, b) => a.id.compareTo(b.id));
  return {for (final row in rows) row.id: row.nextReview?.toIso8601String()};
}

/// The list asks each word both ways.
Future<void> _answerFlashcards(PatrolIntegrationTester $) async {
  for (var card = 0; card < 2 * _words.length; card++) {
    await _byKey($, WidgetKeys.cartesCard).tap();
    await _byKey($, WidgetKeys.gradeKnew).tap();
  }
  await _byKey($, WidgetKeys.summary).waitUntilVisible();
}

/// The session of the journey is in My sessions.
Future<void> _expectInHistory(PatrolIntegrationTester $) async {
  await _openTab($, 'profile', WidgetKeys.screenProfile);
  await _byKey($, WidgetKeys.profileTileSessions).scrollTo().tap();
  await _byKey($, WidgetKeys.screenSessions).waitUntilVisible();
  await $(find.text(_list)).scrollTo();
  await $(find.text(_list)).waitUntilVisible();
}

/// Imports the file through the file app of Android.
Future<void> _importFile(PatrolIntegrationTester $) async {
  await _byKey($, WidgetKeys.listsImport).tap();
  await waitFor(() => !appIsOnScreen, 'the file app to open');

  // It opens on the last folder used, or on the recent files.
  final file = AndroidSelector(text: _importedFile);
  final folders = AndroidSelector(contentDescription: 'Show roots');
  final downloads = AndroidSelector(text: 'Downloads');
  Future<bool> shown(AndroidSelector view) async =>
      (await $.platform.android.getNativeViews(view)).roots.isNotEmpty;
  await waitFor(() async => await shown(file) || await shown(folders), 'files');
  if (!await shown(file)) {
    await $.platform.android.tap(folders);
    await $.platform.android.tap(downloads);
  }
  await $.platform.android.tap(file);

  await waitFor(() => appIsOnScreen, 'the app to come back');
  await $(find.textContaining('"$_importedList" importée')).waitUntilVisible();
}
