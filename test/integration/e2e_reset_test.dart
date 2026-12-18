import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';

import '../../patrol_test/helpers/reset_account.dart';

void main() {
  late AppDatabase db;
  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    // Force schema creation before enabling FK checks.
    await db.customSelect('SELECT 1').get();
    await db.customStatement('PRAGMA foreign_keys = ON');
    await db.customStatement(
      "INSERT INTO vocabulary_lists (id, owner_id, name, created_at, updated_at) VALUES ('list','test','fixture',0,0)",
    );
    await db.customStatement(
      "INSERT INTO concepts (id,list_id,created_at,updated_at) VALUES ('concept','list',0,0)",
    );
    await db.customStatement(
      "INSERT INTO word_variants (id,concept_id,word,lang_code,created_at,updated_at) VALUES ('variant','concept','bonjour','fr',0,0)",
    );
    await db.customStatement(
      "INSERT INTO variant_progress (id,user_id,variant_id,direction,created_at,updated_at) VALUES ('progress','test','variant','fr>ko',0,0)",
    );
    await db.customStatement(
      "INSERT INTO grammar_progress (id,user_id,rule_id,created_at,updated_at) VALUES ('grammar','test','rule',0,0)",
    );
    await db.quizSessionDao.insertSession(
      QuizSessionsTableCompanion.insert(
        id: 'session',
        userId: 'test',
        listName: 'fixture',
        mode: 'typing',
        direction: 'frToKo',
        cardCount: 1,
        correctCount: 1,
        durationSeconds: 1,
        masteredWordCount: 1,
        completedAt: DateTime.utc(2026, 11, 27, 8),
      ),
      studyDate: DateTime.utc(2026, 11, 27),
    );
    await db.customStatement(
      "INSERT INTO review_events (id,user_id,variant_id,direction,mode,correct,rating,created_at) VALUES ('event','test','variant','fr>ko','typing',1,'good',0)",
    );
    await db.customStatement(
      "INSERT INTO local_profile (id,created_at,source) VALUES ('test',0,'new')",
    );
    await db
        .into(db.sharedImportBootstrapTable)
        .insert(
          SharedImportBootstrapTableCompanion.insert(
            id: 'list',
            snapshot: '{}',
          ),
        );
  });
  tearDown(() => db.close());

  test(
    'reset empties vocabulary, progress and local history with FK checks',
    () async {
      expect(await db.quizSessionDao.pendingStudyDays('test'), ['2026-11-27']);
      await resetLocalDatabase(db);
      await resetLocalDatabase(db);
      for (final table in db.allTables) {
        expect(
          await db.select(table).get(),
          isEmpty,
          reason: table.actualTableName,
        );
      }
    },
  );

  test('a failed delete rolls back the entire local reset', () async {
    await db.customStatement(
      "CREATE TRIGGER deny_reset BEFORE DELETE ON vocabulary_lists BEGIN SELECT RAISE(ABORT, 'injected reset failure'); END",
    );
    await expectLater(resetLocalDatabase(db), throwsA(isA<Exception>()));
    for (final table in db.allTables) {
      expect(
        await db.select(table).get(),
        hasLength(1),
        reason: table.actualTableName,
      );
    }
    expect(await db.quizSessionDao.pendingStudyDays('test'), ['2026-11-27']);
  });

  group('local file reset', () {
    late Directory root;
    late PathProviderPlatform previous;
    Directory dir(String name) => Directory('${root.path}/$name');
    setUp(() {
      root = Directory.systemTemp.createTempSync('e2e_reset_');
      for (final name in ['documents', 'support', 'cache']) {
        dir(name).createSync();
      }
      previous = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _Paths(root.path);
    });
    tearDown(() {
      PathProviderPlatform.instance = previous;
      if (root.existsSync()) root.deleteSync(recursive: true);
    });

    test('empties the app folders but keeps the database files', () async {
      final db = '${AppDatabase.storageName}.sqlite';
      File('${dir('documents').path}/$db').writeAsStringSync('db');
      File('${dir('documents').path}/$db-wal').writeAsStringSync('wal');
      File('${dir('documents').path}/audio_cache/clip.mp3')
        ..createSync(recursive: true)
        ..writeAsStringSync('clip');
      File('${dir('support').path}/ponderin-whisper/model.bin')
        ..createSync(recursive: true)
        ..writeAsStringSync('model');
      File('${dir('cache').path}/whisper_clip.m4a').writeAsStringSync('clip');
      final outside = File('${root.path}/outside.txt')
        ..writeAsStringSync('not ours');
      Link('${dir('cache').path}/link').createSync(outside.path);

      await resetLocalFiles();
      await resetLocalFiles();

      List<String> names(String name) =>
          dir(name).listSync().map((e) => e.uri.pathSegments.last).toList()
            ..sort();
      expect(names('documents'), [db, '$db-wal']);
      expect(names('support'), isEmpty);
      expect(names('cache'), isEmpty);
      // A link is removed, never followed.
      expect(outside.readAsStringSync(), 'not ours');
    });

    test('a missing directory is already empty', () async {
      dir('cache').deleteSync();
      await clearDirectoryContents(dir('cache'));
      expect(dir('cache').existsSync(), isFalse);
    });
  });
}

class _Paths extends PathProviderPlatform {
  _Paths(this.root);
  final String root;
  @override
  Future<String?> getApplicationDocumentsPath() async => '$root/documents';
  @override
  Future<String?> getApplicationSupportPath() async => '$root/support';
  @override
  Future<String?> getTemporaryPath() async => '$root/cache';
}
