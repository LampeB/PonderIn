// Layer D — every database schema the app ever shipped upgrades to the
// current one, on a real SQLite file, and keeps the learner's data.
//
// Each fixture in test/fixtures/database_schemas/ is the exact schema that
// AppDatabase created at that version (dumped from the commit named in its
// header). Versions 3 to 9 only existed on the multi-language branch that
// commit 931913d squashed into main: their schemas were not kept.
import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/data/repositories/vocabulary_repository_impl.dart';
import 'package:ponderin/domain/entities/app_user.dart';
import 'package:ponderin/domain/entities/subscription_type.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';

import '../helpers/fake_remote.dart';
import '../helpers/local_owner.dart';

const _shippedVersions = [1, 2, 10, 11, 12, 13, 14, 15, 16, 17, 18];
const _user = 'u1';

// Unix seconds, as Drift stores DateTime columns.
const _created = 1764000000;
const _updated = 1764003600;
const _lastReview = 1764500000;
const _nextReview = 1764932000;
const _completed = 1764510000;
const _mastered = 1764520000;

/// Opens a file without migrating it: drift only records [version].
class _AtVersion implements QueryExecutorUser {
  _AtVersion(this.schemaVersion);

  @override
  int schemaVersion;

  @override
  Future<void> beforeOpen(
    QueryExecutor executor,
    OpeningDetails details,
  ) async {}
}

/// An older build (schema 16) opening the file: Drift runs the same
/// migration with `from` 19 and `to` 16, where no step applies.
class _OlderBuild extends AppDatabase {
  _OlderBuild(super.e) : super.forTesting();

  @override
  int get schemaVersion => 16;
}

/// The learner's data, written with every column of the current schema. Each
/// old database receives only the columns its schema had.
List<(String, Map<String, Object?>)> _learnerData() => [
  (
    'vocabulary_lists',
    {
      'id': 'list-fr-ko',
      'owner_id': _user,
      'name': 'Mes mots du marché',
      'description': 'Fruits et légumes',
      'visibility': 'private',
      'word_count': 1,
      'lang_a': 'fr',
      'lang_b': 'ko',
      'origin': 'user',
      'is_synced': 1,
      'created_at': _created,
      'updated_at': _updated,
    },
  ),
  (
    'vocabulary_lists',
    {
      'id': 'list-en-fr',
      'owner_id': _user,
      'name': 'Travel words',
      'visibility': 'private',
      'word_count': 1,
      'lang_a': 'en',
      'lang_b': 'fr',
      'origin': 'user',
      'created_at': _created,
      'updated_at': _updated,
    },
  ),
  (
    'concepts',
    {
      'id': 'concept-rice',
      'list_id': 'list-fr-ko',
      'category': 'food',
      'notes': 'Aussi « repas »',
      'example_fr': 'Je mange du riz.',
      'example_ko': '밥을 먹어요.',
      'created_at': _created,
      'updated_at': _updated,
    },
  ),
  (
    'concepts',
    {
      'id': 'concept-train',
      'list_id': 'list-en-fr',
      'created_at': _created,
      'updated_at': _updated,
    },
  ),
  (
    'word_variants',
    {
      'id': 'variant-bap',
      'concept_id': 'concept-rice',
      'word': '밥',
      'lang_code': 'ko',
      'register_tag': 'polite',
      'context_tags': '["food"]',
      'is_primary': 1,
      'audio_hash': 'hash-bap',
      'position': 0,
      'example': '밥을 먹어요.',
      'created_at': _created,
      'updated_at': _updated,
    },
  ),
  (
    'word_variants',
    {
      'id': 'variant-riz',
      'concept_id': 'concept-rice',
      'word': 'riz',
      'lang_code': 'fr',
      'is_primary': 1,
      'position': 1,
      'example': 'Je mange du riz.',
      'created_at': _created,
      'updated_at': _updated,
    },
  ),
  (
    'word_variants',
    {
      'id': 'variant-train',
      'concept_id': 'concept-train',
      'word': 'train',
      'lang_code': 'fr',
      'is_primary': 1,
      'created_at': _created,
      'updated_at': _updated,
    },
  ),
  (
    'variant_progress',
    {
      'id': 'progress-bap',
      'user_id': _user,
      'variant_id': 'variant-bap',
      'direction': 'fr>ko',
      'stability': 3.5,
      'difficulty': 6.25,
      'elapsed_days': 2,
      'scheduled_days': 5,
      'reps': 3,
      'lapses': 1,
      'state': 'review',
      'last_review': _lastReview,
      'next_review': _nextReview,
      'times_shown': 4,
      'times_correct': 3,
      'mastery_level': 0.6,
      'is_synced': 0,
      'created_at': _created,
      'updated_at': _updated,
    },
  ),
  (
    'variant_progress',
    {
      'id': 'progress-riz',
      'user_id': _user,
      'variant_id': 'variant-riz',
      'direction': 'ko>fr',
      'stability': 0.4,
      'difficulty': 7.5,
      'reps': 1,
      'state': 'learning',
      'last_review': _lastReview,
      'next_review': _lastReview + 600,
      'times_shown': 1,
      'created_at': _created,
      'updated_at': _updated,
    },
  ),
  (
    'quiz_sessions',
    {
      'id': 'session-1',
      'user_id': _user,
      'list_id': 'list-fr-ko',
      'list_name': 'Mes mots du marché',
      'mode': 'flashcard',
      'direction': 'fr>ko',
      'card_count': 12,
      'correct_count': 9,
      'duration_seconds': 240,
      'mastered_word_count': 2,
      'completed_at': _completed,
    },
  ),
  (
    'grammar_progress',
    {
      'id': 'grammar-subject',
      'user_id': _user,
      'rule_id': 'ko-particle-subject',
      'shown': 6,
      'correct': 5,
      'mastered_at': _mastered,
      'created_at': _created,
      'updated_at': _updated,
    },
  ),
];

/// Before version 4, directions were stored as the old enum names.
const _legacyDirections = {'fr>ko': 'frToKo', 'ko>fr': 'koToFr'};

/// The rows as the old app would have stored them, keyed by table and id.
/// The en>fr list only exists once lists carry a language pair (version 3+).
Map<String, Map<String, Map<String, Object?>>> _projectedRows(
  int version,
  Map<String, Set<String>> columns,
) {
  final rows = <String, Map<String, Map<String, Object?>>>{};
  for (final (table, row) in _learnerData()) {
    final known = columns[table];
    if (known == null) continue;
    if (!known.contains('lang_a') &&
        (row['id'] == 'list-en-fr' || row['list_id'] == 'list-en-fr')) {
      continue;
    }
    if (row['id'] == 'variant-train' &&
        !columns['vocabulary_lists']!.contains('lang_a')) {
      continue;
    }
    final projected = {
      for (final entry in row.entries)
        if (known.contains(entry.key)) entry.key: entry.value,
    };
    if (version < 4 && table == 'variant_progress') {
      projected['direction'] = _legacyDirections[projected['direction']];
    }
    rows.putIfAbsent(table, () => {})[row['id']! as String] = projected;
  }
  return rows;
}

Map<String, Set<String>> _columnsOf(dynamic raw) {
  final tables =
      (raw.select(
                "SELECT name FROM sqlite_master WHERE type = 'table' "
                "AND name NOT LIKE 'sqlite_%'",
              )
              as Iterable)
          .map((r) => r['name'] as String);
  return {
    for (final table in tables)
      table: {
        for (final c in raw.select('PRAGMA table_info("$table")') as Iterable)
          c['name'] as String,
      },
  };
}

void _insert(dynamic raw, String table, Map<String, Object?> row) {
  final names = row.keys.toList();
  raw.execute(
    'INSERT INTO "$table" (${names.map((n) => '"$n"').join(', ')}) '
    'VALUES (${List.filled(names.length, '?').join(', ')})',
    [for (final n in names) row[n]],
  );
}

String _schemaSql(int version) =>
    File('test/fixtures/database_schemas/v$version.sql').readAsStringSync();

/// Creates a database file exactly as the app left it at [version], with
/// [extra] run after the schema (data, or a fault to inject).
Future<(File, Map<String, Map<String, Map<String, Object?>>>)> _oldDatabase(
  int version, {
  void Function(dynamic raw)? extra,
  bool withLearnerData = true,
}) async {
  final dir = await Directory.systemTemp.createTemp('upgrade_v$version');
  addTearDown(() => dir.delete(recursive: true));
  final file = File('${dir.path}/app.sqlite');
  var rows = <String, Map<String, Map<String, Object?>>>{};
  final executor = NativeDatabase(
    file,
    setup: (raw) {
      raw.execute(_schemaSql(version));
      if (withLearnerData) {
        rows = _projectedRows(version, _columnsOf(raw));
        for (final table in rows.keys) {
          for (final row in rows[table]!.values) {
            _insert(raw, table, row);
          }
        }
      }
      extra?.call(raw);
    },
  );
  await executor.ensureOpen(_AtVersion(version));
  await executor.close();
  return (file, rows);
}

/// Everything the file holds, read without migrating it: user version,
/// schema statements and every row.
Future<Map<String, Object?>> _snapshot(File file) async {
  final snapshot = <String, Object?>{};
  final reader = _AtVersion(0);
  final executor = NativeDatabase(
    file,
    setup: (raw) {
      final version =
          (raw.select('PRAGMA user_version') as Iterable).first['user_version']
              as int;
      reader.schemaVersion = version;
      snapshot['user_version'] = version;
      final schema = [
        for (final r
            in raw.select(
                  'SELECT sql FROM sqlite_master WHERE sql IS NOT NULL ORDER BY name',
                )
                as Iterable)
          r['sql'],
      ];
      snapshot['schema'] = schema;
      for (final table in _columnsOf(raw).keys) {
        snapshot['rows $table'] = [
          for (final r
              in raw.select('SELECT * FROM "$table" ORDER BY 1') as Iterable)
            {...(r as Map<String, Object?>)},
        ];
      }
    },
  );
  await executor.ensureOpen(reader);
  await executor.close();
  return snapshot;
}

Future<AppDatabase> _openUpgraded(File file) async {
  final db = AppDatabase.forTesting(NativeDatabase(file));
  await db.customSelect('SELECT 1').get(); // runs the migration
  return db;
}

Future<int> _userVersion(DatabaseConnectionUser db) async =>
    (await db.customSelect('PRAGMA user_version').getSingle()).read<int>(
      'user_version',
    );

/// Tables with their columns, indexes and triggers, independent of the
/// column order that ALTER TABLE leaves behind.
Future<Map<String, Object>> _shape(DatabaseConnectionUser db) async {
  Future<List<Map<String, Object?>>> rows(String sql) async => [
    for (final r in await db.customSelect(sql).get()) r.data,
  ];
  final shape = <String, Object>{};
  for (final t in await rows(
    "SELECT name FROM sqlite_master WHERE type = 'table' "
    "AND name NOT LIKE 'sqlite_%' ORDER BY name",
  )) {
    final name = t['name']! as String;
    final columns = [
      for (final c in await rows('PRAGMA table_info("$name")'))
        '${c['name']} ${c['type']} notnull=${c['notnull']} '
            'default=${c['dflt_value']} pk=${c['pk']}',
    ]..sort();
    final keys = [
      for (final k in await rows('PRAGMA foreign_key_list("$name")'))
        '${k['from']}->${k['table']}.${k['to']}',
    ]..sort();
    shape['table $name'] = [...columns, ...keys];
  }
  for (final i in await rows(
    "SELECT name, tbl_name FROM sqlite_master WHERE type = 'index' "
    'AND sql IS NOT NULL ORDER BY name',
  )) {
    final name = i['name']! as String;
    final unique = (await rows(
      'PRAGMA index_list("${i['tbl_name']}")',
    )).firstWhere((r) => r['name'] == name)['unique'];
    final columns = [
      for (final c in await rows('PRAGMA index_info("$name")')) c['name'],
    ];
    shape['index $name'] =
        '${i['tbl_name']}(${columns.join(', ')}) unique=$unique';
  }
  for (final t in await rows(
    "SELECT name, sql FROM sqlite_master WHERE type = 'trigger' ORDER BY name",
  )) {
    shape['trigger ${t['name']}'] = (t['sql']! as String).replaceAll(
      RegExp(r'\s+'),
      ' ',
    );
  }
  return shape;
}

Future<Map<String, Object?>?> _row(
  DatabaseConnectionUser db,
  String table,
  String id,
) async =>
    (await db
            .customSelect(
              'SELECT * FROM "$table" WHERE id = ?',
              variables: [Variable.withString(id)],
            )
            .getSingleOrNull())
        ?.data;

/// Every value the old database held is read back unchanged, except the
/// directions the version-4 step rewrote to the current form.
Future<void> _expectRowsKept(
  DatabaseConnectionUser db,
  Map<String, Map<String, Object?>> rows,
  String table,
) async {
  for (final MapEntry(key: id, value: before) in rows.entries) {
    final after = await _row(db, table, id);
    expect(after, isNotNull, reason: '$table $id was lost');
    for (final MapEntry(:key, :value) in before.entries) {
      final expected =
          key == 'direction' && _legacyDirections.containsValue(value)
          ? _legacyDirections.entries.firstWhere((e) => e.value == value).key
          : value;
      expect(after![key], expected, reason: '$table $id.$key changed');
    }
  }
}

AppUser _appUser() => AppUser(
  id: _user,
  email: 'learner@example.invalid',
  username: 'learner',
  subscriptionType: SubscriptionType.free,
  createdAt: DateTime(2026),
);

Future<void> _seedStarterLists(AppDatabase db) async {
  final repo = VocabularyRepositoryImpl(
    db.vocabularyListDao,
    db.conceptDao,
    FakeRemote(),
    _user,
    db,
  );
  final container = ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      vocabularyRepositoryProvider.overrideWithValue(repo),
      ...signedInAs(_appUser()),
      syncOnLoginProvider.overrideWith((ref) async {}),
    ],
  );
  addTearDown(container.dispose);
  await container.read(starterSeederProvider).ensureSeededForPair('fr', 'ko');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized(); // rootBundle for the catalogue
  setUp(() => SharedPreferences.setMockInitialValues({}));

  late Map<String, Object> currentShape;
  setUpAll(() async {
    final fresh = AppDatabase.forTesting(NativeDatabase.memory());
    currentShape = await _shape(fresh);
    await fresh.close();
  });

  for (final version in _shippedVersions) {
    group('database left at version $version', () {
      late AppDatabase db;
      late Map<String, Map<String, Map<String, Object?>>> before;

      setUp(() async {
        final (file, rows) = await _oldDatabase(version);
        before = rows;
        db = await _openUpgraded(file);
        addTearDown(db.close);
      });

      test('an old database opens at the current schema', () async {
        expect(await _userVersion(db), db.schemaVersion);
        expect(await _shape(db), currentShape);
      });

      test('an upgraded database keeps its lists, names and pair', () async {
        await _expectRowsKept(
          db,
          before['vocabulary_lists']!,
          'vocabulary_lists',
        );
        final lists = {
          for (final l in await db.select(db.vocabularyListsTable).get())
            l.id: l,
        };
        expect(lists['list-fr-ko']!.name, 'Mes mots du marché');
        expect(
          (lists['list-fr-ko']!.langA, lists['list-fr-ko']!.langB),
          ('fr', 'ko'),
        );
        expect(lists['list-fr-ko']!.origin, 'user');
        if (version >= 10) {
          expect(
            (lists['list-en-fr']!.langA, lists['list-en-fr']!.langB),
            ('en', 'fr'),
          );
        }
      });

      test('an upgraded database keeps its words and variants', () async {
        await _expectRowsKept(db, before['concepts']!, 'concepts');
        await _expectRowsKept(db, before['word_variants']!, 'word_variants');
        final variants = {
          for (final v in await db.select(db.wordVariantsTable).get()) v.id: v,
        };
        expect(variants['variant-bap']!.word, '밥');
        expect(variants['variant-riz']!.word, 'riz');
        // Before version 9 examples lived on the concept; they move onto the
        // primary French and Korean variants.
        expect(variants['variant-bap']!.example, '밥을 먹어요.');
        expect(variants['variant-riz']!.example, 'Je mange du riz.');
      });

      test('an upgraded database keeps review dates and FSRS states', () async {
        await _expectRowsKept(
          db,
          before['variant_progress']!,
          'variant_progress',
        );
        final progress = {
          for (final p in await db.select(db.variantProgressTable).get())
            p.id: p,
        };
        final bap = progress['progress-bap']!;
        expect(bap.direction, 'fr>ko');
        expect(bap.state, 'review');
        expect(
          bap.nextReview,
          DateTime.fromMillisecondsSinceEpoch(_nextReview * 1000),
        );
        expect(
          (bap.stability, bap.difficulty, bap.reps, bap.lapses),
          (3.5, 6.25, 3, 1),
        );
        expect(progress['progress-riz']!.direction, 'ko>fr');
      });

      test('an upgraded database keeps past study sessions', () async {
        final sessions = await db.select(db.quizSessionsTable).get();
        if (version < 2) {
          // Version 1 had no history table: there was nothing to keep.
          expect(sessions, isEmpty);
          return;
        }
        await _expectRowsKept(db, before['quiz_sessions']!, 'quiz_sessions');
        expect(sessions.single.listName, 'Mes mots du marché');
        // Its words were not kept then: its summary says so.
        expect(sessions.single.words, isNull);
        expect(
          sessions.single.completedAt,
          DateTime.fromMillisecondsSinceEpoch(_completed * 1000),
        );
      });

      test('an upgraded database keeps grammar rule mastery', () async {
        final rules = await db.select(db.grammarProgressTable).get();
        if (version < 10) {
          // Grammar progress arrived at version 7, never shipped before 10.
          expect(rules, isEmpty);
          return;
        }
        await _expectRowsKept(
          db,
          before['grammar_progress']!,
          'grammar_progress',
        );
        expect(rules.single.ruleId, 'ko-particle-subject');
        expect(
          rules.single.masteredAt,
          DateTime.fromMillisecondsSinceEpoch(_mastered * 1000),
        );
      });
    });
  }

  test(
    'an upgrade that fails midway leaves the old database intact and the next launch upgrades it',
    () async {
      // Two devices once reviewed the same card offline: the version-11 step
      // deletes the older copy. A fault on that delete stops the upgrade
      // after the step has already added a column.
      final (file, _) = await _oldDatabase(
        10,
        extra: (raw) {
          _insert(raw, 'variant_progress', {
            'id': 'progress-bap-older-copy',
            'user_id': _user,
            'variant_id': 'variant-bap',
            'direction': 'fr>ko',
            'is_synced': 1,
            'created_at': _created,
            'updated_at': _created,
          });
          raw.execute(
            'CREATE TRIGGER injected_fault BEFORE DELETE ON variant_progress '
            "BEGIN SELECT RAISE(ABORT, 'disk fault'); END",
          );
        },
      );
      final before = await _snapshot(file);

      final failing = AppDatabase.forTesting(NativeDatabase(file));
      await expectLater(
        failing.customSelect('SELECT 1').get(),
        throwsA(anything),
      );
      await failing.close();
      expect(await _snapshot(file), before);

      final cleared = NativeDatabase(
        file,
        setup: (raw) => raw.execute('DROP TRIGGER injected_fault'),
      );
      await cleared.ensureOpen(_AtVersion(10));
      await cleared.close();
      final db = await _openUpgraded(file);
      addTearDown(db.close);
      expect(await _userVersion(db), db.schemaVersion);
      expect(await _row(db, 'variant_progress', 'progress-bap'), isNotNull);
      expect(
        await _row(db, 'variant_progress', 'progress-bap-older-copy'),
        isNull,
      );
    },
  );

  test(
    'an app killed right after the upgrade commits still opens at the next launch',
    () async {
      final (file, _) = await _oldDatabase(10);
      // Let the upgrade transaction commit, then lose every later write, as
      // if the app were killed: drift's own version stamp comes after it.
      var commits = 0;
      final killed = AppDatabase.forTesting(
        NativeDatabase(
          file,
          setup: (raw) => raw.commitFilter = () => ++commits == 1,
        ),
      );
      try {
        await killed.customSelect('SELECT 1').get();
      } catch (_) {
        // The lost write may surface as an error; the process is gone anyway.
      }
      await killed.close();
      expect(
        commits,
        greaterThan(1),
        reason: 'the kill must follow the upgrade',
      );
      // The state the kill must leave: the upgrade itself is committed.
      final killedState = await _snapshot(file);
      expect(killedState['user_version'], killed.schemaVersion);
      expect(
        (killedState['schema']! as List).any(
          (sql) => '$sql'.contains('"imported_from_share_token"'),
        ),
        isTrue,
        reason: 'the version-11 column shows the upgrade was committed',
      );

      final db = await _openUpgraded(file);
      addTearDown(db.close);
      expect(await _userVersion(db), db.schemaVersion);
      expect(await _row(db, 'vocabulary_lists', 'list-fr-ko'), isNotNull);
    },
  );

  for (final version in [10, 15]) {
    test(
      'starter lists seeded before an upgrade are not seeded twice (v$version)',
      () async {
        // The starter rows the seeder writes today, as the old app stored them.
        final source = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(source.close);
        await _seedStarterLists(source);
        final seeded = <String, List<Map<String, Object?>>>{
          for (final table in ['vocabulary_lists', 'concepts', 'word_variants'])
            table: [
              for (final r
                  in await source.customSelect('SELECT * FROM "$table"').get())
                {...r.data},
            ],
        };
        // Versions 10 to 15 gave every imported row a random id; only the
        // seed ids tie these rows to the catalogue.
        final oldIds = <Object?, String>{};
        String oldId(Object? id) => oldIds.putIfAbsent(
          id,
          () =>
              '00000000-0000-4000-8000-'
              '${oldIds.length.toString().padLeft(12, '0')}',
        );
        for (final rows in seeded.values) {
          for (final row in rows) {
            row['id'] = oldId(row['id']);
            for (final key in ['list_id', 'concept_id']) {
              if (row.containsKey(key)) row[key] = oldId(row[key]);
            }
          }
        }
        final (file, _) = await _oldDatabase(
          version,
          withLearnerData: false,
          extra: (raw) {
            final columns = _columnsOf(raw);
            for (final MapEntry(key: table, value: rows) in seeded.entries) {
              for (final row in rows) {
                _insert(raw, table, {
                  for (final e in row.entries)
                    if (columns[table]!.contains(e.key)) e.key: e.value,
                });
              }
            }
          },
        );
        final db = await _openUpgraded(file);
        addTearDown(db.close);

        // Without the "already seeded" flag (a new flag key or cleared
        // preferences), only the stored seed ids can prevent a second copy.
        SharedPreferences.setMockInitialValues({});
        await _seedStarterLists(db);

        final lists = await db.select(db.vocabularyListsTable).get();
        expect(lists, hasLength(seeded['vocabulary_lists']!.length));
        expect(
          lists.map((l) => l.id).toSet(),
          seeded['vocabulary_lists']!.map((r) => r['id']).toSet(),
        );
        expect(
          await db.select(db.conceptsTable).get(),
          hasLength(seeded['concepts']!.length),
        );
        expect(
          await db.select(db.wordVariantsTable).get(),
          hasLength(seeded['word_variants']!.length),
        );
      },
    );
  }

  // V1-03: the local profile table (schema 17) is additive, like the place of
  // the words (schema 18) and the words of a session (schema 19). An older build that opens a current file keeps every
  // row, the profile and the order of the words included, and the next V1
  // launch finds them again.
  test('a current file opened by an older build keeps every row, and the '
      'next V1 launch keeps its profile', () async {
    final (file, before) = await _oldDatabase(16);
    final upgraded = await _openUpgraded(file);
    final profile = await upgraded.localProfileDao.ensureProfile(
      lastSessionOwner: null,
      newId: () => fail('the existing owner is taken over'),
      now: DateTime(2026, 12, 18),
    );
    expect((profile.id, profile.source), (_user, 'taken_over'));
    await upgraded.customStatement(
      "UPDATE concepts SET position = 3 WHERE id = 'concept-rice'",
    );
    await upgraded.customStatement(
      "UPDATE quiz_sessions SET words = 'kept' WHERE id = 'session-1'",
    );
    await upgraded.close();
    final current = await _snapshot(file);

    final older = _OlderBuild(NativeDatabase(file));
    await older.customSelect('SELECT 1').get();
    expect(await _userVersion(older), 16);
    await older.close();
    final downgraded = await _snapshot(file);
    expect(downgraded['schema'], current['schema']);
    for (final key in current.keys.where((k) => k.startsWith('rows '))) {
      expect(downgraded[key], current[key], reason: key);
    }

    final again = await _openUpgraded(file);
    addTearDown(again.close);
    expect(await _userVersion(again), again.schemaVersion);
    expect(await _shape(again), currentShape);
    final kept = await again.localProfileDao.ensureProfile(
      lastSessionOwner: 'someone-else',
      newId: () => fail('the profile already exists'),
      now: DateTime(2027),
    );
    expect(kept, profile);
    expect((await _row(again, 'concepts', 'concept-rice'))!['position'], 3);
    expect((await _row(again, 'quiz_sessions', 'session-1'))!['words'], 'kept');
    for (final table in before.keys) {
      await _expectRowsKept(again, before[table]!, table);
    }
  });
}
