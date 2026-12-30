import 'package:drift/drift.dart'
    show ApplyInterceptor, QueryExecutor, QueryInterceptor, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/errors/failure.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/data/repositories/vocabulary_repository_impl.dart';

import '../helpers/fake_remote.dart';

/// How SQLite reads the known words: one line per table it goes through.
class _KnownWordsPlan extends QueryInterceptor {
  List<String> steps = const [];

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    if (statement.contains('AS known')) {
      steps = [
        for (final row in await executor.runSelect(
          'EXPLAIN QUERY PLAN $statement',
          args,
        ))
          row['detail']! as String,
      ];
    }
    return super.runSelect(executor, statement, args);
  }
}

/// "You know N words out of M" on the Today screen (HOME-20), read from the
/// real database.
void main() {
  late AppDatabase db;
  late VocabularyRepositoryImpl repo;
  late _KnownWordsPlan plan;

  setUp(() {
    plan = _KnownWordsPlan();
    db = AppDatabase.forTesting(NativeDatabase.memory().interceptWith(plan));
    repo = VocabularyRepositoryImpl(
      db.vocabularyListDao,
      db.conceptDao,
      FakeRemote(),
      'u',
      db,
    );
  });
  tearDown(() => db.close());

  Future<String> list({String langA = 'fr', String langB = 'ko'}) async =>
      (await repo.createList(
        name: 'List $langA $langB',
        langA: langA,
        langB: langB,
      )).valueOrNull!.id;

  /// Adds a word, with one card per state given: the first one asks in
  /// [langA], the second one in [langB].
  Future<String> word(
    String listId,
    String a,
    String b, {
    List<String> states = const [],
    String langA = 'fr',
    String langB = 'ko',
  }) async {
    final concept = (await repo.addConceptWithVariants(
      listId: listId,
      wordA: a,
      wordB: b,
      langA: langA,
      langB: langB,
    )).valueOrNull!;
    final variants = await db.conceptDao.getVariantsByConcept(concept.id);
    for (final (i, state) in states.indexed) {
      final (asked, answered) = i == 0 ? (langA, langB) : (langB, langA);
      await db.progressDao.upsert(
        VariantProgressTableCompanion.insert(
          id: '${concept.id}-$i',
          userId: 'u',
          variantId: variants.singleWhere((v) => v.langCode == asked).id,
          direction: '$asked>$answered',
          state: Value(state),
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        ),
      );
    }
    return concept.id;
  }

  Future<({int known, int total})> read([
    String langA = 'fr',
    String langB = 'ko',
  ]) => db.progressDao.watchKnownWords('u', langA, langB).first;

  test('no list counts no word', () async {
    expect(await read(), (known: 0, total: 0));
  });

  test('a word is known once one of its cards left the learning phase, '
      'and counts once', () async {
    final id = await list();
    await word(id, 'pomme', '사과', states: ['review', 'review']);
    await word(id, 'poire', '배', states: ['learning', 'relearning']);
    await word(id, 'eau', '물', states: ['learning']);
    await word(id, 'pain', '빵');
    expect(await read(), (known: 2, total: 4));
  });

  test('only the words of the pair count, whatever its direction', () async {
    await word(await list(), 'pomme', '사과', states: ['review']);
    await word(
      await list(langA: 'en'),
      'water',
      '물',
      states: ['review'],
      langA: 'en',
    );
    expect(await read(), (known: 1, total: 1));
    expect(await read('en'), (known: 1, total: 1));
    expect(await read('ko', 'fr'), (known: 0, total: 0));
  });

  test('each word reads its own cards, not every card studied', () async {
    await word(await list(), 'pomme', '사과', states: ['review']);
    await read();
    expect(
      plan.steps,
      contains(
        allOf(
          startsWith('SEARCH p '),
          contains('idx_progress_identity (user_id=? AND variant_id=?)'),
        ),
      ),
    );
  });

  test('a deleted word and a deleted list leave the count at once', () async {
    final kept = await list();
    final deleted = await list();
    await word(kept, 'pomme', '사과', states: ['review']);
    final gone = await word(kept, 'poire', '배', states: ['review']);
    await word(deleted, 'eau', '물', states: ['review']);
    final counts = <({int known, int total})>[];
    final watching = db.progressDao
        .watchKnownWords('u', 'fr', 'ko')
        .listen(counts.add);
    await pumpEventQueue();
    await repo.deleteList(deleted);
    await pumpEventQueue();
    await repo.deleteConcept(gone);
    await pumpEventQueue();
    await watching.cancel();
    expect(counts.first, (known: 3, total: 3));
    expect(counts, contains((known: 2, total: 2)));
    expect(counts.last, (known: 1, total: 1));
  });
}
