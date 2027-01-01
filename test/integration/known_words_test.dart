import 'dart:async';

import 'package:drift/drift.dart'
    show ApplyInterceptor, QueryExecutor, QueryInterceptor, Value;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/errors/failure.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/data/repositories/progress_repository_impl.dart';
import 'package:ponderin/data/repositories/vocabulary_repository_impl.dart';
import 'package:ponderin/domain/entities/variant_progress.dart';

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

  test(
    'each list counts its known words, and says if it was started',
    () async {
      final market = await list();
      await word(market, 'pomme', '사과', states: ['review', 'learning']);
      await word(market, 'poire', '배', states: ['learning']);
      final begun = await list();
      await word(begun, 'eau', '물', states: ['learning']);
      final fresh = await list();
      await word(fresh, 'pain', '빵');
      final empty = await list();
      expect(await db.progressDao.watchListProgress('u').first, {
        market: (known: 1, total: 2, started: true),
        begun: (known: 0, total: 1, started: true),
        fresh: (known: 0, total: 1, started: false),
        empty: (known: 0, total: 0, started: false),
      });
      expect(await db.progressDao.watchListProgress('other').first, isEmpty);
    },
  );

  test('the known words of one list are named', () async {
    final market = await list();
    final apple = await word(market, 'pomme', '사과', states: ['review']);
    await word(market, 'poire', '배', states: ['learning']);
    await word(await list(), 'eau', '물', states: ['review']);
    expect(await db.progressDao.watchKnownConcepts('u', market).first, {apple});
    expect(
      await db.progressDao.watchKnownConcepts('other', market).first,
      <String>{},
    );
  });

  test('the pond shows the words of the pair one by one, list by list in the '
      'order of each list, with their state and first review', () async {
    final market = await list();
    final apple = await word(
      market,
      'pomme',
      '사과',
      states: ['review', 'review'],
    );
    final pear = await word(market, 'poire', '배', states: ['learning']);
    final drinks = await list();
    final water = await word(drinks, 'eau', '물');
    await word(
      await list(langA: 'en'),
      'bread',
      '빵',
      states: ['review'],
      langA: 'en',
    );
    for (final (card, day) in [('$apple-0', 9), ('$apple-1', 5)]) {
      await (db.update(
        db.variantProgressTable,
      )..where((p) => p.id.equals(card))).write(
        VariantProgressTableCompanion(
          nextReview: Value(DateTime(2026, 2, day)),
        ),
      );
    }
    await db.conceptDao.reorder(market, [pear, apple]);

    final words = await db.progressDao.watchPondWords('u', 'fr', 'ko').first;
    expect(words, [
      (
        id: pear,
        listId: market,
        listName: 'List fr ko',
        base: 'poire',
        target: '배',
        known: false,
        nextReview: null,
      ),
      (
        id: apple,
        listId: market,
        listName: 'List fr ko',
        base: 'pomme',
        target: '사과',
        known: true,
        nextReview: DateTime(2026, 2, 5),
      ),
      (
        id: water,
        listId: drinks,
        listName: 'List fr ko',
        base: 'eau',
        target: '물',
        known: false,
        nextReview: null,
      ),
    ]);
    // The same figures as on Today.
    expect(await read(), (known: 1, total: 3));
    expect(
      await db.progressDao.watchPondWords('other', 'fr', 'ko').first,
      isEmpty,
    );
  });

  test(
    'the pond follows a grade and a deletion, the oldest list first',
    () async {
      final recent = await list();
      final apple = await word(recent, 'pomme', '사과', states: ['learning']);
      final pear = await word(recent, 'poire', '배');
      final old = await list();
      final water = await word(old, 'eau', '물');
      await (db.update(
        db.vocabularyListsTable,
      )..where((l) => l.id.equals(old))).write(
        VocabularyListsTableCompanion(createdAt: Value(DateTime(2020))),
      );

      final shown = StreamIterator(
        db.progressDao
            .watchPondWords('u', 'fr', 'ko')
            .map((words) => [for (final word in words) (word.id, word.known)]),
      );
      addTearDown(shown.cancel);
      Future<void> shows(List<(String, bool)> words) async {
        do {
          expect(await shown.moveNext(), isTrue);
        } while (!listEquals(shown.current, words));
      }

      await shows([(water, false), (apple, false), (pear, false)]);
      await (db.update(db.variantProgressTable)
            ..where((p) => p.id.equals('$apple-0')))
          .write(const VariantProgressTableCompanion(state: Value('review')));
      await shows([(water, false), (apple, true), (pear, false)]);
      await repo.deleteConcept(pear);
      await shows([(water, false), (apple, true)]);
      await repo.deleteList(old);
      await shows([(apple, true)]);
    },
    timeout: const Timeout(Duration(seconds: 20)),
  );

  group('a session on the words to study of a list', () {
    Future<Set<String>> asked(String listId, {int limit = 20}) async {
      final result =
          await ProgressRepositoryImpl(
            db.progressDao,
            db.conceptDao,
            FakeRemote(),
            'u',
          ).getDueCards(
            userId: 'u',
            listId: listId,
            direction: const QuizDirection(
              questionLang: 'fr',
              answerLang: 'ko',
            ),
            limit: limit,
            includeScheduled: true,
            toStudyOnly: true,
          );
      final variants = await db.conceptDao.getVariantsByIds([
        for (final card in result.valueOrNull!) card.variantId,
      ]);
      return {for (final variant in variants) variant.word};
    }

    test('leaves out the words already known, in either direction', () async {
      final id = await list();
      await word(id, 'pomme', '사과', states: ['review']);
      await word(id, 'sel', '소금', states: ['learning', 'review']);
      await word(id, 'poire', '배', states: ['learning']);
      await word(id, 'pain', '빵');
      expect(await asked(id), {'poire', 'pain'});
    });

    test('takes the whole list once every word is known', () async {
      final id = await list();
      await word(id, 'pomme', '사과', states: ['review']);
      await word(id, 'poire', '배', states: ['review']);
      expect(await asked(id), {'pomme', 'poire'});
    });
  });
}
