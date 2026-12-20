// ignore_for_file: invalid_use_of_internal_member

import 'dart:convert' show jsonEncode;

import 'package:drift/drift.dart'
    show ApplyInterceptor, QueryExecutor, QueryInterceptor;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';
import 'package:ponderin/core/errors/app_exception.dart';
import 'package:ponderin/core/errors/failure.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/data/datasources/local/daos/vocabulary_list_dao.dart';
import 'package:ponderin/data/datasources/remote/vocabulary_remote_datasource.dart';
import 'package:ponderin/data/repositories/progress_repository_impl.dart';
import 'package:ponderin/data/repositories/vocabulary_repository_impl.dart';
import 'package:ponderin/domain/entities/variant_progress.dart';
import 'package:ponderin/data/seed/starter_identity.dart';
import 'package:ponderin/data/sync/vocabulary_sync_ids.dart';
import 'package:ponderin/domain/entities/vocabulary_list.dart';
import '../helpers/fake_remote.dart';

// ---------------------------------------------------------------------------
// Fake remote — all calls succeed with empty data (no real network needed).
// ---------------------------------------------------------------------------
class _FakeRemote extends FakeRemote {
  @override
  Future<ProvisionedAudio?> provisionAudio(
    String variantId, {
    required String ownerId,
  }) async => null;
  @override
  Future<Result<int>> fetchPullRevision(
    String ownerId, {
    required VocabularyNetworkBudget budget,
  }) async => const Success(0);

  @override
  Future<Result<List<Map<String, dynamic>>>> fetchLists(
    String ownerId, {
    VocabularyNetworkBudget? budget,
  }) async => const Success([]);

  @override
  Future<Result<Map<String, dynamic>>> upsertList(
    Map<String, dynamic> data, {
    bool insertOnly = false,
    Map<String, dynamic>? changes,
  }) async => Success(data);

  @override
  Future<Result<List<Map<String, dynamic>>>> fetchConcepts(
    String listId, {
    required String ownerId,
    VocabularyNetworkBudget? budget,
  }) async => const Success([]);

  @override
  Future<Result<Map<String, dynamic>>> upsertConcept(
    Map<String, dynamic> data, {
    bool insertOnly = false,
    Map<String, dynamic>? changes,
  }) async => Success(data);

  @override
  Future<Result<Map<String, dynamic>>> upsertVariant(
    Map<String, dynamic> data, {
    bool insertOnly = false,
    Map<String, dynamic>? changes,
  }) async => Success(data);

  @override
  Future<Result<List<Map<String, dynamic>>>> fetchProgress(
    String userId, {
    VocabularyNetworkBudget? budget,
  }) async => const Success([]);

  @override
  Future<Result<Map<String, dynamic>>> upsertProgress(
    Map<String, dynamic> data,
  ) async => Success(data);

  @override
  Future<Result<void>> upsertReviewEvent(Map<String, dynamic> data) async =>
      const Success(null);

  @override
  Future<Result<Map<String, dynamic>?>> fetchPublicListByToken(
    String token,
  ) async => const Success(null);
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------
const _kUserId = 'test-user-abc123';

class _VocabularyReads extends QueryInterceptor {
  final reads = <({String sql, int rows, String plan})>[];
  bool recording = false;

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    final rows = await super.runSelect(executor, statement, args);
    if (recording &&
        RegExp(
          r'\b(vocabulary_lists|concepts|word_variants)\b',
        ).hasMatch(statement)) {
      final plan = await executor.runSelect(
        'EXPLAIN QUERY PLAN $statement',
        args,
      );
      reads.add((
        sql: statement,
        rows: rows.length,
        plan: plan.map((row) => row['detail']).join('\n'),
      ));
    }
    return rows;
  }
}

/// Fails the [failAt]-th write into word_variants, as a full disk or a
/// SQLite error would in the middle of an import.
class _FailingVariantWrite extends QueryInterceptor {
  _FailingVariantWrite(this.failAt);

  final int failAt;
  int variantWrites = 0;

  @override
  Future<int> runInsert(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    if (RegExp(r'\bword_variants\b').hasMatch(statement) &&
        ++variantWrites == failAt) {
      throw StateError('disk I/O error');
    }
    return super.runInsert(executor, statement, args);
  }
}

Map<String, dynamic> _makeJson({
  int conceptCount = 3,
  int frVariantsPerConcept = 1,
  int koVariantsPerConcept = 1,
  String? name,
}) => {
  'version': 1,
  'list': {
    'name': name ?? 'Test List',
    'description': 'A test list',
    'concepts': List.generate(
      conceptCount,
      (i) => {
        'category': 'test',
        'notes': i.isEven ? 'note $i' : null,
        'exampleFr': 'French example $i',
        'exampleKo': 'Korean example $i',
        'variants': [
          ...List.generate(
            frVariantsPerConcept,
            (j) => {
              'word': 'fr_${i}_$j',
              'langCode': 'fr',
              'registerTag': j == 0 ? 'neutral' : 'informal',
              'isPrimary': j == 0,
              'position': j,
            },
          ),
          ...List.generate(
            koVariantsPerConcept,
            (j) => {
              'word': 'ko_${i}_$j',
              'langCode': 'ko',
              'registerTag': j == 0 ? 'formal' : 'informal',
              'isPrimary': j == 0,
              'position': j,
            },
          ),
        ],
      },
    ),
  },
};

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------
void main() {
  late AppDatabase db;
  late _VocabularyReads probe;
  late VocabularyRepositoryImpl repo;

  setUp(() {
    probe = _VocabularyReads();
    db = AppDatabase.forTesting(NativeDatabase.memory().interceptWith(probe));
    repo = VocabularyRepositoryImpl(
      db.vocabularyListDao,
      db.conceptDao,
      _FakeRemote(),
      _kUserId,
      db,
    );
  });

  tearDown(() => db.close());

  // ── importFromJson ────────────────────────────────────────────────────────

  group('importFromJson', () {
    test(
      'a small starter import aliases only collisions in a large foreign cache',
      () async {
        const owner = _kUserId;
        const seedList = 'greetings';
        const seedConcept = 'hello';
        final wireListId = const Uuid().v5(
          Namespace.url.value,
          jsonEncode(['ponderin', 'starter', owner, 'fr', 'ko', seedList]),
        );
        final wireConceptId = starterConceptId(wireListId, seedConcept);
        final wireFrId = starterVariantId(wireConceptId, 'fr', 0, 0);
        final wireKoId = starterVariantId(wireConceptId, 'ko', 0, 0);
        await db.transaction(() async {
          await db.customStatement(
            '''
          INSERT INTO vocabulary_lists (id, owner_id, name, is_synced, created_at, updated_at)
          VALUES (?, 'foreign-owner', 'Foreign list', 1, 1, 1)
          ''',
            [wireListId],
          );
          await db.customStatement(
            '''
          WITH RECURSIVE ids(n) AS (
            VALUES(0) UNION ALL SELECT n+1 FROM ids WHERE n < 33999
          )
          INSERT INTO concepts (id, list_id, notes, is_synced, created_at, updated_at)
          SELECT CASE WHEN n = 0 THEN ? ELSE 'cached-' || n END, ?, 'Foreign note', 1, 1, 1
          FROM ids
          ''',
            [wireConceptId, wireListId],
          );
          await db.customStatement(
            '''
          INSERT INTO word_variants (id, concept_id, word, lang_code, is_synced, created_at, updated_at)
          SELECT CASE WHEN id = ? THEN ? ELSE id || '-fr' END, id, 'Foreign word', 'fr', 1, 1, 1
          FROM concepts
          UNION ALL
          SELECT id || '-ko', id, 'Foreign word', 'ko', 1, 1, 1 FROM concepts
          ''',
            [wireConceptId, wireFrId],
          );
        });
        final payload = {
          'list': {
            'name': 'Salutations',
            'seed_id': seedList,
            'concepts': [
              {
                'seed_id': seedConcept,
                'variants': [
                  {'lang_code': 'fr', 'word': 'bonjour'},
                  {'lang_code': 'ko', 'word': '안녕하세요'},
                ],
              },
            ],
          },
        };
        probe.recording = true;
        final result = await repo.importFromJson(payload, origin: 'starter');
        probe.recording = false;
        final list = result.valueOrNull!;
        expect(list.ownerId, owner);
        expect(list.id, isNot(wireListId));
        final concept = (await db.conceptDao.getConceptsByList(list.id)).single;
        expect(concept.id, isNot(wireConceptId));
        final variants = await db.conceptDao.getVariantsByConcept(concept.id);
        final fr = variants.singleWhere((row) => row.langCode == 'fr');
        final ko = variants.singleWhere((row) => row.langCode == 'ko');
        expect(fr.id, isNot(wireFrId));
        expect(fr.word, 'bonjour');
        expect(ko.id, wireKoId);
        final aliases = await VocabularySyncIds.load(db, owner);
        expect(aliases.wireId(SyncedVocabularyRow.list, list.id), wireListId);
        expect(
          aliases.wireId(SyncedVocabularyRow.concept, concept.id),
          wireConceptId,
        );
        expect(aliases.wireId(SyncedVocabularyRow.variant, fr.id), wireFrId);
        expect(
          (await db.vocabularyListDao.getById(wireListId))!.ownerId,
          'foreign-owner',
        );
        expect(
          (await db.conceptDao.getById(wireConceptId))!.notes,
          'Foreign note',
        );
        expect(
          (await db.conceptDao.getVariantById(wireFrId))!.word,
          'Foreign word',
        );
        expect(probe.reads.fold(0, (sum, read) => sum + read.rows), 7);
        final variantsLookup = probe.reads
            .where((read) => read.sql.contains('word_variants w CROSS JOIN'))
            .single;
        expect(variantsLookup.rows, 1);
        expect(variantsLookup.plan, contains('SEARCH w USING INDEX'));
        expect(variantsLookup.plan, contains('SEARCH c USING INDEX'));
        expect(variantsLookup.plan, contains('SEARCH l USING INDEX'));
        final repeated = await repo.importFromJson(payload, origin: 'starter');
        expect(repeated.valueOrNull?.id, list.id);
        expect(
          (await db.conceptDao.getConceptsByList(list.id)).single.id,
          concept.id,
        );
      },
    );

    test('returns Success with correct name and wordCount', () async {
      final result = await repo.importFromJson(_makeJson(conceptCount: 5));

      expect(result, isA<Success<VocabularyList>>());
      final list = (result as Success<VocabularyList>).value;
      expect(list.name, 'Test List');
      expect(list.wordCount, 5);
      expect(list.ownerId, _kUserId);
    });

    test('inserts all concepts into the local DB', () async {
      final result = await repo.importFromJson(_makeJson(conceptCount: 10));
      final listId = (result as Success<VocabularyList>).value.id;

      final concepts = await db.conceptDao.getConceptsByList(listId);
      expect(
        concepts.length,
        10,
        reason: 'Expected 10 concepts in DB after import',
      );
    });

    test('inserts variants for every concept', () async {
      const fr = 2;
      const ko = 3;
      final result = await repo.importFromJson(
        _makeJson(
          conceptCount: 4,
          frVariantsPerConcept: fr,
          koVariantsPerConcept: ko,
        ),
      );
      final listId = (result as Success<VocabularyList>).value.id;
      final concepts = await db.conceptDao.getConceptsByList(listId);

      for (final concept in concepts) {
        final variants = await db.conceptDao.getVariantsByConcept(concept.id);
        expect(
          variants.length,
          fr + ko,
          reason: 'Concept ${concept.id} should have ${fr + ko} variants',
        );
      }
    });

    test('accepts snake_case payloads (seed assets / remote rows), including '
        'the language pair', () async {
      // Mirrors the exact shape of assets/seed/*.json — the shipped starter
      // content is snake_case while app exports are camelCase.
      final result = await repo.importFromJson({
        'list': {
          'name': 'Seed Slice',
          'description': 'desc',
          'lang_a': 'en',
          'lang_b': 'de',
          'concepts': [
            {
              'category': 'expression',
              'notes': 'a note',
              'example_fr': 'Bonjour, professeur !',
              'example_ko': '안녕하세요, 선생님!',
              'word_variants': [
                {
                  'word': 'hello',
                  'lang_code': 'en',
                  'is_primary': true,
                  'position': 0,
                },
                {
                  'word': 'hallo',
                  'lang_code': 'de',
                  'is_primary': true,
                  'position': 0,
                },
              ],
            },
          ],
        },
      });

      final list = (result as Success<VocabularyList>).value;
      expect(list.langA, 'en');
      expect(list.langB, 'de');
      final concepts = await db.conceptDao.getConceptsByList(list.id);
      expect(concepts.single.exampleFr, 'Bonjour, professeur !');
      expect(concepts.single.exampleKo, '안녕하세요, 선생님!');
      final variants = await db.conceptDao.getVariantsByConcept(
        concepts.single.id,
      );
      expect(variants.map((v) => v.langCode).toSet(), {'en', 'de'});
      expect(variants.every((v) => v.isPrimary), isTrue);
    });

    test('watchConcepts streams inserted concepts immediately', () async {
      final result = await repo.importFromJson(_makeJson(conceptCount: 7));
      final listId = (result as Success<VocabularyList>).value.id;

      final concepts = await repo.watchConcepts(listId).first;
      expect(concepts.length, 7);
    });

    test('list appears in watchMyLists after import', () async {
      await repo.importFromJson(_makeJson(name: 'My Unique List'));

      final lists = await repo.watchMyLists().first;
      expect(lists.any((l) => l.name == 'My Unique List'), true);
    });

    test('imported concepts are NOT soft-deleted (isDeleted=false)', () async {
      final result = await repo.importFromJson(_makeJson(conceptCount: 3));
      final listId = (result as Success<VocabularyList>).value.id;

      // watchByList filters is_deleted=false — should return all 3.
      final visibleConcepts = await db.conceptDao.getConceptsByList(listId);
      expect(visibleConcepts.length, 3);
    });

    test(
      'stores optional metadata fields (category, notes, examples)',
      () async {
        final result = await repo.importFromJson(_makeJson(conceptCount: 2));
        final listId = (result as Success<VocabularyList>).value.id;
        final concepts = await db.conceptDao.getConceptsByList(listId);

        // concept 0 has even index so has notes
        final withNotes = concepts.firstWhere((c) => c.notes != null);
        expect(withNotes.category, 'test');
        expect(withNotes.exampleFr, contains('French example'));
      },
    );

    // IO-12: a write that fails in the middle of an import leaves nothing
    // of it behind, and the list already there stays whole; the same file
    // imports whole once the write works again.
    test('a write failing midway leaves no half-created list', () async {
      // The healthy import below writes 6 variants: the 4th variant of the
      // broken import is the 10th write.
      final failing = _FailingVariantWrite(10);
      final brokenDb = AppDatabase.forTesting(
        NativeDatabase.memory().interceptWith(failing),
      );
      addTearDown(brokenDb.close);
      final brokenRepo = VocabularyRepositoryImpl(
        brokenDb.vocabularyListDao,
        brokenDb.conceptDao,
        _FakeRemote(),
        _kUserId,
        brokenDb,
      );
      final healthy = await brokenRepo.importFromJson(
        _makeJson(conceptCount: 3, name: 'Healthy'),
      );
      expect(healthy.isSuccess, isTrue);
      Future<List<List<Object?>>> rows() async => [
        for (final table in [
          'vocabulary_lists',
          'concepts',
          'word_variants',
          'variant_progress',
        ])
          (await brokenDb
                  .customSelect('SELECT * FROM $table ORDER BY id')
                  .get())
              .map((row) => row.data.values.toList())
              .toList(),
      ];
      final before = await rows();

      final result = await brokenRepo.importFromJson(
        _makeJson(conceptCount: 3, name: 'Broken'),
      );

      expect(failing.variantWrites, 10);
      expect(result, isA<Failure>());
      expect(await rows(), before);
      expect((await brokenRepo.watchMyLists().first).map((l) => l.name), [
        'Healthy',
      ]);

      final retry = await brokenRepo.importFromJson(
        _makeJson(conceptCount: 3, name: 'Broken'),
      );
      final list = (retry as Success<VocabularyList>).value;
      final concepts = await brokenDb.conceptDao.getConceptsByList(list.id);
      expect(concepts, hasLength(3));
      var variants = 0;
      for (final concept in concepts) {
        variants += (await brokenDb.conceptDao.getVariantsByConcept(
          concept.id,
        )).length;
      }
      expect(variants, 6);
    });

    test('returns Failure on missing "list" key', () async {
      final result = await repo.importFromJson({'not': 'valid'});
      expect(result, isA<Failure>());
    });

    test('returns Failure on completely empty map', () async {
      final result = await repo.importFromJson({});
      expect(result, isA<Failure>());
    });

    test('a nested field of the wrong type is refused as not an export, '
        'nothing written', () async {
      for (final Object list in [
        'not a list object',
        {'name': 42},
        {
          'name': 'Broken',
          'concepts': ['not a concept'],
        },
        {
          'name': 'Broken',
          'concepts': [
            {
              'variants': [
                {'word': 7, 'langCode': 'fr'},
              ],
            },
          ],
        },
      ]) {
        final result = await repo.importFromJson({'list': list});
        expect(result.exceptionOrNull, isA<ValidationException>());
      }
      expect(await repo.watchMyLists().first, isEmpty);
      for (final table in ['vocabulary_lists', 'concepts', 'word_variants']) {
        expect(
          await db.customSelect('SELECT id FROM $table').get(),
          isEmpty,
          reason: table,
        );
      }
    });

    test('empty concepts array creates list with wordCount=0', () async {
      final result = await repo.importFromJson({
        'list': {'name': 'Empty', 'concepts': []},
      });
      expect(result.isSuccess, true);
      expect((result as Success<VocabularyList>).value.wordCount, 0);
    });

    test('two imports of the same JSON create two separate lists', () async {
      final json = _makeJson(conceptCount: 3, name: 'Dupe');
      await repo.importFromJson(json);
      await repo.importFromJson(json);

      final lists = await repo.watchMyLists().first;
      expect(lists.where((l) => l.name == 'Dupe').length, 2);
    });
  });

  // ── exportToJson ──────────────────────────────────────────────────────────

  group('exportToJson', () {
    test('a 500-concept export reads the shared projection once', () async {
      final list = (await repo.importFromJson({
        'list': {
          'name': 'Ordered export',
          'langA': 'ko',
          'langB': 'fr',
          'concepts': [
            for (var i = 0; i < 500; i++)
              {
                'notes': 'row $i',
                'variants': [
                  if (i != 499) ...[
                    {'word': '단어 $i', 'langCode': 'ko', 'position': 0},
                    {
                      'word': 'mot $i',
                      'langCode': 'fr',
                      'position': 0,
                      'contextTags': ['m'],
                      'example': 'un mot',
                    },
                  ],
                  if (i == 0)
                    {'word': 'deleted', 'langCode': 'fr', 'position': 1},
                ],
              },
          ],
        },
      })).valueOrNull!;
      final rows = await db.conceptDao.getConceptsByList(list.id);
      await db.conceptDao.softDelete(
        rows.singleWhere((c) => c.notes == 'row 498').id,
      );
      final firstVariants = await db.conceptDao.getVariantsByConcept(
        rows.first.id,
      );
      await db.conceptDao.softDeleteVariant(
        firstVariants.singleWhere((v) => v.word == 'deleted').id,
      );
      await db.vocabularyListDao.rememberStarterAlias(
        StarterAliasKind.list,
        _kUserId,
        'old-list-id',
        list.id,
      );
      final foreign = VocabularyRepositoryImpl(
        db.vocabularyListDao,
        db.conceptDao,
        _FakeRemote(),
        'other-owner',
        db,
      );
      expect((await foreign.exportToJson(list.id)).isFailure, isTrue);

      probe.recording = true;
      final json = (await repo.exportToJson('old-list-id')).valueOrNull!;
      probe.recording = false;
      expect(
        probe.reads.where((read) => read.sql.contains('word_variants')),
        hasLength(1),
      );
      final exported = json['list'] as Map<String, dynamic>;
      expect(exported['langA'], 'ko');
      expect(exported['langB'], 'fr');
      final concepts = (exported['concepts'] as List)
          .cast<Map<String, dynamic>>();
      expect(concepts.map((c) => c['notes']), [
        for (var i = 0; i < 500; i++)
          if (i != 498) 'row $i',
      ]);
      final first = (concepts.first['variants'] as List)
          .cast<Map<String, dynamic>>();
      expect(first.map((v) => v['word']), ['mot 0', '단어 0']);
      expect(first.first['contextTags'], ['m']);
      expect(first.first['example'], 'un mot');
      expect(concepts.last['variants'], isEmpty);

      final watched = await repo.watchListWords('old-list-id').first;
      expect(watched.first.variants.map((v) => v.word), ['단어 0', 'mot 0']);
    });

    test('returns Failure for unknown listId', () async {
      final result = await repo.exportToJson('no-such-id');
      expect(result, isA<Failure>());
    });

    test(
      'exported JSON contains list name and correct concept count',
      () async {
        final importResult = await repo.importFromJson(
          _makeJson(conceptCount: 4),
        );
        final listId = (importResult as Success<VocabularyList>).value.id;

        final exportResult = await repo.exportToJson(listId);
        expect(exportResult.isSuccess, true);

        final json = (exportResult as Success<Map<String, dynamic>>).value;
        final concepts = (json['list'] as Map)['concepts'] as List;
        expect(concepts.length, 4);
      },
    );

    test(
      'round-trip: export then re-import preserves concepts and variants',
      () async {
        final original = _makeJson(
          conceptCount: 3,
          frVariantsPerConcept: 2,
          koVariantsPerConcept: 1,
          name: 'Round-trip',
        );
        final importResult1 = await repo.importFromJson(original);
        final listId1 = (importResult1 as Success<VocabularyList>).value.id;

        final exportResult = await repo.exportToJson(listId1);
        final json = (exportResult as Success<Map<String, dynamic>>).value;

        final importResult2 = await repo.importFromJson(json);
        final listId2 = (importResult2 as Success<VocabularyList>).value.id;

        final concepts = await db.conceptDao.getConceptsByList(listId2);
        expect(concepts.length, 3);

        for (final c in concepts) {
          final variants = await db.conceptDao.getVariantsByConcept(c.id);
          expect(
            variants.length,
            3,
            reason: '2 fr + 1 ko variants per concept',
          );
        }
      },
    );

    test('round-trip preserves the list language pair', () async {
      final importResult = await repo.importFromJson({
        'list': {
          'name': 'English to Korean',
          'langA': 'en',
          'langB': 'ko',
          'concepts': const [],
        },
      });
      final listId = (importResult as Success<VocabularyList>).value.id;

      final exported = await repo.exportToJson(listId);
      final reimported = await repo.importFromJson(
        (exported as Success<Map<String, dynamic>>).value,
      );

      final list = (reimported as Success<VocabularyList>).value;
      expect(list.langA, 'en');
      expect(list.langB, 'ko');
    });

    test('round-trip preserves a variant’s context tags and example', () async {
      final imported = (await repo.importFromJson({
        'list': {
          'name': 'Greetings',
          'concepts': [
            {
              'variants': [
                {
                  'word': 'salut',
                  'langCode': 'fr',
                  'contextTags': ['informal', 'greeting'],
                  'example': 'Salut Camille !',
                },
              ],
            },
          ],
        },
      })).valueOrNull!;
      final json = (await repo.exportToJson(imported.id)).valueOrNull!;
      final restored = (await repo.importFromJson(json)).valueOrNull!;
      final concept = (await db.conceptDao.getConceptsByList(
        restored.id,
      )).single;
      final variant = (await repo.getVariants(concept.id)).valueOrNull!.single;
      expect(variant.contextTags, ['informal', 'greeting']);
      expect(variant.example, 'Salut Camille !');
    });
  });

  // ── createConcept / deleteConc ────────────────────────────────────────────

  group('createConcept', () {
    test('inserted concept appears in watchConcepts', () async {
      final listResult = await repo.createList(name: 'Test', description: null);
      final listId = (listResult as Success<VocabularyList>).value.id;

      await repo.createConcept(listId: listId);
      final concepts = await repo.watchConcepts(listId).first;
      expect(concepts.length, 1);
    });
  });

  group('deleteConcept', () {
    test('soft-deleted concept disappears from watchConcepts', () async {
      final listResult = await repo.createList(name: 'Del', description: null);
      final listId = (listResult as Success<VocabularyList>).value.id;

      final cResult = await repo.createConcept(listId: listId);
      final conceptId = (cResult as Success).value.id;

      await repo.deleteConcept(conceptId);
      final concepts = await repo.watchConcepts(listId).first;
      expect(concepts.isEmpty, true);
    });
  });

  // ── wordCount on list card ────────────────────────────────────────────────

  group('wordCount reflects live concept count', () {
    test('adding 3 words → wordCount is 3', () async {
      final listId =
          ((await repo.createList(name: 'Counter', description: null))
                  as Success<VocabularyList>)
              .value
              .id;

      await repo.createConcept(listId: listId);
      await repo.createConcept(listId: listId);
      await repo.createConcept(listId: listId);

      final lists = await repo.watchMyLists().first;
      final list = lists.firstWhere((l) => l.id == listId);
      expect(list.wordCount, 3);
    });

    test('deleting 1 of 3 words → wordCount drops to 2', () async {
      final listId =
          ((await repo.createList(name: 'Counter', description: null))
                  as Success<VocabularyList>)
              .value
              .id;

      await repo.createConcept(listId: listId);
      await repo.createConcept(listId: listId);
      final conceptId =
          ((await repo.createConcept(listId: listId)) as Success).value.id;

      await repo.deleteConcept(conceptId);

      final lists = await repo.watchMyLists().first;
      final list = lists.firstWhere((l) => l.id == listId);
      expect(list.wordCount, 2);
    });

    test('deleting all words → wordCount is 0', () async {
      final listId =
          ((await repo.createList(name: 'Counter', description: null))
                  as Success<VocabularyList>)
              .value
              .id;

      final id1 =
          ((await repo.createConcept(listId: listId)) as Success).value.id;
      final id2 =
          ((await repo.createConcept(listId: listId)) as Success).value.id;

      await repo.deleteConcept(id1);
      await repo.deleteConcept(id2);

      final lists = await repo.watchMyLists().first;
      final list = lists.firstWhere((l) => l.id == listId);
      expect(list.wordCount, 0);
    });
  });

  group('a word already in the list', () {
    Future<String> listWithChat() async {
      final list =
          ((await repo.createList(name: 'Animaux')) as Success<VocabularyList>)
              .value;
      await repo.addConceptWithVariants(
        listId: list.id,
        wordA: 'chat',
        wordB: '고양이',
      );
      return list.id;
    }

    test('is refused as a duplicate, even with other case or spaces', () async {
      final listId = await listWithChat();
      for (final (a, b) in [('chat', '고양이'), (' Chat ', ' 고양이')]) {
        final result = await repo.addConceptWithVariants(
          listId: listId,
          wordA: a,
          wordB: b,
        );
        expect(result.exceptionOrNull, isA<DuplicateException>());
      }
      final list = (await repo.getListById(listId)).valueOrNull!;
      expect(list.wordCount, 1);
    });

    test('with another translation is a new word, not a duplicate', () async {
      final listId = await listWithChat();
      final result = await repo.addConceptWithVariants(
        listId: listId,
        wordA: 'chat',
        wordB: '채팅',
      );
      expect(result.isSuccess, isTrue);
      expect((await repo.getListById(listId)).valueOrNull!.wordCount, 2);
    });

    test('in another list is not a duplicate', () async {
      await listWithChat();
      final otherId = await listWithChat();
      expect((await repo.getListById(otherId)).valueOrNull!.wordCount, 1);
    });
  });

  group('an imported file', () {
    Map<String, dynamic> file(
      String langA,
      String langB,
      List<(String, String)> words,
    ) => {
      'version': 1,
      'list': {
        'name': 'Importée',
        'langA': langA,
        'langB': langB,
        'concepts': [
          for (final (a, b) in words)
            {
              'variants': [
                {
                  'word': a,
                  'langCode': langA,
                  'isPrimary': true,
                  'position': 0,
                },
                {
                  'word': b,
                  'langCode': langB,
                  'isPrimary': true,
                  'position': 0,
                },
              ],
            },
        ],
      },
    };

    Future<Set<(String, String)>> pairsOf(String listId, String langA) async {
      final words = await repo.watchListWords(listId).first;
      return {
        for (final word in words)
          (
            word.variants.firstWhere((v) => v.langCode == langA).word,
            word.variants.firstWhere((v) => v.langCode != langA).word,
          ),
      };
    }

    test('opens as a list with its words and their pairs', () async {
      final list = (await repo.importFromJson(
        file('fr', 'ko', [('lapin', '토끼'), ('cheval', '말')]),
      )).valueOrNull!;
      expect(list.name, 'Importée');
      expect(await pairsOf(list.id, 'fr'), {('lapin', '토끼'), ('cheval', '말')});
    });

    test('from another language pair keeps that pair and asks in its '
        'direction', () async {
      final list = (await repo.importFromJson(
        file('en', 'ja', [('cat', '猫')]),
      )).valueOrNull!;
      expect((list.langA, list.langB), ('en', 'ja'));
      expect(await pairsOf(list.id, 'en'), {('cat', '猫')});
      final progress = ProgressRepositoryImpl(
        db.progressDao,
        db.conceptDao,
        _FakeRemote(),
        _kUserId,
      );
      final cards = (await progress.getDueCards(
        userId: _kUserId,
        listId: list.id,
        direction: const QuizDirection(questionLang: 'en', answerLang: 'ja'),
        langA: 'en',
        langB: 'ja',
      )).valueOrNull!;
      expect(cards, hasLength(1));
      final asked = await db.conceptDao.getVariantById(cards.single.variantId);
      expect((asked!.word, asked.langCode), ('cat', 'en'));
    });

    test('saves its words in the composed Unicode form (WORD-04)', () async {
      // "été" with combining accents, and 여름 written as Hangul jamo.
      final list = (await repo.importFromJson(
        file('fr', 'ko', [
          ('e\u0301te\u0301', '\u110B\u1167\u1105\u1173\u11B7'),
        ]),
      )).valueOrNull!;
      expect(await pairsOf(list.id, 'fr'), {('été', '여름')});
    });
  });
}
