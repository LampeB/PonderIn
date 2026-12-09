// ignore_for_file: invalid_use_of_internal_member
import 'dart:async';

import 'package:drift/drift.dart'
    show ApplyInterceptor, QueryExecutor, QueryInterceptor, Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_kr/core/errors/failure.dart';
import 'package:vocab_kr/data/datasources/local/app_database.dart';
import 'package:vocab_kr/data/datasources/local/daos/progress_dao.dart';
import 'package:vocab_kr/data/models/variant_progress_dto.dart';
import 'package:vocab_kr/data/repositories/progress_repository_impl.dart';
import 'package:vocab_kr/data/repositories/vocabulary_repository_impl.dart';
import 'package:vocab_kr/domain/entities/app_user.dart';
import 'package:vocab_kr/domain/entities/variant_progress.dart';
import 'package:vocab_kr/domain/entities/vocabulary_list.dart';
import 'package:vocab_kr/domain/usecases/quiz/get_due_cards_usecase.dart';
import 'package:vocab_kr/presentation/providers/auth/auth_provider.dart';
import 'package:vocab_kr/presentation/providers/lists/vocabulary_provider.dart';
import '../helpers/fake_remote.dart';

/// Cross-list smart-list sources ("À réviser maintenant" / "En cours
/// d'apprentissage"): due = started AND scheduled ≤ now, across lists;
/// in-progress = state ≠ new, due or not. Deleted words never resurface.

const _kUserId = 'u';
final _now = DateTime(2026, 7, 4);

class _ObservedDueDao extends ProgressDao {
  _ObservedDueDao(super.db);

  final cancelled = Completer<void>();

  @override
  Stream<int> watchDueCountForPair(
    String userId,
    String langA,
    String langB, {
    Duration refreshEvery = const Duration(minutes: 1),
  }) {
    late StreamController<int> controller;
    late StreamSubscription<int> subscription;
    controller = StreamController<int>(
      onListen: () {
        subscription = super
            .watchDueCountForPair(
              userId,
              langA,
              langB,
              refreshEvery: const Duration(milliseconds: 30),
            )
            .listen(controller.add, onError: controller.addError);
      },
      onCancel: () async {
        await subscription.cancel();
        cancelled.complete();
      },
    );
    return controller.stream;
  }
}

class _StudyReads extends QueryInterceptor {
  int reads = 0;
  int allSelects = 0;
  List<String> plan = const [];
  final statements = <String>[];

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    allSelects++;
    statements.add(statement);
    if (statement.contains('SELECT l.id AS list_id FROM vocabulary_lists l')) {
      reads++;
      final explanation = await executor.runSelect(
        'EXPLAIN QUERY PLAN $statement',
        args,
      );
      plan = [for (final row in explanation) row['detail'] as String];
    }
    return super.runSelect(executor, statement, args);
  }
}

void main() {
  late AppDatabase db;
  late VocabularyRepositoryImpl vocabRepo;
  late ProgressRepositoryImpl progressRepo;
  late _StudyReads studyReads;

  /// Seeds words in the list's order and returns the French question variant.
  Future<String> seedWord(
    VocabularyList list,
    String wordA,
    String wordB,
  ) async {
    final concept = (await vocabRepo.addConceptWithVariants(
      listId: list.id,
      wordA: wordA,
      wordB: wordB,
      langA: list.langA,
      langB: list.langB,
    )).valueOrNull!;
    final variants = await db.conceptDao.getVariantsByConcept(concept.id);
    return variants.firstWhere((v) => v.langCode == 'fr').id;
  }

  Future<void> seedProgress(
    String variantId, {
    required String state,
    DateTime? nextReview,
  }) => db.progressDao.upsert(
    VariantProgressTableCompanion.insert(
      id: 'p-$variantId',
      userId: _kUserId,
      variantId: variantId,
      direction: QuizDirection.frToKo.name,
      state: Value(state),
      nextReview: Value(nextReview),
      createdAt: _now,
      updatedAt: _now,
    ),
  );

  setUp(() async {
    studyReads = _StudyReads();
    db = AppDatabase.forTesting(
      NativeDatabase.memory().interceptWith(studyReads),
    );
    vocabRepo = VocabularyRepositoryImpl(
      db.vocabularyListDao,
      db.conceptDao,
      FakeRemote(),
      _kUserId,
      db,
    );
    progressRepo = ProgressRepositoryImpl(
      db.progressDao,
      db.conceptDao,
      FakeRemote(),
      _kUserId,
    );
  });
  tearDown(() => db.close());

  test('getAllDueCards: due cards from BOTH lists; future-scheduled, '
      'never-studied and deleted words are excluded', () async {
    final l1 = (await vocabRepo.createList(name: 'A')).valueOrNull!;
    final l2 = (await vocabRepo.createList(name: 'B')).valueOrNull!;
    final past = _now.subtract(const Duration(days: 1));
    final future = DateTime.now().add(const Duration(days: 30));

    final dueA = await seedWord(l1, 'chat', '고양이');
    await seedProgress(dueA, state: 'review', nextReview: past);
    final dueB = await seedWord(l2, 'chien', '개');
    await seedProgress(dueB, state: 'learning', nextReview: past);
    final futureCard = await seedWord(l1, 'maison', '집');
    await seedProgress(futureCard, state: 'review', nextReview: future);
    await seedWord(l2, 'pain', '빵'); // never studied — no progress row
    final deleted = await seedWord(l1, 'lait', '우유');
    await seedProgress(deleted, state: 'review', nextReview: past);
    await db.conceptDao.softDeleteVariant(deleted);

    final result = await progressRepo.getAllDueCards(
      userId: _kUserId,
      direction: QuizDirection.frToKo,
    );

    final ids = result.valueOrNull!.map((p) => p.variantId).toSet();
    expect(ids, {dueA, dueB});
  });

  test('getInProgressCards: started cards across lists whether due or not; '
      'new-state and never-studied words are excluded', () async {
    final l1 = (await vocabRepo.createList(name: 'A')).valueOrNull!;
    final future = DateTime.now().add(const Duration(days: 30));

    final started = await seedWord(l1, 'chat', '고양이');
    await seedProgress(
      started,
      state: 'learning',
      nextReview: _now.subtract(const Duration(days: 1)),
    );
    final scheduled = await seedWord(l1, 'maison', '집');
    await seedProgress(scheduled, state: 'review', nextReview: future);
    final newState = await seedWord(l1, 'pain', '빵');
    await seedProgress(newState, state: 'newCard', nextReview: null);
    await seedWord(l1, 'lait', '우유'); // never studied

    final result = await progressRepo.getInProgressCards(
      userId: _kUserId,
      direction: QuizDirection.frToKo,
    );

    final ids = result.valueOrNull!.map((p) => p.variantId).toSet();
    expect(ids, {started, scheduled});
  });

  test('the use case routes each QuizSource to the right query', () async {
    final l1 = (await vocabRepo.createList(name: 'A')).valueOrNull!;
    final due = await seedWord(l1, 'chat', '고양이');
    await seedProgress(
      due,
      state: 'review',
      nextReview: _now.subtract(const Duration(days: 1)),
    );
    final futureCard = await seedWord(l1, 'maison', '집');
    await seedProgress(
      futureCard,
      state: 'review',
      nextReview: DateTime.now().add(const Duration(days: 30)),
    );

    final usecase = GetDueCardsUseCase(progressRepo);

    final allDue = await usecase.call(
      userId: _kUserId,
      source: QuizSource.allDue,
      direction: QuizDirection.frToKo,
    );
    expect(allDue.valueOrNull!.map((p) => p.variantId), [due]);

    final inProgress = await usecase.call(
      userId: _kUserId,
      source: QuizSource.inProgress,
      direction: QuizDirection.frToKo,
    );
    expect(inProgress.valueOrNull!.map((p) => p.variantId).toSet(), {
      due,
      futureCard,
    });

    // list source still works and includes new cards (existing behaviour).
    final listCards = await usecase.call(
      userId: _kUserId,
      listId: l1.id,
      direction: QuizDirection.frToKo,
    );
    expect(listCards.isSuccess, isTrue);
  });

  test(
    'studied-list reads follow the last consumer and survive restoration',
    () async {
      final list = (await vocabRepo.createList(name: 'First')).valueOrNull!;
      final later = (await vocabRepo.createList(
        name: 'Restored later',
      )).valueOrNull!;
      final firstWord = await seedWord(list, 'mot', '단어');
      final laterWord = await seedWord(later, 'ami', '친구');
      final profile = StateProvider(
        (_) => AppUser(
          id: _kUserId,
          email: 'u@example.test',
          username: 'before',
          createdAt: _now,
        ),
      );
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          currentUserProvider.overrideWith((ref) => ref.watch(profile)),
        ],
      );
      addTearDown(container.dispose);
      final first = container.listen(studiedListIdsProvider, (_, _) {});
      final observed = Completer<Set<String>>();
      final second = container.listen(studiedListIdsProvider, (_, next) {
        if (next.valueOrNull?.contains(list.id) == true &&
            !observed.isCompleted) {
          observed.complete(next.valueOrNull);
        }
      });
      expect(await container.read(studiedListIdsProvider.future), isEmpty);
      expect(studyReads.reads, 1);
      container.read(profile.notifier).state = container
          .read(profile)
          .copyWith(username: 'enriched');
      await container.pump();
      expect(studyReads.reads, 1);
      Future<void> restore(String variant) async {
        final progress = (await progressRepo.getProgress(
          variantId: variant,
          direction: QuizDirection.frToKo,
        )).valueOrNull!;
        await db.progressDao.applyPulledProgress([
          variantProgressFromRemote(progress.toRemoteMap()),
        ]);
      }

      first.close();
      await container.pump();
      await restore(firstWord);
      expect(await observed.future.timeout(const Duration(seconds: 2)), {
        list.id,
      });
      expect(studyReads.plan.join('\n'), contains('idx_progress_identity'));
      second.close();
      await container.pump();
      expect(container.exists(studiedListIdsProvider), isFalse);
      final closedReads = studyReads.reads;
      await restore(laterWord);
      await container.pump();
      expect(studyReads.reads, closedReads);

      final reopened = container.listen(studiedListIdsProvider, (_, _) {});
      addTearDown(reopened.close);
      expect(await container.read(studiedListIdsProvider.future), {
        list.id,
        later.id,
      });
      expect(studyReads.reads, closedReads + 1);
    },
  );

  test(
    'repository concept deletion removes due and in-progress cards and counts',
    () async {
      final list = (await vocabRepo.createList(
        name: 'Deleted word',
      )).valueOrNull!;
      final variantId = await seedWord(list, 'chat', '고양이');
      await seedProgress(variantId, state: 'review', nextReview: _now);
      final variant = await db.conceptDao.getVariantById(variantId);
      await vocabRepo.deleteConcept(variant!.conceptId);
      expect(
        (await progressRepo.getAllDueCards(
          userId: _kUserId,
          direction: QuizDirection.frToKo,
        )).valueOrNull,
        isEmpty,
      );
      expect(
        (await progressRepo.getInProgressCards(
          userId: _kUserId,
          direction: QuizDirection.frToKo,
        )).valueOrNull,
        isEmpty,
      );
      expect(
        await db.progressDao.watchDueCountForPair(_kUserId, 'fr', 'ko').first,
        0,
      );
    },
  );

  test('the path counter follows the active answer variant', () async {
    final list = (await vocabRepo.createList(
      name: 'Pair revision',
    )).valueOrNull!;
    final questionId = await seedWord(list, 'chat', '고양이');
    final question = (await db.conceptDao.getVariantById(questionId))!;
    final answer = (await db.conceptDao.getVariantsByConcept(
      question.conceptId,
    )).singleWhere((variant) => variant.langCode == 'ko');
    await seedProgress(questionId, state: 'review', nextReview: _now);
    final count = StreamIterator(
      db.progressDao.watchDueCountForPair(_kUserId, 'fr', 'ko'),
    );
    addTearDown(count.cancel);
    Future<int> nextValue() async {
      expect(
        await count.moveNext().timeout(const Duration(seconds: 2)),
        isTrue,
      );
      return count.current;
    }

    expect(await nextValue(), 1);
    await vocabRepo.deleteVariant(answer.id);
    expect(await nextValue(), 0);
    final empty = await progressRepo.getAllDueCards(
      userId: _kUserId,
      direction: QuizDirection.frToKo,
      langA: 'fr',
      langB: 'ko',
    );
    expect(empty.valueOrNull, isEmpty);
    await vocabRepo.createVariant(
      conceptId: question.conceptId,
      word: '고양이',
      langCode: 'ko',
    );
    expect(await nextValue(), 1);
  });

  test(
    'opposite ordered language pairs do not share smart-list cards',
    () async {
      final a = (await vocabRepo.createList(name: 'FRKO')).valueOrNull!;
      final b = (await vocabRepo.createList(
        name: 'KOFR',
        langA: 'ko',
        langB: 'fr',
      )).valueOrNull!;
      final first = await seedWord(a, 'chat', '고양이');
      final second = await seedWord(b, '개', 'chien');
      // Both cards ask in French, so only the list's ordered pair can
      // distinguish them in the cross-list query.
      await seedProgress(first, state: 'review', nextReview: _now);
      await seedProgress(second, state: 'review', nextReview: _now);
      final result = await GetDueCardsUseCase(progressRepo).call(
        userId: _kUserId,
        source: QuizSource.allDue,
        direction: QuizDirection.frToKo,
        langA: 'ko',
        langB: 'fr',
      );
      expect(result.valueOrNull!.map((row) => row.variantId), [second]);
      expect(
        await db.progressDao.watchDueCountForPair(_kUserId, 'ko', 'fr').first,
        1,
      );
    },
  );

  test('an open daily counter reads again by itself without a database '
      'notification', () async {
    final list = (await vocabRepo.createList(name: 'Due soon')).valueOrNull!;
    final variant = await seedWord(list, 'chat', '고양이');
    final now = DateTime.now();
    await seedProgress(
      variant,
      state: 'review',
      nextReview: DateTime(now.year, now.month, now.day + 2),
    );
    final counts = db.progressDao
        .watchDueCountForPair(
          _kUserId,
          'fr',
          'ko',
          refreshEvery: const Duration(milliseconds: 40),
        )
        .asBroadcastStream(onCancel: (subscription) => subscription.cancel());
    final due = counts.firstWhere((count) => count == 1);
    expect(await counts.first, 0);
    // The date moves under the counter with a raw statement, which notifies
    // no watched query: only the periodic read can see it. The day change at
    // midnight relies on that read; it is not simulated here.
    await db.customStatement(
      'UPDATE variant_progress SET next_review = ? WHERE variant_id = ?',
      [now.millisecondsSinceEpoch ~/ 1000, variant],
    );
    expect(await due.timeout(const Duration(seconds: 5)), 1);
  });

  test(
    'the daily counter counts a card due later today but not one due tomorrow',
    () async {
      final list = (await vocabRepo.createList(name: 'Due soon')).valueOrNull!;
      final today = await seedWord(list, 'chat', '고양이');
      final tomorrow = await seedWord(list, 'chien', '개');
      final now = DateTime.now();
      final startOfTomorrow = DateTime(now.year, now.month, now.day + 1);
      await seedProgress(
        today,
        state: 'review',
        nextReview: startOfTomorrow.subtract(const Duration(seconds: 1)),
      );
      await seedProgress(
        tomorrow,
        state: 'review',
        nextReview: startOfTomorrow,
      );
      expect(
        await db.progressDao.watchDueCountForPair(_kUserId, 'fr', 'ko').first,
        1,
      );
      expect(
        (await progressRepo.getAllDueCards(
          userId: _kUserId,
          direction: QuizDirection.frToKo,
        )).valueOrNull!.map((card) => card.variantId),
        [today],
      );
      expect(await db.progressDao.watchDueCount(_kUserId).first, 1);
    },
  );

  test('the due counters and loads never ask SQLite for the local time, '
      'which the SQLite of Windows answers with NULL', () async {
    final list = (await vocabRepo.createList(name: 'Due today')).valueOrNull!;
    final variant = await seedWord(list, 'chat', '고양이');
    await seedProgress(
      variant,
      state: 'review',
      nextReview: DateTime.now().subtract(const Duration(days: 1)),
    );
    studyReads.statements.clear();
    expect(
      await db.progressDao.watchDueCountForPair(_kUserId, 'fr', 'ko').first,
      1,
    );
    expect(await db.progressDao.watchDueCount(_kUserId).first, 1);
    expect(
      (await progressRepo.getAllDueCards(
        userId: _kUserId,
        direction: QuizDirection.frToKo,
      )).valueOrNull!.map((card) => card.variantId),
      [variant],
    );
    expect(studyReads.statements, isNotEmpty);
    expect(
      studyReads.statements.where((sql) => sql.contains('localtime')),
      isEmpty,
    );
  });

  test(
    'the pair counter releases its stream when its last listener leaves',
    () async {
      final list = (await vocabRepo.createList(
        name: 'Timer lifecycle',
      )).valueOrNull!;
      final variant = await seedWord(list, 'chat', '고양이');
      await seedProgress(variant, state: 'review');
      final dao = _ObservedDueDao(db);
      final container = ProviderContainer(
        overrides: [
          progressDaoProvider.overrideWithValue(dao),
          currentUserProvider.overrideWithValue(
            AppUser(
              id: _kUserId,
              email: 'u@example.test',
              username: 'u',
              createdAt: _now,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      final counter = dueCountForPairProvider(('fr', 'ko'));
      final first = container.listen(counter, (_, _) {});
      final second = container.listen(counter, (_, _) {});
      expect(await container.read(counter.future), 1);
      final initialReads = studyReads.allSelects;
      await Future<void>.delayed(const Duration(milliseconds: 90));
      expect(studyReads.allSelects, greaterThan(initialReads));

      first.close();
      await container.pump();
      expect(dao.cancelled.isCompleted, isFalse);
      second.close();
      await container.pump();
      await dao.cancelled.future.timeout(const Duration(seconds: 1));
      await seedProgress(variant, state: 'review', nextReview: _now);
      final afterClose = studyReads.allSelects;
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(
        studyReads.allSelects,
        afterClose,
        reason:
            'neither quiz writes nor timer ticks may reread a hidden counter',
      );
    },
  );
}
