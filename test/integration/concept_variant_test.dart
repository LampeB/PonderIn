// ignore_for_file: invalid_use_of_internal_member

import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/errors/app_exception.dart';
import 'package:ponderin/core/errors/failure.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/data/models/word_variant_dto.dart';
import 'package:ponderin/data/repositories/vocabulary_repository_impl.dart';
import 'package:ponderin/domain/entities/concept.dart';
import 'package:ponderin/domain/entities/vocabulary_list.dart';
import 'package:ponderin/services/audio/audio_asset_path.dart';

import '../helpers/fake_remote.dart';

const _kUserId = 'test-user-abc123';

void main() {
  late AppDatabase db;
  late VocabularyRepositoryImpl repo;
  late VocabularyList list;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = VocabularyRepositoryImpl(
      db.vocabularyListDao,
      db.conceptDao,
      FakeRemote(),
      _kUserId,
      db,
    );
    list =
        ((await repo.createList(name: 'Test List', description: null))
                as Success<VocabularyList>)
            .value;
  });

  tearDown(() => db.close());

  test(
    'the list projection retains active empty concepts and excludes other accounts and tombstones',
    () async {
      final other = VocabularyRepositoryImpl(
        db.vocabularyListDao,
        db.conceptDao,
        FakeRemote(),
        'other-user',
        db,
      );
      final empty = (await repo.createConcept(listId: list.id)).valueOrNull!;
      final pair = (await repo.addConceptWithVariants(
        listId: list.id,
        wordA: 'chat',
        wordB: '고양이',
      )).valueOrNull!;
      var words = await repo.watchListWords(list.id).first;
      expect(words.map((word) => word.concept.id), [empty.id, pair.id]);
      expect(words.first.variants, isEmpty);
      expect(await other.watchListWords(list.id).first, isEmpty);

      final deleted = words.last.variants.first;
      expect((await repo.deleteVariant(deleted.id)).isSuccess, isTrue);
      words = await repo.watchListWords(list.id).first;
      expect(words.last.variants.single.id, isNot(deleted.id));
      expect((await repo.deleteConcept(pair.id)).isSuccess, isTrue);
      expect(
        (await repo.watchListWords(list.id).first).single.concept.id,
        empty.id,
      );
      expect((await repo.deleteList(list.id)).isSuccess, isTrue);
      expect(await repo.watchListWords(list.id).first, isEmpty);
    },
  );

  // ── addConceptWithVariants ────────────────────────────────────────────────

  group('addConceptWithVariants', () {
    test('concept and both variants are inserted atomically', () async {
      final result = await repo.addConceptWithVariants(
        listId: list.id,
        wordA: 'Bonjour',
        wordB: '안녕하세요',
      );
      expect(result.isSuccess, isTrue);
      final conceptId = (result as Success<Concept>).value.id;
      final variants = await db.conceptDao.getVariantsByConcept(conceptId);
      expect(variants.length, 2);
    });

    test('wordCount on the list increments to 1', () async {
      await repo.addConceptWithVariants(
        listId: list.id,
        wordA: 'Bonjour',
        wordB: '안녕하세요',
      );
      final lists = await repo.watchMyLists().first;
      expect(lists.first.wordCount, 1);
    });

    test('wordCount increments correctly for multiple adds', () async {
      await repo.addConceptWithVariants(
        listId: list.id,
        wordA: 'Bonjour',
        wordB: '안녕하세요',
      );
      await repo.addConceptWithVariants(
        listId: list.id,
        wordA: 'Merci',
        wordB: '감사합니다',
      );
      await repo.addConceptWithVariants(
        listId: list.id,
        wordA: 'Au revoir',
        wordB: '안녕히 가세요',
      );
      final lists = await repo.watchMyLists().first;
      expect(lists.first.wordCount, 3);
    });

    test('fr variant has langCode=fr and isPrimary=true', () async {
      final result = await repo.addConceptWithVariants(
        listId: list.id,
        wordA: 'Bonjour',
        wordB: '안녕하세요',
      );
      final conceptId = (result as Success<Concept>).value.id;
      final variants = await db.conceptDao.getVariantsByConcept(conceptId);
      final fr = variants.firstWhere((v) => v.word == 'Bonjour');
      expect(fr.langCode, 'fr');
      expect(fr.isPrimary, isTrue);
    });

    test('ko variant has langCode=ko and isPrimary=true', () async {
      final result = await repo.addConceptWithVariants(
        listId: list.id,
        wordA: 'Bonjour',
        wordB: '안녕하세요',
      );
      final conceptId = (result as Success<Concept>).value.id;
      final variants = await db.conceptDao.getVariantsByConcept(conceptId);
      final ko = variants.firstWhere((v) => v.word == '안녕하세요');
      expect(ko.langCode, 'ko');
      expect(ko.isPrimary, isTrue);
    });

    test('custom variants receive immutable private audio paths', () async {
      final result = await repo.addConceptWithVariants(
        listId: list.id,
        wordA: 'Bonjour',
        wordB: '안녕하세요',
      );
      final variants = await db.conceptDao.getVariantsByConcept(
        (result as Success<Concept>).value.id,
      );
      final fr = variants.firstWhere((v) => v.langCode == 'fr');
      final ko = variants.firstWhere((v) => v.langCode == 'ko');

      expect(
        fr.audioPath,
        AudioAssetPath.user(
          userId: _kUserId,
          variantId: fr.id,
          text: 'Bonjour',
          langCode: 'fr',
        ),
      );
      expect(
        ko.audioPath,
        AudioAssetPath.user(
          userId: _kUserId,
          variantId: ko.id,
          text: '안녕하세요',
          langCode: 'ko',
        ),
      );
    });

    test(
      'a pending pair update is checked inside the Add transaction',
      () async {
        final entered = Completer<void>();
        final release = Completer<void>();
        final update = db.transaction(() async {
          final row = (await db.vocabularyListDao.getById(list.id))!;
          await db.vocabularyListDao.upsert(
            row.copyWith(langA: 'ko', langB: 'fr').toCompanion(false),
          );
          entered.complete();
          await release.future;
        });
        await entered.future;
        final staleAdd = repo.addConceptWithVariants(
          listId: list.id,
          wordA: 'pomme',
          wordB: '사과',
          langA: 'fr',
          langB: 'ko',
        );
        release.complete();
        await update;

        expect((await staleAdd).exceptionOrNull, isA<ValidationException>());
        expect(await db.conceptDao.getConceptsByList(list.id), isEmpty);
        final latest = (await repo.getListById(list.id)).valueOrNull!;
        expect((latest.langA, latest.langB, latest.wordCount), ('ko', 'fr', 0));
      },
    );

    test('a non-FR/KO list tags each variant with the list pair', () async {
      // Generic-language-pairs epic: createList persists the chosen pair, and
      // addConceptWithVariants stamps the variants with those codes (not fr/ko).
      final enIt =
          ((await repo.createList(
                    name: 'EN↔IT',
                    description: null,
                    langA: 'en',
                    langB: 'it',
                  ))
                  as Success<VocabularyList>)
              .value;
      expect(enIt.langA, 'en');
      expect(enIt.langB, 'it');

      final result = await repo.addConceptWithVariants(
        listId: enIt.id,
        wordA: 'water',
        wordB: 'acqua',
        langA: enIt.langA,
        langB: enIt.langB,
      );
      final conceptId = (result as Success<Concept>).value.id;
      final variants = await db.conceptDao.getVariantsByConcept(conceptId);
      expect(variants.firstWhere((v) => v.word == 'water').langCode, 'en');
      expect(variants.firstWhere((v) => v.word == 'acqua').langCode, 'it');
    });
  });

  // ── updateConcept ─────────────────────────────────────────────────────────

  group('updateConcept', () {
    late Concept concept;

    setUp(() async {
      concept =
          ((await repo.createConcept(listId: list.id)) as Success<Concept>)
              .value;
    });

    test('updated notes are visible in watchConcepts', () async {
      await repo.updateConcept(concept.copyWith(notes: 'a helpful note'));
      final concepts = await repo.watchConcepts(list.id).first;
      expect(concepts.first.notes, 'a helpful note');
    });

    test('updated category is visible in watchConcepts', () async {
      await repo.updateConcept(concept.copyWith(category: 'greetings'));
      final concepts = await repo.watchConcepts(list.id).first;
      expect(concepts.first.category, 'greetings');
    });

    test('updatedAt changes after update', () async {
      // Wait >1s: SQLite stores DateTime at second precision, so we need to
      // cross a second boundary to see a change in the DB-read value.
      await Future<void>.delayed(const Duration(seconds: 1, milliseconds: 100));
      await repo.updateConcept(concept.copyWith(notes: 'changed'));
      final concepts = await repo.watchConcepts(list.id).first;
      expect(concepts.first.updatedAt.isAfter(concept.updatedAt), isTrue);
    });
  });

  // ── deleteConcept ─────────────────────────────────────────────────────────

  group('deleteConcept', () {
    late Concept concept;

    setUp(() async {
      concept =
          ((await repo.addConceptWithVariants(
                    listId: list.id,
                    wordA: 'Bonjour',
                    wordB: '안녕하세요',
                  ))
                  as Success<Concept>)
              .value;
    });

    test('concept disappears from watchConcepts after deletion', () async {
      await repo.deleteConcept(concept.id);
      final concepts = await repo.watchConcepts(list.id).first;
      expect(concepts.where((c) => c.id == concept.id), isEmpty);
    });

    test('wordCount decrements after deletion', () async {
      await repo.deleteConcept(concept.id);
      final lists = await repo.watchMyLists().first;
      expect(lists.first.wordCount, 0);
    });

    test(
      'variants are NOT cascade-deleted (remain in DB with isDeleted=false)',
      () async {
        final variantsBefore = await db.conceptDao.getVariantsByConcept(
          concept.id,
        );
        expect(variantsBefore.length, 2);

        await repo.deleteConcept(concept.id);

        // getVariantsByConcept filters isDeleted=false on variants.
        // Since we only soft-deleted the CONCEPT (not the variants), they
        // should still appear here.
        final variantsAfter = await db.conceptDao.getVariantsByConcept(
          concept.id,
        );
        expect(
          variantsAfter.length,
          2,
          reason: 'Soft-delete on concept must not cascade to variants',
        );
      },
    );
  });

  // ── variant CRUD ──────────────────────────────────────────────────────────

  group('variant CRUD', () {
    late Concept concept;

    setUp(() async {
      concept =
          ((await repo.createConcept(listId: list.id)) as Success<Concept>)
              .value;
    });

    test('createVariant appears in getVariantsByConcept', () async {
      await repo.createVariant(
        conceptId: concept.id,
        word: 'Salut',
        langCode: 'fr',
        registerTag: 'informal',
      );
      final variants = await db.conceptDao.getVariantsByConcept(concept.id);
      expect(variants.length, 1);
      expect(variants.first.word, 'Salut');
    });

    test('createVariant preserves langCode and registerTag', () async {
      await repo.createVariant(
        conceptId: concept.id,
        word: 'Salut',
        langCode: 'fr',
        registerTag: 'informal',
      );
      final variants = await db.conceptDao.getVariantsByConcept(concept.id);
      expect(variants.first.langCode, 'fr');
      expect(variants.first.registerTag, 'informal');
    });

    test('updateVariant: updated word is visible', () async {
      final createResult = await repo.createVariant(
        conceptId: concept.id,
        word: 'Salut',
        langCode: 'fr',
      );
      final variant = (createResult as Success).value;
      await repo.updateVariant(variant.copyWith(word: 'Coucou'));
      final variants = await db.conceptDao.getVariantsByConcept(concept.id);
      expect(variants.first.word, 'Coucou');
    });

    test('updateVariant sets isSynced=false', () async {
      final createResult = await repo.createVariant(
        conceptId: concept.id,
        word: 'Salut',
        langCode: 'fr',
      );
      final variant = (createResult as Success).value;
      await repo.updateVariant(variant.copyWith(word: 'Coucou'));
      final row = await db.conceptDao.getVariantById(variant.id);
      expect(row!.isSynced, isFalse);
    });

    test(
      'editing a custom word invalidates its old audio object path',
      () async {
        final created =
            (await repo.createVariant(
                      conceptId: concept.id,
                      word: 'Salut',
                      langCode: 'fr',
                    )
                    as Success)
                .value;
        final oldPath = created.audioPath;

        await repo.updateVariant(created.copyWith(word: 'Coucou'));
        final updated = await db.conceptDao.getVariantById(created.id);

        expect(updated!.audioPath, isNot(oldPath));
        expect(updated.audioPath, contains('/${created.id}/'));
      },
    );

    test('deleteVariant disappears from getVariantsByConcept', () async {
      final createResult = await repo.createVariant(
        conceptId: concept.id,
        word: 'Salut',
        langCode: 'fr',
      );
      final variant = (createResult as Success).value;
      await repo.deleteVariant(variant.id);
      final variants = await db.conceptDao.getVariantsByConcept(concept.id);
      expect(variants.where((v) => v.id == variant.id), isEmpty);
    });

    test('deleteVariant: raw DB row has isDeleted=true', () async {
      final createResult = await repo.createVariant(
        conceptId: concept.id,
        word: 'Salut',
        langCode: 'fr',
      );
      final variant = (createResult as Success).value;
      await repo.deleteVariant(variant.id);
      final row = await db.conceptDao.getVariantById(variant.id);
      expect(row, isNotNull);
      expect(row!.isDeleted, isTrue);
    });
  });

  // ── WORD-08: an edited word starts again from zero ────────────────────────

  group('editing a word resets its progress (WORD-08)', () {
    final now = DateTime.utc(2026, 12, 19, 10);

    Future<void> studied(String variantId, String direction) =>
        db.progressDao.upsert(
          VariantProgressTableCompanion.insert(
            id: 'p-$variantId-$direction',
            userId: _kUserId,
            variantId: variantId,
            direction: direction,
            reps: const Value(3),
            state: const Value('review'),
            lastReview: Value(now),
            nextReview: Value(now.add(const Duration(days: 4))),
            createdAt: now,
            updatedAt: now,
          ),
        );

    Future<Set<String>> progressOf(Iterable<String> variantIds) async {
      final rows = await (db.select(
        db.variantProgressTable,
      )..where((p) => p.variantId.isIn(variantIds))).get();
      return {for (final row in rows) '${row.variantId}/${row.direction}'};
    }

    /// Adds the pair and records progress on both variants, both ways.
    Future<List<WordVariantsTableData>> studiedPair(String a, String b) async {
      final concept = (await repo.addConceptWithVariants(
        listId: list.id,
        wordA: a,
        wordB: b,
      )).valueOrNull!;
      final variants = await db.conceptDao.getVariantsByConcept(concept.id);
      for (final variant in variants) {
        await studied(variant.id, 'frToKo');
        await studied(variant.id, 'koToFr');
      }
      return variants;
    }

    test('rewriting one side removes the progress of the whole pair only, '
        'and keeps the review history', () async {
      final edited = await studiedPair('pomme', '사과');
      final other = await studiedPair('poire', '배');
      await db
          .into(db.reviewEventsTable)
          .insert(
            ReviewEventsTableCompanion.insert(
              id: 'event-pomme',
              userId: _kUserId,
              variantId: edited.first.id,
              direction: 'fr>ko',
              mode: 'typing',
              correct: true,
              rating: 'good',
              createdAt: now,
            ),
          );
      final french = edited.singleWhere((v) => v.langCode == 'fr');
      final korean = edited.singleWhere((v) => v.langCode == 'ko');

      final result = await repo.updateWordPair(
        listId: list.id,
        variantA: french.toDomain(),
        variantB: korean.toDomain(),
        wordA: 'pomme verte',
        wordB: korean.word,
      );

      expect(result.isSuccess, isTrue);
      expect(await progressOf(edited.map((v) => v.id)), isEmpty);
      expect(await progressOf(other.map((v) => v.id)), hasLength(4));
      expect(
        await (db.select(db.reviewEventsTable)).get(),
        hasLength(1),
        reason: 'the history of past reviews stays, as for a deleted word',
      );
    });

    test('rewriting a single variant resets its pair', () async {
      final edited = await studiedPair('chat', '고양이');
      final korean = edited.singleWhere((v) => v.langCode == 'ko');

      final result = await repo.updateVariantWord(korean.id, '냥이');

      expect(result.isSuccess, isTrue);
      expect(await progressOf(edited.map((v) => v.id)), isEmpty);
    });

    test('saving the same words or changing only the register keeps the '
        'progress', () async {
      final pair = await studiedPair('chien', '개');
      final french = pair.singleWhere((v) => v.langCode == 'fr');
      final korean = pair.singleWhere((v) => v.langCode == 'ko');

      expect(
        (await repo.updateWordPair(
          listId: list.id,
          variantA: french.toDomain(),
          variantB: korean.toDomain(),
          wordA: french.word,
          wordB: korean.word,
        )).isSuccess,
        isTrue,
      );
      expect(
        (await repo.updateVariant(
          french.toDomain().copyWith(registerTag: 'informal'),
        )).isSuccess,
        isTrue,
      );

      expect(await progressOf(pair.map((v) => v.id)), hasLength(4));
    });

    test(
      'changing only the language of a variant keeps the progress',
      () async {
        final pair = await studiedPair('maison', '집');
        final french = pair.singleWhere((v) => v.langCode == 'fr');

        expect(
          (await repo.updateVariant(
            french.toDomain().copyWith(langCode: 'en'),
          )).isSuccess,
          isTrue,
        );

        expect(await progressOf(pair.map((v) => v.id)), hasLength(4));
      },
    );

    test('a word stored decomposed before WORD-04 and saved again keeps its '
        'progress', () async {
      final pair = await studiedPair('été', '여름');
      final french = pair.singleWhere((v) => v.langCode == 'fr');
      final korean = pair.singleWhere((v) => v.langCode == 'ko');
      // A row saved before the fix, as some sources paste "été".
      await (db.update(db.wordVariantsTable)
            ..where((v) => v.id.equals(french.id)))
          .write(const WordVariantsTableCompanion(word: Value(_eteNfd)));
      final stored = (await db.conceptDao.getVariantById(french.id))!;

      // The edit screen shows the stored text and the learner saves it.
      expect(
        (await repo.updateWordPair(
          listId: list.id,
          variantA: stored.toDomain(),
          variantB: korean.toDomain(),
          wordA: _eteNfd,
          wordB: korean.word,
        )).isSuccess,
        isTrue,
      );

      expect(await progressOf(pair.map((v) => v.id)), hasLength(4));
      var saved = (await db.conceptDao.getVariantById(french.id))!;
      expect(saved.word, 'été');
      expect(saved.audioPath, french.audioPath);

      // The same through a direct variant update.
      await (db.update(db.wordVariantsTable)
            ..where((v) => v.id.equals(french.id)))
          .write(const WordVariantsTableCompanion(word: Value(_eteNfd)));
      expect((await repo.updateVariant(stored.toDomain())).isSuccess, isTrue);
      expect(await progressOf(pair.map((v) => v.id)), hasLength(4));
      saved = (await db.conceptDao.getVariantById(french.id))!;
      expect(saved.word, 'été');
      expect(saved.audioPath, french.audioPath);
    });
  });

  // ── WORD-04: words are saved in NFC ──────────────────────────────────────

  group('words are saved in the composed Unicode form (WORD-04)', () {
    Future<String> wordOf(String variantId) async =>
        (await db.conceptDao.getVariantById(variantId))!.word;

    test('a pair added in decomposed form is saved composed', () async {
      final concept = (await repo.addConceptWithVariants(
        listId: list.id,
        wordA: _eteNfd,
        wordB: _yeoreumJamo,
      )).valueOrNull!;
      final variants = await db.conceptDao.getVariantsByConcept(concept.id);
      final french = variants.singleWhere((v) => v.langCode == 'fr');
      final korean = variants.singleWhere((v) => v.langCode == 'ko');
      expect(french.word, 'été');
      expect(korean.word, '여름');
      expect(
        french.audioPath,
        AudioAssetPath.user(
          userId: _kUserId,
          variantId: french.id,
          text: 'été',
          langCode: 'fr',
        ),
      );
    });

    test('the same word pasted decomposed is refused as a duplicate', () async {
      await repo.addConceptWithVariants(
        listId: list.id,
        wordA: 'été',
        wordB: '여름',
      );
      final result = await repo.addConceptWithVariants(
        listId: list.id,
        wordA: _eteNfd,
        wordB: _yeoreumJamo,
      );
      expect(result.exceptionOrNull, isA<DuplicateException>());
    });

    test(
      'a variant created or edited in decomposed form is saved composed',
      () async {
        final concept = (await repo.addConceptWithVariants(
          listId: list.id,
          wordA: 'saison',
          wordB: '계절',
        )).valueOrNull!;
        final created = (await repo.createVariant(
          conceptId: concept.id,
          word: _eteNfd,
          langCode: 'fr',
        )).valueOrNull!;
        expect(await wordOf(created.id), 'été');

        final variants = await db.conceptDao.getVariantsByConcept(concept.id);
        final french = variants.firstWhere((v) => v.word == 'saison');
        final korean = variants.singleWhere((v) => v.langCode == 'ko');
        expect(
          (await repo.updateWordPair(
            listId: list.id,
            variantA: french.toDomain(),
            variantB: korean.toDomain(),
            wordA: 'a\u0300 l\u2019e\u0301te\u0301',
            wordB: _yeoreumJamo,
          )).isSuccess,
          isTrue,
        );
        expect(await wordOf(french.id), 'à l’été');
        expect(await wordOf(korean.id), '여름');

        expect(
          (await repo.updateVariantWord(created.id, 'ca\u0300')).isSuccess,
          isTrue,
        );
        expect(await wordOf(created.id), 'cà');
      },
    );
  });
}

/// "été" as some sources paste it: each e followed by a combining accent.
const _eteNfd = 'e\u0301te\u0301';

/// 여름 written as conjoining Hangul jamo.
const _yeoreumJamo = '\u110B\u1167\u1105\u1173\u11B7';
