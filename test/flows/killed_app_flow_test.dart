// Layer F — The app killed in the middle of its work: an import or a list
// deletion cut by the OS leaves the list whole or gone, never half there,
// and grades already given survive a kill or a "Quitter". A kill is a copy
// of the database file and its journal at that moment (FlowCrashRecorder),
// on which the app is relaunched.
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show BooleanExpressionOperators;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';

import '../helpers/flow_app.dart';

void main() {
  testWidgets('an import killed midway leaves no half-created list, and the '
      'file imports whole after the relaunch', (tester) async {
    final picker = FlowFilePicker();
    // Each test file runs alone, so the picker needs no restoring.
    FilePicker.platform = picker;
    final folder = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('flow-kill-import-'),
    ))!;
    addTearDown(() => folder.deleteSync(recursive: true));
    final export = File('${folder.path}/au_marche_ponderin.json');
    await tester.runAsync(
      () => export.writeAsString(
        jsonEncode({
          'version': 1,
          'list': {
            'name': _market,
            'langA': 'fr',
            'langB': 'ko',
            'concepts': [
              for (final (french, korean) in _words)
                {
                  'category': 'noun',
                  'variants': [_variant(french, 'fr'), _variant(korean, 'ko')],
                },
            ],
          },
        }),
      ),
    );

    final file = flowDatabaseFile();
    final crash = FlowCrashRecorder(file);
    var app = await launchFlowApp(
      tester,
      databaseFile: file,
      crashRecorder: crash,
    );
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenLists));

    // LIFE-12: the import is recorded write by write; a kill after any of
    // them leaves the list absent or whole.
    picker.paths.add(export.path);
    crash.recording = true;
    await _import(tester);
    crash.recording = false;
    final kills = crash.snapshots;
    final states = [
      for (final kill in kills) await readFlowSnapshot(tester, kill, _imported),
    ];
    expect(kills.where((kill) => kill.inTransaction), isNotEmpty);
    expect(states, contains(isNull), reason: 'a kill before the import');
    expect(states.last, _whole);
    for (final (index, state) in states.indexed) {
      expect(state, anyOf(isNull, _whole), reason: 'killed after write $index');
    }

    // Killed in the middle of the import's transaction, the relaunched app
    // shows no such list, and importing the file again gives it whole.
    final midway = kills.lastWhere((kill) => kill.inTransaction);
    app = await relaunchFlowApp(tester, app, killedAt: midway);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenLists));
    await settleFlow(tester);
    expect(find.text(_market), findsNothing);
    expect(await _imported(app.db), isNull);
    picker.paths.add(export.path);
    await _import(tester);
    await pumpUntilFound(tester, find.text(_market));
    expect(await _imported(app.db), _whole);
    await closeFlowApp(tester);
  });

  testWidgets('a list deletion killed midway leaves the list whole or '
      'deleted, never half', (tester) async {
    final file = flowDatabaseFile();
    final crash = FlowCrashRecorder(file);
    var app = await launchFlowApp(
      tester,
      databaseFile: file,
      crashRecorder: crash,
    );
    await openNewFlowList(tester, _market);
    for (final (french, korean) in _words) {
      await addFlowWord(tester, french, korean);
    }
    await _practise(tester, all: true);
    await tapFlow(tester, byFlowKey(WidgetKeys.listDetailBack));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenLists));
    final id = await _listId(app.db);
    final intact = await _deletion(app.db, id);
    expect(intact, _intact);

    // LIFE-13: the deletion is recorded write by write; a kill after any of
    // them leaves the list, its words and its progress whole, or all gone.
    crash.recording = true;
    await tapUncovered(
      tester,
      find.descendant(
        of: find.byKey(ValueKey(id)),
        matching: find.byIcon(Icons.more_vert),
      ),
    );
    await tapFlow(tester, find.text('Supprimer'));
    await pumpUntilFound(tester, find.text('Supprimer la liste ?'));
    await tapFlow(
      tester,
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Supprimer'),
      ),
    );
    await settleFlow(tester);
    crash.recording = false;
    expect(find.byKey(ValueKey(id)), findsNothing);
    final kills = crash.snapshots;
    final states = [
      for (final kill in kills)
        await readFlowSnapshot(tester, kill, (db) => _deletion(db, id)),
    ];
    expect(kills.where((kill) => kill.inTransaction), isNotEmpty);
    expect(states, contains(_intact), reason: 'a kill before the deletion');
    expect(states.last, _deleted);
    for (final (index, state) in states.indexed) {
      expect(
        state,
        anyOf(_intact, _deleted),
        reason: 'killed after write $index',
      );
    }

    // Killed in the middle of the deletion's transaction, the relaunched
    // app still shows the list with its words.
    final midway = kills.lastWhere((kill) => kill.inTransaction);
    app = await relaunchFlowApp(tester, app, killedAt: midway);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
    await pumpUntilFound(tester, find.byKey(ValueKey(id)));
    await tapUncovered(tester, find.text(_market));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
    for (final (french, korean) in _words) {
      expect(find.text(french), findsOneWidget);
      expect(find.text(korean), findsOneWidget);
    }
    expect(await _deletion(app.db, id), _intact);
    await closeFlowApp(tester);
  });

  testWidgets('"Quitter" in the middle of a session keeps the cards already '
      'graded, after a relaunch too', (tester) async {
    final file = flowDatabaseFile();
    var app = await launchFlowApp(tester, databaseFile: file);
    await openNewFlowList(tester, _market);
    for (final (french, korean) in _words) {
      await addFlowWord(tester, french, korean);
    }
    await _practise(tester, all: false);

    // QUIZ-07: three cards graded, then the ✕ "Quitter".
    final graded = await _grades(app.db);
    expect(graded, hasLength(3));
    await tapFlow(tester, find.byTooltip('Quitter'));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
    await settleFlow(tester);
    expect(await _grades(app.db), graded);
    expect(await app.db.select(app.db.reviewEventsTable).get(), hasLength(3));

    app = await relaunchFlowApp(tester, app);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    expect(await _grades(app.db), graded);
    await closeFlowApp(tester);
  });

  testWidgets('three cards graded then the app killed: the three grades '
      'survive the relaunch', (tester) async {
    final file = flowDatabaseFile();
    final crash = FlowCrashRecorder(file);
    var app = await launchFlowApp(
      tester,
      databaseFile: file,
      crashRecorder: crash,
    );
    await openNewFlowList(tester, _market);
    for (final (french, korean) in _words) {
      await addFlowWord(tester, french, korean);
    }
    await _practise(tester, all: false);

    // LIFE-10: killed on the next card, with no "Quitter" and no close.
    final graded = await _grades(app.db);
    expect(graded, hasLength(3));
    expect(byFlowKey(WidgetKeys.cartesCard), findsOneWidget);
    app = await relaunchFlowApp(tester, app, killedAt: crash.killNow());
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    expect(await _grades(app.db), graded);
    // LIFE-11: the interrupted session is not recorded as a finished one.
    expect(await app.db.select(app.db.quizSessionsTable).get(), isEmpty);
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('stats')));
    await pumpUntilFound(
      tester,
      find.text("Aucune session pour l'instant.\nCommence un quiz !"),
    );
    await closeFlowApp(tester);
  });
}

const _market = 'Au marché';

/// Three words: six cards in a practice, so that grading three of them
/// leaves the session unfinished.
const _words = [('pomme', '사과'), ('poire', '배'), ('raisin', '포도')];

Map<String, dynamic> _variant(String word, String lang) => {
  'word': word,
  'langCode': lang,
  'contextTags': const <String>[],
  'isPrimary': true,
  'position': 0,
};

Future<void> _import(WidgetTester tester) async {
  await tapFlow(
    tester,
    find.descendant(
      of: find.byType(AppBar),
      matching: find.byIcon(Icons.more_vert),
    ),
  );
  await tapFlow(tester, find.text('Importer'));
  await pumpUntilFound(
    tester,
    find.textContaining('"$_market" importée'),
    what: 'the import confirmation',
  );
}

/// The imported list as the learner would find it: its word count and its
/// live words, or null when there is no such list.
Future<({int count, String words})?> _imported(AppDatabase db) async {
  final lists = await (db.select(
    db.vocabularyListsTable,
  )..where((t) => t.name.equals(_market) & t.isDeleted.equals(false))).get();
  if (lists.isEmpty) return null;
  return (
    count: lists.single.wordCount,
    words: await _liveWords(db, lists.single.id),
  );
}

Matcher get _whole => equals((count: _words.length, words: _allWords));

/// The live words of the list [listId], sorted and joined: records compare
/// their fields with ==, which a set would fail.
Future<String> _liveWords(AppDatabase db, String listId) async {
  final concepts = await (db.select(
    db.conceptsTable,
  )..where((c) => c.listId.equals(listId) & c.isDeleted.equals(false))).get();
  final ids = {for (final concept in concepts) concept.id};
  final variants = await (db.select(
    db.wordVariantsTable,
  )..where((v) => v.isDeleted.equals(false))).get();
  return ([
    for (final variant in variants)
      if (ids.contains(variant.conceptId)) variant.word,
  ]..sort()).join(' ');
}

/// The words of [_words], as [_liveWords] gives them.
String get _allWords => ([
  for (final (french, korean) in _words) ...[french, korean],
]..sort()).join(' ');

/// Where the deletion of [listId] stands: whether the list is deleted, its
/// live words, how many of its concepts and word forms are still live (a
/// word form of a deleted concept counts too), and how many progress rows
/// are left.
Future<({bool deleted, String words, int concepts, int variants, int progress})>
_deletion(AppDatabase db, String listId) async {
  final concepts = await (db.select(
    db.conceptsTable,
  )..where((c) => c.listId.equals(listId))).get();
  final ids = {for (final concept in concepts) concept.id};
  final variants = await db.select(db.wordVariantsTable).get();
  return (
    deleted: (await (db.select(
      db.vocabularyListsTable,
    )..where((t) => t.id.equals(listId))).getSingle()).isDeleted,
    words: await _liveWords(db, listId),
    concepts: concepts.where((concept) => !concept.isDeleted).length,
    variants: variants
        .where((v) => ids.contains(v.conceptId) && !v.isDeleted)
        .length,
    progress: (await db.select(db.variantProgressTable).get()).length,
  );
}

Matcher get _intact => equals((
  deleted: false,
  words: _allWords,
  concepts: _words.length,
  variants: _words.length * 2,
  progress: _words.length * 2,
));

Matcher get _deleted =>
    equals((deleted: true, words: '', concepts: 0, variants: 0, progress: 0));

Future<String> _listId(AppDatabase db) async => (await (db.select(
  db.vocabularyListsTable,
)..where((t) => t.name.equals(_market))).getSingle()).id;

/// Practises the open list with flashcards, "Je savais" on each card: all
/// of them, or three, leaving the fourth card on screen.
Future<void> _practise(WidgetTester tester, {required bool all}) async {
  await tapFlow(tester, find.text('Pratique libre'));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));
  if (all) {
    await answerFlashcards(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
    await tapFlow(tester, byFlowKey(WidgetKeys.summaryDone));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
    return;
  }
  for (var card = 0; card < 3; card++) {
    await tester.tap(byFlowKey(WidgetKeys.cartesCard));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(byFlowKey(WidgetKeys.gradeKnew));
    await settleFlow(tester, rounds: 4);
  }
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));
}

/// Every progress row: card, repetitions and next review.
Future<Set<String>> _grades(AppDatabase db) async => {
  for (final row in await db.select(db.variantProgressTable).get())
    '${row.variantId} ${row.direction} ${row.reps} ${row.nextReview}',
};
