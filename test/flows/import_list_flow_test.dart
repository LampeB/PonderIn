// Layer F — Importing a list file: from the Vocabulary tab's menu, the
// learner picks an exported list file and finds it among their lists; a
// damaged file is refused with a message and adds nothing.
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_kr/core/widget_keys.dart';

import '../helpers/flow_app.dart';

/// Answers the native file picker with the next queued path.
class _QueuedFilePicker extends FilePicker {
  final paths = <String>[];

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    int compressionQuality = 30,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    if (paths.isEmpty) return null;
    final path = paths.removeAt(0);
    return FilePickerResult([
      PlatformFile(path: path, name: path.split('/').last, size: 0),
    ]);
  }
}

Map<String, dynamic> _variant(String word, String lang) => {
  'word': word,
  'langCode': lang,
  'contextTags': const <String>[],
  'isPrimary': true,
  'position': 0,
};

final _listsMenu = find.descendant(
  of: find.byType(AppBar),
  matching: find.byIcon(Icons.more_vert),
);

void main() {
  testWidgets('an exported list file is imported from the lists menu, a '
      'damaged one is refused', (tester) async {
    final picker = _QueuedFilePicker();
    // Each test file runs alone, so the picker needs no restoring.
    FilePicker.platform = picker;

    final folder = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('flow-import-'),
    ))!;
    addTearDown(() => folder.deleteSync(recursive: true));
    final good = File('${folder.path}/au_marche_vocabkr.json');
    final damaged = File('${folder.path}/damaged_vocabkr.json');
    await tester.runAsync(() async {
      await good.writeAsString(
        jsonEncode({
          'version': 1,
          'list': {
            'name': 'Au marché',
            'langA': 'fr',
            'langB': 'ko',
            'concepts': [
              {
                'category': 'noun',
                'variants': [_variant('pomme', 'fr'), _variant('사과', 'ko')],
              },
              {
                'category': 'noun',
                'variants': [_variant('poire', 'fr'), _variant('배', 'ko')],
              },
            ],
          },
        }),
      );
      await damaged.writeAsString('{"list": ');
    });

    final app = await launchFlowApp(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenLists));

    picker.paths.add(good.path);
    await tapFlow(tester, _listsMenu);
    await tapFlow(tester, find.text('Importer'));
    await pumpUntilFound(
      tester,
      find.textContaining('"Au marché" importée'),
      what: 'the import confirmation',
    );
    expect(find.textContaining('2 mots ajoutés'), findsOneWidget);
    await pumpUntilFound(tester, find.text('Au marché'));

    final imported = await (app.db.select(
      app.db.vocabularyListsTable,
    )..where((t) => t.name.equals('Au marché'))).getSingle();
    expect(
      (imported.ownerId, imported.langA, imported.langB, imported.wordCount),
      (flowUserId, 'fr', 'ko', 2),
    );
    final words = await (app.db.select(
      app.db.wordVariantsTable,
    )).get().then((rows) => rows.map((row) => row.word).toSet());
    expect(words, containsAll(['pomme', '사과', 'poire', '배']));
    final listCount =
        (await app.db.select(app.db.vocabularyListsTable).get()).length;

    // Let the first message go before the next import.
    await tester.pump(const Duration(seconds: 5));
    await settleFlow(tester);

    picker.paths.add(damaged.path);
    await tapFlow(tester, _listsMenu);
    await tapFlow(tester, find.text('Importer'));
    // Current behaviour, not the target: the refusal is the repository's
    // untranslated message (recorded in the test plan's known defects).
    await pumpUntilFound(
      tester,
      find.text('Invalid JSON file'),
      what: 'the refusal of the damaged file',
    );
    expect(
      await app.db.select(app.db.vocabularyListsTable).get(),
      hasLength(listCount),
    );
    await closeFlowApp(tester);
  });
}
