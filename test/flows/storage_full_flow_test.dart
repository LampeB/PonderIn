// Layer F — The phone's storage is full (LIFE-16): a grade, a word or an
// import that cannot be written is told to the learner, what was already
// saved stays, and the word or the import passes once there is room again.
import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';

import '../helpers/flow_app.dart';

void main() {
  testWidgets('storage full in a session: the learner is told, and the grade '
      'already saved stays', (tester) async {
    final storage = FlowStorage();
    final app = await launchFlowApp(tester, storage: storage);
    await openNewFlowList(tester, _market);
    await addFlowWord(tester, 'pomme', '사과');
    await addFlowWord(tester, 'poire', '배');
    await tapFlow(tester, find.text('Pratique libre'));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));
    final message = find.text('quiz.session_not_saved'.tr());

    await _knew(tester);
    final saved = await _content(app.db);
    expect(saved.progress, hasLength(1));
    expect(message, findsNothing);

    storage.full = true;
    await _knew(tester);
    expect(storage.refused, isPositive);
    expect(message, findsOneWidget);
    expect(await _content(app.db), _same(saved));

    // The session goes on to its summary, which still says so.
    await answerFlashcards(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
    expect(
      find.descendant(of: byFlowKey(WidgetKeys.summary), matching: message),
      findsOneWidget,
    );
    expect(await _content(app.db), _same(saved));
    await closeFlowApp(tester);
  });

  testWidgets('storage full when the session ends: the summary says so, and '
      'every grade stays', (tester) async {
    final storage = FlowStorage()..runsOutAt = 'quiz_sessions';
    final app = await launchFlowApp(tester, storage: storage);
    await openNewFlowList(tester, _market);
    await addFlowWord(tester, 'pomme', '사과');
    await tapFlow(tester, find.text('Pratique libre'));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));
    final graded = await answerFlashcards(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
    await settleFlow(tester);

    expect(storage.refused, isPositive);
    expect(find.text('quiz.session_not_saved'.tr()), findsOneWidget);
    expect(
      await app.db.select(app.db.reviewEventsTable).get(),
      hasLength(graded),
    );
    // One row for each direction of the word.
    expect((await _content(app.db)).progress, hasLength(2));
    expect(await app.db.select(app.db.quizSessionsTable).get(), isEmpty);
    await closeFlowApp(tester);
  });

  testWidgets('storage full while adding a word: the dialog says so and keeps '
      'the words typed, and the list stays as it was', (tester) async {
    final storage = FlowStorage();
    final app = await launchFlowApp(tester, storage: storage);
    await openNewFlowList(tester, _market);
    await addFlowWord(tester, 'pomme', '사과');
    final saved = await _content(app.db);

    storage.full = true;
    await tapFlow(tester, byFlowKey(WidgetKeys.listDetailAddWord));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.addWordFr));
    await tester.enterText(byFlowKey(WidgetKeys.addWordFr), 'poire');
    await tester.enterText(byFlowKey(WidgetKeys.addWordKo), '배');
    await tapFlow(tester, byFlowKey(WidgetKeys.addWordConfirm));
    expect(storage.refused, isPositive);
    expect(find.text('common.save_failed'.tr()), findsOneWidget);
    expect(await _content(app.db), _same(saved));

    // Room again: the same dialog saves the same words.
    storage.full = false;
    await tapFlow(tester, byFlowKey(WidgetKeys.addWordConfirm));
    expect(byFlowKey(WidgetKeys.addWordFr), findsNothing);
    expect(find.text('poire'), findsOneWidget);
    expect(find.text('pomme'), findsOneWidget);
    await closeFlowApp(tester);
  });

  testWidgets('storage full while importing: the learner is told and no list '
      'is created, and the lists stay as they were', (tester) async {
    final picker = FlowFilePicker();
    // Each test file runs alone, so the picker needs no restoring.
    FilePicker.platform = picker;
    final folder = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('flow-full-import-'),
    ))!;
    addTearDown(() => folder.deleteSync(recursive: true));
    final export = File('${folder.path}/au_marche_ponderin.json');
    await tester.runAsync(() => export.writeAsString(jsonEncode(_export)));

    final storage = FlowStorage();
    final app = await launchFlowApp(tester, storage: storage);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenLists));
    final saved = await _content(app.db);

    storage.full = true;
    picker.paths.add(export.path);
    await _import(tester);
    await pumpUntilFound(tester, find.text('lists.import_error_save'.tr()));
    expect(storage.refused, isPositive);
    expect(find.text(_market), findsNothing);
    expect(await _content(app.db), _same(saved));

    storage.full = false;
    picker.paths.add(export.path);
    await _import(tester);
    await pumpUntilFound(tester, find.text(_market));
    await closeFlowApp(tester);
  });
}

const _market = 'Au marché';

const _export = {
  'version': 1,
  'list': {
    'name': _market,
    'langA': 'fr',
    'langB': 'ko',
    'concepts': [
      {
        'category': 'noun',
        'variants': [
          {
            'word': 'pomme',
            'langCode': 'fr',
            'contextTags': <String>[],
            'isPrimary': true,
            'position': 0,
          },
          {
            'word': '사과',
            'langCode': 'ko',
            'contextTags': <String>[],
            'isPrimary': true,
            'position': 0,
          },
        ],
      },
    ],
  },
};

/// Turns the card over and grades it "Je savais".
Future<void> _knew(WidgetTester tester) async {
  await tester.tap(byFlowKey(WidgetKeys.cartesCard));
  await tester.pump(const Duration(milliseconds: 600));
  await tester.tap(byFlowKey(WidgetKeys.gradeKnew));
  await settleFlow(tester, rounds: 4);
}

Future<void> _import(WidgetTester tester) async {
  await tapFlow(
    tester,
    find.descendant(
      of: find.byType(AppBar),
      matching: find.byIcon(Icons.more_vert),
    ),
  );
  await tapFlow(tester, find.text('Importer'));
}

typedef _Saved = ({
  List<String> words,
  List<String> lists,
  List<String> progress,
});

/// Every list, word form and progress row of the database.
Future<_Saved> _content(AppDatabase db) async => (
  lists: [
    for (final row in await db.select(db.vocabularyListsTable).get()) '$row',
  ],
  words: [
    for (final row in await db.select(db.wordVariantsTable).get()) '$row',
  ],
  progress: [
    for (final row in await db.select(db.variantProgressTable).get()) '$row',
  ],
);

Matcher _same(_Saved saved) => isA<_Saved>()
    .having((content) => content.lists, 'lists', saved.lists)
    .having((content) => content.words, 'words', saved.words)
    .having((content) => content.progress, 'progress', saved.progress);
