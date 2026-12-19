// Layer F — Export then import: the learner exports a list from its page, the
// file reaches the share sheet, and importing that same file gives back the
// same pair of languages and the same words. An empty file and another app's
// file are refused and add nothing.
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show BooleanExpressionOperators;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:ponderin/core/widget_keys.dart';

import '../helpers/flow_app.dart';

class _TempPath extends PathProviderPlatform {
  _TempPath(this.path);
  final String path;
  @override
  Future<String?> getTemporaryPath() async => path;
}

final _listsMenu = find.descendant(
  of: find.byType(AppBar),
  matching: find.byIcon(Icons.more_vert),
);

void main() {
  testWidgets('a list exported from its page reaches the share sheet and '
      'imports back with the same pair and words', (tester) async {
    final picker = FlowFilePicker();
    FilePicker.platform = picker;
    final folder = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('flow-export-'),
    ))!;
    addTearDown(() => folder.deleteSync(recursive: true));
    final original = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TempPath(folder.path);
    addTearDown(() => PathProviderPlatform.instance = original);
    final shared = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('dev.fluttercommunity.plus/share');
    messenger.setMockMethodCallHandler(channel, (call) async {
      shared.add(call);
      return '';
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final app = await launchFlowApp(tester);
    // An English → Korean list, so the pair read back is not the default.
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenLists));
    await tapFlow(tester, byFlowKey(WidgetKeys.listsFab));
    await tester.enterText(byFlowKey(WidgetKeys.listNameField), 'Au marché');
    await tapFlow(tester, find.byType(DropdownButton<String>).first);
    await tapFlow(tester, find.text('English').last);
    await tapFlow(tester, byFlowKey(WidgetKeys.listNameConfirm));
    for (var i = 0; i < 50; i++) {
      if (byFlowKey(WidgetKeys.listNameField).evaluate().isEmpty) break;
      await settleFlow(tester);
    }
    await pumpUntilFound(tester, find.text('Au marché'));
    await tapUncovered(tester, find.text('Au marché'));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
    for (final (english, korean) in [
      ('apple', '사과'),
      ("summer's end", '늦여름'),
      ('today’s', '오늘의'),
    ]) {
      await addFlowWord(tester, english, korean);
    }
    final exported = await _listWords(app, 'Au marché');

    // IO-04: the list page's export button hands one JSON file to the share
    // sheet.
    await tapFlow(tester, find.byTooltip('Exporter'));
    for (var i = 0; i < 100 && shared.isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
    }
    expect(shared.map((call) => call.method), ['shareFiles']);
    final paths = (shared.single.arguments as Map)['paths'] as List;
    final file = File(paths.single as String);
    expect(file.path, endsWith('_ponderin.json'));
    expect((shared.single.arguments as Map)['mimeTypes'], ['application/json']);

    // IO-05 and IO-06: importing that very file from the lists menu gives a
    // second list with the same pair and the same words.
    await tapFlow(tester, byFlowKey(WidgetKeys.listDetailBack));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenLists));
    picker.paths.add(file.path);
    await tapFlow(tester, _listsMenu);
    await tapFlow(tester, find.text('Importer'));
    await pumpUntilFound(
      tester,
      find.textContaining('"Au marché" importée'),
      what: 'the import confirmation',
    );
    expect(find.textContaining('3 mots ajoutés'), findsOneWidget);
    final lists = await (app.db.select(
      app.db.vocabularyListsTable,
    )..where((t) => t.name.equals('Au marché'))).get();
    expect(lists, hasLength(2));
    expect(
      lists.map(
        (list) => (list.ownerId, list.langA, list.langB, list.wordCount),
      ),
      everyElement((flowUserId, 'en', 'ko', 3)),
    );
    // IO-01: the imported list shows among the lists, next to the original.
    // The new pair seeded its own starter lists, so the lists run past the
    // screen: scroll through them and note each card named "Au marché".
    final ids = lists.map((list) => list.id).toSet();
    expect(await _cardsNamed(tester, ids, 'Au marché'), ids);
    final imported = lists.singleWhere((list) => list.id != exported.$1);
    expect(await _wordsOf(app, imported.id), exported.$2);
    await closeFlowApp(tester);
  });

  testWidgets('an empty file and another app\'s file are refused with a '
      'translated message and add nothing', (tester) async {
    final picker = FlowFilePicker();
    FilePicker.platform = picker;
    final folder = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('flow-import-'),
    ))!;
    addTearDown(() => folder.deleteSync(recursive: true));
    final empty = File('${folder.path}/empty_ponderin.json');
    final foreign = File('${folder.path}/contacts.json');
    final foreignList = File('${folder.path}/other_app_list.json');
    await tester.runAsync(() async {
      await empty.writeAsString('');
      await foreign.writeAsString(
        jsonEncode({
          'contacts': [
            {'name': 'Ana', 'phone': '0102030405'},
          ],
        }),
      );
      // Another app's file that happens to hold a "list" object.
      await foreignList.writeAsString(
        jsonEncode({
          'list': {'name': 'Contacts', 'items': <Object>[]},
        }),
      );
    });

    final app = await launchFlowApp(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenLists));
    final before = await _liveListIds(app);
    final variantsBefore =
        (await app.db.select(app.db.wordVariantsTable).get()).length;

    // Each refusal has its own translated message (IO-09, IO-10).
    for (final (file, message) in [
      (empty, "Ce fichier est vide ou abîmé. Rien n'a été importé."),
      for (final other in [foreign, foreignList])
        (
          other,
          "Ce fichier n'est pas une liste exportée de PonderIn. "
              "Rien n'a été importé.",
        ),
    ]) {
      picker.paths.add(file.path);
      await tapFlow(tester, _listsMenu);
      await tapFlow(tester, find.text('Importer'));
      await pumpUntilFound(
        tester,
        find.text(message),
        what: 'the refusal of ${file.path.split('/').last}',
      );
      expect(find.textContaining('Invalid'), findsNothing);
      expect(await _liveListIds(app), before);
      expect(
        (await app.db.select(app.db.wordVariantsTable).get()).length,
        variantsBefore,
      );
      // Let the message go before the next import.
      await tester.pump(const Duration(seconds: 5));
      await settleFlow(tester);
    }
    await closeFlowApp(tester);
  });
}

/// Scrolls the lists screen from top to bottom and returns the ids among
/// [ids] whose card (keyed by its list id) shows [name].
Future<Set<String>> _cardsNamed(
  WidgetTester tester,
  Iterable<String> ids,
  String name,
) async {
  final list = find.byType(ListView).first;
  await tester.drag(list, const Offset(0, 5000));
  await settleFlow(tester);
  final seen = <String>{};
  for (var step = 0; step < 40; step++) {
    for (final id in ids) {
      final card = find.byKey(ValueKey(id));
      if (find
          .descendant(of: card, matching: find.text(name))
          .evaluate()
          .isNotEmpty) {
        seen.add(id);
      }
    }
    final position = tester
        .state<ScrollableState>(
          find.descendant(of: list, matching: find.byType(Scrollable)).first,
        )
        .position;
    if (position.pixels >= position.maxScrollExtent) break;
    await tester.drag(list, const Offset(0, -200));
    await settleFlow(tester);
  }
  return seen;
}

/// The id of the live list called [name] and its concepts (see [_wordsOf]).
Future<(String, Set<String>)> _listWords(FlowApp app, String name) async {
  final list = await (app.db.select(
    app.db.vocabularyListsTable,
  )..where((t) => t.name.equals(name) & t.isDeleted.equals(false))).getSingle();
  return (list.id, await _wordsOf(app, list.id));
}

/// Each concept of the list as its words joined, so that a pair split across
/// concepts would not compare equal.
Future<Set<String>> _wordsOf(FlowApp app, String listId) async {
  final concepts = await (app.db.select(
    app.db.conceptsTable,
  )..where((c) => c.listId.equals(listId) & c.isDeleted.equals(false))).get();
  final variants =
      await (app.db.select(app.db.wordVariantsTable)..where(
            (v) =>
                v.conceptId.isIn(concepts.map((c) => c.id)) &
                v.isDeleted.equals(false),
          ))
          .get();
  return {
    for (final concept in concepts)
      ([
        for (final v in variants.where((v) => v.conceptId == concept.id))
          '${v.langCode}:${v.word}',
      ]..sort()).join(' = '),
  };
}

Future<Set<String>> _liveListIds(FlowApp app) async {
  final rows = await (app.db.select(
    app.db.vocabularyListsTable,
  )..where((t) => t.isDeleted.equals(false))).get();
  return rows.map((row) => row.id).toSet();
}
