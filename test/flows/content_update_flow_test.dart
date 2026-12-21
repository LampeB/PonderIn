// Layer F — Updated starter content: a new release of the app ships a new
// version of the bundled starter content (a word added to a starter list,
// and corrected forms of two words, with the registry `version` raised). The
// learner had already rewritten one of those words and deleted the other.
//
// The starter seeder records the content version each pair was seeded with
// (`StarterSeeder.contentVersionKeyFor`): a release with a higher version
// tops the pair up once more (LIFE-14), without overwriting what the learner
// changed (LIFE-15). The same version on relaunch changes nothing.
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter/widgets.dart' show Scrollable;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/data/seed/starter_seeder.dart';

import '../helpers/flow_app.dart';

void main() {
  testWidgets('a relaunch with the same content version changes nothing', (
    tester,
  ) async {
    var app = await _learnerChangesGreetings(tester);
    final before = await _frenchWords(app);

    app = await relaunchFlowApp(tester, app);
    await _openGreetings(tester);
    // Leave the seeder the time it takes in the second test to add its word.
    for (var i = 0; i < 10; i++) {
      await settleFlow(tester);
    }

    // Checked in the database: the list builds its rows lazily, so the
    // screen cannot show the absence of a word at its end.
    expect(await _frenchWords(app), before);
    expect(find.text(_rewritten), findsNothing);
    expect(find.text(_deleted), findsNothing);
    await closeFlowApp(tester);
  });

  testWidgets('a new content version adds its new word and keeps the words '
      'the learner rewrote or deleted', (tester) async {
    var app = await _learnerChangesGreetings(tester);
    final before = await _frenchWords(app);
    expect(before, contains(_learnerForm));
    expect(before, isNot(contains(_rewritten)));
    expect(before, isNot(contains(_deleted)));
    final versionKey = StarterSeeder.contentVersionKeyFor(
      flowUserId,
      'fr',
      'ko',
    );
    final seeded = await tester.runAsync(
      () async => (await SharedPreferences.getInstance()).getInt(versionKey),
    );
    expect(seeded, _currentVersion());

    // A release with a higher content version, the saved flag kept as is.
    serveFlowAssets(_newRelease());
    app = await relaunchFlowApp(tester, app);
    await _openGreetings(tester);
    // The seeder runs after the launch: wait for its word in the database.
    for (var i = 0; i < 50; i++) {
      if ((await _frenchWords(app)).contains(_added)) break;
      await settleFlow(tester);
    }

    // LIFE-15: the rewritten word keeps the learner's form, the deleted word
    // stays deleted, and neither the old nor the corrected seed form of
    // either comes back. LIFE-14: the new word joins the list.
    expect(await _frenchWords(app), {...before, _added});
    for (final word in [_rewritten, _deleted, ..._corrected.values]) {
      expect(find.text(word), findsNothing, reason: word);
    }
    expect(find.text(_learnerForm), findsOneWidget);
    // The added word is last in the list: scroll down to it.
    await tester.scrollUntilVisible(
      find.text(_added),
      300,
      scrollable: find
          .descendant(
            of: byFlowKey(WidgetKeys.screenListDetail),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text(_added), findsOneWidget);
    final recorded = await tester.runAsync(
      () async => (await SharedPreferences.getInstance()).getInt(versionKey),
    );
    expect(recorded, _currentVersion() + 1);
    await closeFlowApp(tester);
  });
}

int _currentVersion() =>
    (jsonDecode(File('assets/seed/vocab/registry.json').readAsStringSync())
            as Map<String, dynamic>)['version']
        as int;

const _greetings = 'Salutations & politesse';

/// The seed word the learner rewrites, and its new form.
const _rewritten = 'bonjour';
const _learnerForm = 'salut à toi';

/// The seed word the learner deletes.
const _deleted = 'merci';

/// The new release's corrected forms of those two words.
const _corrected = {'bonjour': 'bonjour à vous', 'merci': 'merci bien'};

/// The word the new release adds to the greetings list.
const _added = 'bienvenue';

/// First launch on a database file: the learner rewrites one greeting and
/// deletes another in the starter list, then goes back to the lists.
Future<FlowApp> _learnerChangesGreetings(WidgetTester tester) async {
  final app = await launchFlowApp(tester, databaseFile: flowDatabaseFile());
  await _openGreetings(tester);
  await tapFlow(tester, byFlowKey(WidgetKeys.listDetailMenu));
  await tapFlow(tester, byFlowKey(WidgetKeys.listDetailEditItem));
  await tapFlow(tester, byFlowKey(WidgetKeys.conceptEditIcon(_rewritten)));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.editWordFr));
  await tester.enterText(byFlowKey(WidgetKeys.editWordFr), _learnerForm);
  await tapFlow(tester, byFlowKey(WidgetKeys.editWordConfirm));
  await pumpUntilFound(tester, find.text(_learnerForm));
  await tapFlow(tester, byFlowKey(WidgetKeys.conceptDeleteIcon(_deleted)));
  await tapFlow(tester, byFlowKey(WidgetKeys.deleteWordConfirm));
  await settleFlow(tester);
  expect(find.text(_deleted), findsNothing);
  await tapFlow(tester, byFlowKey(WidgetKeys.listDetailBack));
  return app;
}

Future<void> _openGreetings(WidgetTester tester) async {
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
  await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
  await pumpUntilFound(tester, find.text(_greetings));
  await settleFlow(tester);
  await tapUncovered(tester, find.text(_greetings));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
}

/// The bundled starter content as a new release ships it: [_added] in the
/// greetings list, and [_corrected] forms of two French words.
Map<String, String> _newRelease() {
  const registryKey = 'assets/seed/vocab/registry.json';
  const frKey = 'assets/seed/vocab/lang/fr.json';
  const koKey = 'assets/seed/vocab/lang/ko.json';
  Map<String, dynamic> read(String key) =>
      jsonDecode(File(key).readAsStringSync()) as Map<String, dynamic>;
  Map<String, dynamic> entry(String word) => {
    'words': [
      {'word': word, 'is_primary': true, 'position': 0},
    ],
  };

  final registry = read(registryKey);
  registry['version'] = (registry['version'] as int) + 1;
  (registry['concepts'] as List).add({'id': _added, 'category': 'expression'});
  final greetings = (registry['lists'] as List)
      .cast<Map<String, dynamic>>()
      .singleWhere((list) => list['id'] == 'starter-greetings');
  (greetings['concepts'] as List).add(_added);

  final fr = read(frKey);
  final frEntries = fr['entries'] as Map<String, dynamic>;
  frEntries[_added] = entry(_added);
  for (final MapEntry(key: id, value: word) in _corrected.entries) {
    expect(frEntries[id], isNotNull, reason: 'seed concept $id');
    frEntries[id] = entry(word);
  }

  final ko = read(koKey);
  (ko['entries'] as Map<String, dynamic>)[_added] = entry('환영합니다');

  return {
    registryKey: jsonEncode(registry),
    frKey: jsonEncode(fr),
    koKey: jsonEncode(ko),
  };
}

/// The French words of the greetings list's live concepts.
Future<Set<String>> _frenchWords(FlowApp app) async {
  final db = app.db;
  final list =
      await (db.select(db.vocabularyListsTable)..where(
            (t) => t.name.equals(_greetings) & t.isDeleted.equals(false),
          ))
          .getSingle();
  final concepts = db.conceptsTable;
  final variants = db.wordVariantsTable;
  final rows =
      await (db.select(variants).join([
            innerJoin(concepts, concepts.id.equalsExp(variants.conceptId)),
          ])..where(
            concepts.listId.equals(list.id) &
                concepts.isDeleted.equals(false) &
                variants.isDeleted.equals(false) &
                variants.langCode.equals('fr'),
          ))
          .get();
  return {for (final row in rows) row.readTable(variants).word};
}
