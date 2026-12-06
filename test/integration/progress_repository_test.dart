// ignore_for_file: invalid_use_of_internal_member

import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_kr/core/errors/failure.dart';
import 'package:vocab_kr/core/utils/fsrs_algorithm.dart';
import 'package:vocab_kr/data/datasources/local/app_database.dart';
import 'package:vocab_kr/data/repositories/progress_repository_impl.dart';
import 'package:vocab_kr/data/repositories/vocabulary_repository_impl.dart';
import 'package:vocab_kr/domain/entities/concept.dart';
import 'package:vocab_kr/domain/entities/variant_progress.dart';
import 'package:vocab_kr/domain/entities/vocabulary_list.dart';
import 'package:vocab_kr/domain/usecases/quiz/submit_answer_usecase.dart';

import '../helpers/fake_remote.dart';

const _kUserId = 'test-user-abc123';

void main() {
  late AppDatabase db;
  late VocabularyRepositoryImpl vocabRepo;
  late ProgressRepositoryImpl progressRepo;

  // IDs set up per test group that needs them.
  late String frVariantId;
  late String koVariantId;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    final remote = FakeRemote();
    vocabRepo = VocabularyRepositoryImpl(
      db.vocabularyListDao,
      db.conceptDao,
      remote,
      _kUserId,
      db,
    );
    progressRepo = ProgressRepositoryImpl(
      db.progressDao,
      db.conceptDao,
      remote,
      _kUserId,
    );
  });

  tearDown(() => db.close());

  // Helper: create list + one word → sets frVariantId and koVariantId.
  Future<VocabularyList> setup({String? category}) async {
    final list =
        ((await vocabRepo.createList(name: 'Quiz List', description: null))
                as Success<VocabularyList>)
            .value;
    final concept =
        ((await vocabRepo.addConceptWithVariants(
                  listId: list.id,
                  wordA: 'Bonjour',
                  wordB: '안녕하세요',
                  category: category,
                ))
                as Success<Concept>)
            .value;
    final variants = await db.conceptDao.getVariantsByConcept(concept.id);
    frVariantId = variants.firstWhere((v) => v.langCode == 'fr').id;
    koVariantId = variants.firstWhere((v) => v.langCode == 'ko').id;
    return list;
  }

  // ── getProgress ───────────────────────────────────────────────────────────

  test('independent first reviews use the same business identity', () async {
    final list = await setup();
    final other = ProgressRepositoryImpl(
      db.progressDao,
      db.conceptDao,
      FakeRemote(),
      _kUserId,
    );
    final a = (await progressRepo.getDueCards(
      userId: _kUserId,
      listId: list.id,
      direction: QuizDirection.frToKo,
    )).valueOrNull!.single;
    final b = (await other.getDueCards(
      userId: _kUserId,
      listId: list.id,
      direction: QuizDirection.frToKo,
    )).valueOrNull!.single;
    expect(a.id, b.id);
    await progressRepo.updateProgress(a.copyWith(reps: 1));
    await other.updateProgress(b.copyWith(id: 'legacy-device-id', reps: 2));
    final rows = await db.progressDao.getUnsyncedProgress(userId: _kUserId);
    expect(rows, hasLength(1));
    expect(rows.single.reps, 2);
  });

  test(
    'a padded card rated again then good uses the previous saved review',
    () async {
      await setup();
      final original = (await progressRepo.getProgress(
        variantId: frVariantId,
        direction: QuizDirection.frToKo,
      )).valueOrNull!;
      final submit = SubmitAnswerUseCase(progressRepo);
      final first = (await submit(
        progress: original,
        rating: FsrsRating.again,
      )).valueOrNull!;
      final second = (await submit(
        progress: original,
        rating: FsrsRating.good,
      )).valueOrNull!;

      expect(first.state, CardState.learning);
      expect(second.id, first.id);
      expect(second.state, CardState.review);
      expect(second.reps, 2);
      expect(second.timesShown, 2);
      expect(second.timesCorrect, 1);
      final saved = (await db.progressDao.getById(second.id))!;
      expect(saved.scheduledDays, second.scheduledDays);
      expect(saved.timesShown, 2);
    },
  );

  test(
    'three Good ratings keep the learned interval on SQLite readback',
    () async {
      await setup();
      final original = (await progressRepo.getProgress(
        variantId: frVariantId,
        direction: QuizDirection.frToKo,
      )).valueOrNull!;
      final submit = SubmitAnswerUseCase(progressRepo);
      VariantProgressTableData? previous;
      for (var reps = 1; reps <= 3; reps++) {
        final result = (await submit(
          progress: original,
          rating: FsrsRating.good,
        )).valueOrNull!;
        final saved = (await db.progressDao.getById(result.id))!;
        expect(saved.reps, reps);
        expect(saved.timesShown, reps);
        expect(saved.timesCorrect, reps);
        expect(saved.elapsedDays, 0);
        expect(saved.stability, closeTo(result.stability, 1e-9));
        expect(
          saved.lastReview!.difference(result.lastReview!).abs(),
          lessThan(const Duration(seconds: 1)),
        );
        expect(
          saved.nextReview,
          saved.lastReview!.add(Duration(days: saved.scheduledDays)),
        );
        if (reps == 3) {
          expect(saved.state, CardState.review.name);
          expect(saved.stability, previous!.stability);
          expect(saved.scheduledDays, previous.scheduledDays);
          expect(saved.scheduledDays, greaterThan(1));
        }
        previous = saved;
      }
    },
  );

  test(
    'a Good rating recovers a persisted review card with zero stability',
    () async {
      await setup();
      final original = (await progressRepo.getProgress(
        variantId: frVariantId,
        direction: QuizDirection.frToKo,
      )).valueOrNull!;
      final lastReview = DateTime.now().subtract(const Duration(minutes: 10));
      final written = await progressRepo.updateProgress(
        original.copyWith(
          stability: 0,
          difficulty: 4.2,
          state: CardState.review,
          reps: 8,
          lapses: 1,
          timesShown: 8,
          timesCorrect: 7,
          scheduledDays: 1,
          lastReview: lastReview,
          nextReview: lastReview.add(const Duration(days: 1)),
        ),
      );
      expect(written.isSuccess, isTrue);
      final persisted = (await db.progressDao.getById(original.id))!;
      expect(persisted.state, CardState.review.name);
      expect(persisted.stability, 0);

      final restored = (await progressRepo.getProgress(
        variantId: frVariantId,
        direction: QuizDirection.frToKo,
      )).valueOrNull!;
      final result = await SubmitAnswerUseCase(progressRepo)(
        progress: restored,
        rating: FsrsRating.good,
      );
      expect(result.isSuccess, isTrue);

      final saved = (await db.progressDao.getById(original.id))!;
      expect(saved.stability, AppFsrs.initialStability);
      expect(saved.difficulty, inInclusiveRange(1.0, 10.0));
      expect(saved.state, CardState.review.name);
      expect(saved.reps, persisted.reps + 1);
      expect(saved.lapses, persisted.lapses);
      expect(saved.timesShown, persisted.timesShown + 1);
      expect(saved.timesCorrect, persisted.timesCorrect + 1);
      expect(saved.scheduledDays, 1);
      expect(saved.lastReview!.isAfter(persisted.lastReview!), isTrue);
      expect(saved.nextReview, saved.lastReview!.add(const Duration(days: 1)));
    },
  );

  test(
    'simultaneous ratings of the same card both reach the durable row',
    () async {
      await setup();
      final sameCard = (await progressRepo.getProgress(
        variantId: frVariantId,
        direction: QuizDirection.frToKo,
      )).valueOrNull!;
      final other = ProgressRepositoryImpl(
        db.progressDao,
        db.conceptDao,
        FakeRemote(),
        _kUserId,
      );
      final revisions = await Future.wait([
        SubmitAnswerUseCase(progressRepo)(
          progress: sameCard,
          rating: FsrsRating.good,
        ),
        SubmitAnswerUseCase(other)(
          progress: sameCard,
          rating: FsrsRating.again,
        ),
      ]);

      expect(
        revisions.map((result) => result.valueOrNull?.timesShown),
        unorderedEquals([1, 2]),
      );
      final rows = await db.progressDao.getUnsyncedProgress(userId: _kUserId);
      expect(rows, hasLength(1));
      expect(rows.single.reps, 2);
      expect(rows.single.timesShown, 2);
      expect(rows.single.timesCorrect, 1);
    },
  );

  test(
    'a loaded card cannot restore progress after its list is deleted',
    () async {
      final list = await setup();
      final card = (await progressRepo.getProgress(
        variantId: frVariantId,
        direction: QuizDirection.frToKo,
      )).valueOrNull!;
      await vocabRepo.deleteList(list.id);

      final result = await SubmitAnswerUseCase(progressRepo)(
        progress: card,
        rating: FsrsRating.good,
      );

      expect(result.isFailure, isTrue);
      expect(await db.progressDao.getById(card.id), isNull);
    },
  );

  test(
    'a sync acknowledgement leaves the grammar drill pool unchanged',
    () async {
      await setup(category: 'nom');
      final card = (await progressRepo.getProgress(
        variantId: frVariantId,
        direction: QuizDirection.frToKo,
      )).valueOrNull!;
      await progressRepo.updateProgress(
        card.copyWith(state: CardState.review, reps: 1),
      );
      final initial = Completer<void>();
      final changed = Completer<void>();
      var events = 0;
      final subscription = db.progressDao
          .watchGrammarDrillWords(_kUserId, 'ko')
          .listen((_) {
            events++;
            if (!initial.isCompleted) {
              initial.complete();
            } else if (!changed.isCompleted) {
              changed.complete();
            }
          });
      addTearDown(subscription.cancel);
      await initial.future;
      await db.progressDao.markProgressSynced([card.id]);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(events, 1);
      await progressRepo.updateProgress(
        card.copyWith(state: CardState.learning, reps: 2),
      );
      await changed.future.timeout(const Duration(seconds: 2));
      expect(events, 2);
    },
  );

  group('getProgress', () {
    test('returns new-card defaults when no record exists', () async {
      await setup();
      final result = await progressRepo.getProgress(
        variantId: frVariantId,
        direction: QuizDirection.frToKo,
      );
      final progress = (result as Success<VariantProgress>).value;
      expect(progress.stability, 0.0);
      expect(progress.difficulty, 5.0);
      expect(progress.reps, 0);
      expect(progress.state, CardState.newCard);
      expect(progress.lapses, 0);
    });

    test('returns the existing record unchanged when one exists', () async {
      await setup();
      final initial = await progressRepo.getProgress(
        variantId: frVariantId,
        direction: QuizDirection.frToKo,
      );
      final p = (initial as Success<VariantProgress>).value.copyWith(reps: 7);
      await progressRepo.updateProgress(p);

      final fetched = await progressRepo.getProgress(
        variantId: frVariantId,
        direction: QuizDirection.frToKo,
      );
      expect((fetched as Success<VariantProgress>).value.reps, 7);
    });
  });

  // ── updateProgress ────────────────────────────────────────────────────────

  group('updateProgress', () {
    test('all FSRS fields are persisted', () async {
      await setup();
      final now = DateTime.now();
      final base =
          ((await progressRepo.getProgress(
                    variantId: frVariantId,
                    direction: QuizDirection.frToKo,
                  ))
                  as Success<VariantProgress>)
              .value;

      final updated = base.copyWith(
        stability: 3.5,
        difficulty: 7.2,
        reps: 4,
        lapses: 1,
        state: CardState.review,
        scheduledDays: 10,
        nextReview: now.add(const Duration(days: 10)),
        lastReview: now,
      );
      await progressRepo.updateProgress(updated);

      final fetched =
          ((await progressRepo.getProgress(
                    variantId: frVariantId,
                    direction: QuizDirection.frToKo,
                  ))
                  as Success<VariantProgress>)
              .value;

      expect(fetched.stability, closeTo(3.5, 0.001));
      expect(fetched.difficulty, closeTo(7.2, 0.001));
      expect(fetched.reps, 4);
      expect(fetched.lapses, 1);
      expect(fetched.state, CardState.review);
      expect(fetched.scheduledDays, 10);
    });

    test('isSynced=false after update', () async {
      await setup();
      final base =
          ((await progressRepo.getProgress(
                    variantId: frVariantId,
                    direction: QuizDirection.frToKo,
                  ))
                  as Success<VariantProgress>)
              .value;
      await progressRepo.updateProgress(base.copyWith(reps: 1, isSynced: true));
      final row = await db.progressDao.getByVariantAndDirection(
        frVariantId,
        QuizDirection.frToKo.name,
      );
      expect(row!.isSynced, isFalse);
    });
  });

  // ── getDueCards ───────────────────────────────────────────────────────────

  group('getDueCards', () {
    test(
      'returns new cards (no prior progress) for all variants in a list',
      () async {
        final list = await setup();
        final result = await progressRepo.getDueCards(
          userId: _kUserId,
          listId: list.id,
          direction: QuizDirection.frToKo,
        );
        final cards = (result as Success<List<VariantProgress>>).value;
        expect(
          cards.length,
          1,
          reason: 'One fr variant → one new card for frToKo',
        );
      },
    );

    test(
      'excludes future-scheduled cards when other cards are available',
      () async {
        final list = await setup();
        // Add a second word so the list isn't reduced to only the future card.
        await vocabRepo.addConceptWithVariants(
          listId: list.id,
          wordA: 'Merci',
          wordB: '감사합니다',
        );

        // Push the first word's card to tomorrow → it should not be due.
        final base =
            ((await progressRepo.getProgress(
                      variantId: frVariantId,
                      direction: QuizDirection.frToKo,
                    ))
                    as Success<VariantProgress>)
                .value;
        await progressRepo.updateProgress(
          base.copyWith(
            nextReview: DateTime.now().add(const Duration(days: 1)),
            state: CardState.review,
            reps: 1,
          ),
        );

        final result = await progressRepo.getDueCards(
          userId: _kUserId,
          listId: list.id,
          direction: QuizDirection.frToKo,
        );
        final cards = (result as Success<List<VariantProgress>>).value;
        // The future-scheduled word is excluded; only the new second word is due.
        expect(cards.map((c) => c.variantId), isNot(contains(frVariantId)));
        expect(cards.length, 1);
      },
    );

    test(
      'falls back to scheduled cards for early review when nothing is due',
      () async {
        final list = await setup();
        // The list's only word is scheduled for tomorrow (answered well already).
        final base =
            ((await progressRepo.getProgress(
                      variantId: frVariantId,
                      direction: QuizDirection.frToKo,
                    ))
                    as Success<VariantProgress>)
                .value;
        await progressRepo.updateProgress(
          base.copyWith(
            nextReview: DateTime.now().add(const Duration(days: 1)),
            state: CardState.review,
            reps: 1,
          ),
        );

        final result = await progressRepo.getDueCards(
          userId: _kUserId,
          listId: list.id,
          direction: QuizDirection.frToKo,
        );
        // Nothing is strictly due, but the quiz must not be empty: the user can
        // review the scheduled card ahead of time instead of seeing an empty list.
        expect((result as Success<List<VariantProgress>>).value.length, 1);
      },
    );

    test('includes cards past due (nextReview in the past)', () async {
      final list = await setup();
      final base =
          ((await progressRepo.getProgress(
                    variantId: frVariantId,
                    direction: QuizDirection.frToKo,
                  ))
                  as Success<VariantProgress>)
              .value;
      await progressRepo.updateProgress(
        base.copyWith(
          nextReview: DateTime.now().subtract(const Duration(days: 1)),
          state: CardState.review,
          reps: 1,
        ),
      );

      final result = await progressRepo.getDueCards(
        userId: _kUserId,
        listId: list.id,
        direction: QuizDirection.frToKo,
      );
      expect((result as Success<List<VariantProgress>>).value.length, 1);
    });

    test('respects the limit parameter', () async {
      // Create 3 words in the list.
      final list =
          ((await vocabRepo.createList(name: 'Big List', description: null))
                  as Success<VocabularyList>)
              .value;
      await vocabRepo.addConceptWithVariants(
        listId: list.id,
        wordA: 'A',
        wordB: 'ㄱ',
      );
      await vocabRepo.addConceptWithVariants(
        listId: list.id,
        wordA: 'B',
        wordB: 'ㄴ',
      );
      await vocabRepo.addConceptWithVariants(
        listId: list.id,
        wordA: 'C',
        wordB: 'ㄷ',
      );

      final result = await progressRepo.getDueCards(
        userId: _kUserId,
        listId: list.id,
        direction: QuizDirection.frToKo,
        limit: 2,
      );
      expect((result as Success<List<VariantProgress>>).value.length, 2);
    });

    test('frToKo only returns fr-source variants', () async {
      final list = await setup();
      final result = await progressRepo.getDueCards(
        userId: _kUserId,
        listId: list.id,
        direction: QuizDirection.frToKo,
      );
      final cards = (result as Success<List<VariantProgress>>).value;
      // All returned variantIds should be fr variants.
      for (final card in cards) {
        expect(
          card.variantId,
          frVariantId,
          reason: 'frToKo should only use fr variants as questions',
        );
      }
    });

    test('koToFr only returns ko-source variants', () async {
      final list = await setup();
      final result = await progressRepo.getDueCards(
        userId: _kUserId,
        listId: list.id,
        direction: QuizDirection.koToFr,
      );
      final cards = (result as Success<List<VariantProgress>>).value;
      for (final card in cards) {
        expect(
          card.variantId,
          koVariantId,
          reason: 'koToFr should only use ko variants as questions',
        );
      }
    });
  });

  // ── watchDueCount ─────────────────────────────────────────────────────────

  group('watchDueCount', () {
    test('emits 0 when no progress rows exist', () async {
      final count = await progressRepo.watchDueCount(_kUserId).first;
      expect(count, 0);
    });

    test(
      'emits 1 after a progress record with nextReview=null is inserted',
      () async {
        await setup();
        final base =
            ((await progressRepo.getProgress(
                      variantId: frVariantId,
                      direction: QuizDirection.frToKo,
                    ))
                    as Success<VariantProgress>)
                .value;
        // nextReview=null means due immediately.
        await progressRepo.updateProgress(base.copyWith(nextReview: null));

        final count = await progressRepo.watchDueCount(_kUserId).first;
        expect(count, 1);
      },
    );

    test('drops to 0 after nextReview is set to a future date', () async {
      await setup();
      final base =
          ((await progressRepo.getProgress(
                    variantId: frVariantId,
                    direction: QuizDirection.frToKo,
                  ))
                  as Success<VariantProgress>)
              .value;
      await progressRepo.updateProgress(base.copyWith(nextReview: null));
      // Now schedule it to the future.
      await progressRepo.updateProgress(
        base.copyWith(
          nextReview: DateTime.now().add(const Duration(days: 10)),
          state: CardState.review,
          reps: 1,
        ),
      );

      final count = await progressRepo.watchDueCount(_kUserId).first;
      expect(count, 0);
    });
  });

  // ── FSRS state transitions (end-to-end persistence) ──────────────────────

  group('FSRS state transitions', () {
    late VariantProgress newCard;

    setUp(() async {
      await setup();
      newCard =
          ((await progressRepo.getProgress(
                    variantId: frVariantId,
                    direction: QuizDirection.frToKo,
                  ))
                  as Success<VariantProgress>)
              .value;
    });

    FsrsCard toFsrsCard(VariantProgress p) => FsrsCard(
      stability: p.stability,
      difficulty: p.difficulty,
      elapsedDays: p.elapsedDays,
      scheduledDays: p.scheduledDays,
      reps: p.reps,
      lapses: p.lapses,
      state: p.state,
      lastReview: p.lastReview,
      nextReview: p.nextReview,
    );

    Future<VariantProgress> apply(VariantProgress p, FsrsRating rating) async {
      final now = DateTime.now();
      final scheduled = AppFsrs.schedule(toFsrsCard(p), rating, now);
      final updated = p.copyWith(
        stability: scheduled.stability,
        difficulty: scheduled.difficulty,
        elapsedDays: scheduled.elapsedDays,
        scheduledDays: scheduled.scheduledDays,
        reps: scheduled.reps,
        lapses: scheduled.lapses,
        state: scheduled.state,
        lastReview: scheduled.lastReview,
        nextReview: scheduled.nextReview,
        isSynced: false,
        updatedAt: now,
      );
      await progressRepo.updateProgress(updated);
      return ((await progressRepo.getProgress(
                variantId: frVariantId,
                direction: QuizDirection.frToKo,
              ))
              as Success<VariantProgress>)
          .value;
    }

    test(
      'new card + Again → state=learning, reps=1, stability>0, lapses=0',
      () async {
        final after = await apply(newCard, FsrsRating.again);
        expect(after.state, CardState.learning);
        expect(after.reps, 1);
        expect(after.stability, greaterThan(0));
        expect(after.lapses, 0);
      },
    );

    for (final rating in FsrsRating.values) {
      test('a ${rating.name} grade stores the date FSRS schedules', () async {
        final result = await SubmitAnswerUseCase(
          progressRepo,
        ).call(progress: newCard, rating: rating);
        final after = (result as Success<VariantProgress>).value;
        final stored =
            ((await progressRepo.getProgress(
                      variantId: frVariantId,
                      direction: QuizDirection.frToKo,
                    ))
                    as Success<VariantProgress>)
                .value;
        final expected = AppFsrs.schedule(
          toFsrsCard(newCard),
          rating,
          after.lastReview!,
        );
        // The database keeps whole seconds.
        expect(
          stored.nextReview!.difference(expected.nextReview!).abs(),
          lessThan(const Duration(seconds: 1)),
        );
        expect(stored.scheduledDays, expected.scheduledDays);
        expect(stored.state, expected.state);
      });
    }

    test('new card + Good → state=learning, reps=1', () async {
      final after = await apply(newCard, FsrsRating.good);
      expect(after.state, CardState.learning);
      expect(after.reps, 1);
    });

    test('learning card + Good → state=review, scheduledDays>1', () async {
      final learning = await apply(newCard, FsrsRating.good);
      final after = await apply(learning, FsrsRating.good);
      expect(after.state, CardState.review);
      expect(after.scheduledDays, greaterThan(1));
    });

    test('review card + Again → state=relearning, lapses=1', () async {
      final learning = await apply(newCard, FsrsRating.good);
      final review = await apply(learning, FsrsRating.good);
      final after = await apply(review, FsrsRating.again);
      expect(after.state, CardState.relearning);
      expect(after.lapses, 1);
    });
  });

  group('spacing over time', () {
    setUp(() async => await setup());

    Future<VariantProgress> stored() async =>
        ((await progressRepo.getProgress(
                  variantId: frVariantId,
                  direction: QuizDirection.frToKo,
                ))
                as Success<VariantProgress>)
            .value;

    Future<VariantProgress> grade(FsrsRating rating) async {
      final result = await SubmitAnswerUseCase(
        progressRepo,
      ).call(progress: await stored(), rating: rating);
      expect(result.isSuccess, isTrue);
      return stored();
    }

    /// Moves the stored review dates back by [elapsed], as if that much time
    /// had passed for the schedule.
    Future<void> passTime(Duration elapsed) async {
      for (final row in await db.select(db.variantProgressTable).get()) {
        await db
            .update(db.variantProgressTable)
            .replace(
              row.copyWith(
                lastReview: Value(row.lastReview?.subtract(elapsed)),
                nextReview: Value(row.nextReview?.subtract(elapsed)),
              ),
            );
      }
    }

    Future<bool> dueNow() async =>
        ((await progressRepo.getAllDueCards(
                  userId: _kUserId,
                  direction: QuizDirection.frToKo,
                ))
                as Success<List<VariantProgress>>)
            .value
            .any((card) => card.variantId == frVariantId);

    Duration interval(VariantProgress p) =>
        p.nextReview!.difference(p.lastReview!);

    /// Grades Good on the review date, [times] times, and returns each
    /// interval the grade scheduled.
    Future<List<Duration>> goodOnEachDate(int times) async {
      final intervals = <Duration>[];
      for (var i = 0; i < times; i++) {
        final after = await grade(FsrsRating.good);
        intervals.add(interval(after));
        await passTime(interval(after));
        expect(await dueNow(), isTrue, reason: 'review ${i + 1}');
      }
      return intervals;
    }

    test('a card is due from the start of its review day, not from its exact '
        'time', () async {
      final now = DateTime.now();
      final startOfTomorrow = DateTime(now.year, now.month, now.day + 1);
      final card = await stored();
      await progressRepo.updateProgress(
        card.copyWith(
          state: CardState.review,
          reps: 1,
          nextReview: startOfTomorrow.subtract(const Duration(seconds: 1)),
        ),
      );
      expect(await dueNow(), isTrue);
      await progressRepo.updateProgress(
        (await stored()).copyWith(nextReview: startOfTomorrow),
      );
      expect(await dueNow(), isFalse);
    });

    /// Gives the list's first word a review date, and adds a new word.
    Future<String> dateFirstWord(DateTime nextReview) async {
      final list = (await db.select(db.vocabularyListsTable).get()).single;
      await vocabRepo.addConceptWithVariants(
        listId: list.id,
        wordA: 'Merci',
        wordB: '감사합니다',
      );
      await progressRepo.updateProgress(
        (await stored()).copyWith(
          state: CardState.review,
          reps: 1,
          nextReview: nextReview,
        ),
      );
      return list.id;
    }

    Future<List<String>> listCards(
      String listId, {
      required int limit,
      bool includeScheduled = false,
    }) async =>
        ((await progressRepo.getDueCards(
                  userId: _kUserId,
                  listId: listId,
                  direction: QuizDirection.frToKo,
                  limit: limit,
                  includeScheduled: includeScheduled,
                ))
                as Success<List<VariantProgress>>)
            .value
            .map((card) => card.variantId)
            .toList();

    DateTime startOfTomorrow() {
      final now = DateTime.now();
      return DateTime(now.year, now.month, now.day + 1);
    }

    test(
      'a list session loads a card due later today before a new card',
      () async {
        final listId = await dateFirstWord(
          startOfTomorrow().subtract(const Duration(seconds: 1)),
        );
        expect(await listCards(listId, limit: 1), [frVariantId]);
        expect(
          (await progressRepo.getListStats(listId)).valueOrNull!['due'],
          1,
        );
      },
    );

    test('a list session offers a card dated tomorrow only as an early '
        'review, after the new cards', () async {
      final listId = await dateFirstWord(startOfTomorrow());
      final fresh = await listCards(listId, limit: 2);
      expect(fresh, hasLength(1));
      expect(fresh, isNot(contains(frVariantId)));
      expect(await listCards(listId, limit: 2, includeScheduled: true), [
        ...fresh,
        frVariantId,
      ]);
      expect((await progressRepo.getListStats(listId)).valueOrNull!['due'], 0);
    });

    test('an Again grade comes back due a short time later', () async {
      await goodOnEachDate(2);
      final after = await grade(FsrsRating.again);
      expect(interval(after), lessThanOrEqualTo(const Duration(days: 1)));
      await passTime(interval(after));
      expect(await dueNow(), isTrue);
    });

    test('Good grades given on each date make the intervals grow', () async {
      final intervals = await goodOnEachDate(5);
      for (var i = 2; i < intervals.length; i++) {
        expect(
          intervals[i],
          greaterThan(intervals[i - 1]),
          reason: '$intervals',
        );
      }
      expect(intervals.last, greaterThan(intervals.first));
    });

    test('an Again grade after several Good ones restarts with a short '
        'interval and records the lapse', () async {
      final intervals = await goodOnEachDate(4);
      final after = await grade(FsrsRating.again);
      expect(after.state, CardState.relearning);
      expect(after.lapses, 1);
      expect(interval(after), lessThan(intervals.last));
      expect(interval(after), lessThanOrEqualTo(const Duration(days: 1)));
    });
  });

  // ── bidirectional progress isolation ─────────────────────────────────────

  group('bidirectional progress isolation', () {
    setUp(() async => await setup());

    test(
      'same variant, frToKo and koToFr → two separate progress rows',
      () async {
        final frProgress =
            ((await progressRepo.getProgress(
                      variantId: frVariantId,
                      direction: QuizDirection.frToKo,
                    ))
                    as Success<VariantProgress>)
                .value;
        await progressRepo.updateProgress(frProgress.copyWith(reps: 5));

        final koProgress =
            ((await progressRepo.getProgress(
                      variantId: frVariantId,
                      direction: QuizDirection.koToFr,
                    ))
                    as Success<VariantProgress>)
                .value;
        // The koToFr record must be independent (reps still 0).
        expect(koProgress.reps, 0);
      },
    );

    test('updating frToKo does not change the koToFr record', () async {
      final frProgress =
          ((await progressRepo.getProgress(
                    variantId: koVariantId,
                    direction: QuizDirection.koToFr,
                  ))
                  as Success<VariantProgress>)
              .value;
      await progressRepo.updateProgress(frProgress.copyWith(reps: 10));

      final koCheck =
          ((await progressRepo.getProgress(
                    variantId: koVariantId,
                    direction: QuizDirection.frToKo,
                  ))
                  as Success<VariantProgress>)
              .value;
      expect(koCheck.reps, 0);
    });
  });

  // ── getMasteredVariants ───────────────────────────────────────────────────

  group('getMasteredVariants', () {
    setUp(() async => await setup());

    Future<void> setProgress(
      String variantId, {
      required CardState state,
      required int scheduledDays,
      int reps = 2,
    }) async {
      final base =
          ((await progressRepo.getProgress(
                    variantId: variantId,
                    direction: QuizDirection.frToKo,
                  ))
                  as Success<VariantProgress>)
              .value;
      await progressRepo.updateProgress(
        base.copyWith(state: state, scheduledDays: scheduledDays, reps: reps),
      );
    }

    test('returns empty list when no progress exists', () async {
      final result = await progressRepo.getMasteredVariants(_kUserId);
      expect((result as Success<List<VariantProgress>>).value, isEmpty);
    });

    test('review card with scheduledDays==21 is included', () async {
      await setProgress(
        frVariantId,
        state: CardState.review,
        scheduledDays: 21,
      );
      final result = await progressRepo.getMasteredVariants(_kUserId);
      final mastered = (result as Success<List<VariantProgress>>).value;
      expect(mastered.length, 1);
      expect(mastered.first.variantId, frVariantId);
    });

    test('review card with scheduledDays>21 is included', () async {
      await setProgress(
        frVariantId,
        state: CardState.review,
        scheduledDays: 60,
      );
      final result = await progressRepo.getMasteredVariants(_kUserId);
      expect((result as Success<List<VariantProgress>>).value.length, 1);
    });

    test('a mastered word counts as one mastered word', () async {
      await setProgress(
        frVariantId,
        state: CardState.review,
        scheduledDays: 21,
      );
      expect((await progressRepo.countMasteredWords(_kUserId)).valueOrNull, 1);
      await setProgress(
        frVariantId,
        state: CardState.review,
        scheduledDays: 20,
      );
      expect((await progressRepo.countMasteredWords(_kUserId)).valueOrNull, 0);
    });

    // STAT-04 (V1-13, fixed): two mastered directions are two progress rows
    // but one word in the statistics.
    test('one word mastered in both directions counts once', () async {
      for (final (variantId, direction) in [
        (frVariantId, QuizDirection.frToKo),
        (koVariantId, QuizDirection.koToFr),
      ]) {
        final base =
            ((await progressRepo.getProgress(
                      variantId: variantId,
                      direction: direction,
                    ))
                    as Success<VariantProgress>)
                .value;
        await progressRepo.updateProgress(
          base.copyWith(state: CardState.review, scheduledDays: 30, reps: 2),
        );
      }
      final rows = await progressRepo.getMasteredVariants(_kUserId);
      expect((rows as Success<List<VariantProgress>>).value, hasLength(2));
      expect((await progressRepo.countMasteredWords(_kUserId)).valueOrNull, 1);
    });

    // STAT-04 (V1-13): only the user's live content counts, like the list
    // statistics.
    test('deleted words and lists and other users are not counted', () async {
      Future<void> master(ProgressRepositoryImpl repo, String variantId) async {
        final base = (await repo.getProgress(
          variantId: variantId,
          direction: QuizDirection.frToKo,
        )).valueOrNull!;
        await repo.updateProgress(
          base.copyWith(state: CardState.review, scheduledDays: 30, reps: 2),
        );
      }

      Future<int?> count() async =>
          (await progressRepo.countMasteredWords(_kUserId)).valueOrNull;

      final firstVariant = frVariantId;
      final first = (await db.conceptDao.getVariantById(firstVariant))!;
      await master(progressRepo, firstVariant);
      // A variant deleted by a sync while its word stays live.
      await setup();
      await master(progressRepo, frVariantId);
      expect(await count(), 2);
      await db.conceptDao.softDeleteVariant(frVariantId);
      expect(await count(), 1);
      final second = await setup();
      await master(progressRepo, frVariantId);
      final third = await setup();
      await master(progressRepo, frVariantId);
      expect(await count(), 3);

      const otherUser = 'other-user-xyz';
      final other = ProgressRepositoryImpl(
        db.progressDao,
        db.conceptDao,
        FakeRemote(),
        otherUser,
      );
      await master(other, frVariantId);
      expect(await count(), 3);
      expect((await other.countMasteredWords(otherUser)).valueOrNull, 0);

      await vocabRepo.deleteConcept(first.conceptId);
      expect(await count(), 2);
      await vocabRepo.deleteList(second.id);
      expect(await count(), 1);
      // A list tombstone that arrives before its words still hides them.
      await db.vocabularyListDao.softDelete(third.id);
      expect(await count(), 0);
    });

    test('review card with scheduledDays==20 is excluded', () async {
      await setProgress(
        frVariantId,
        state: CardState.review,
        scheduledDays: 20,
      );
      final result = await progressRepo.getMasteredVariants(_kUserId);
      expect((result as Success<List<VariantProgress>>).value, isEmpty);
    });

    test('learning-state card with high scheduledDays is excluded', () async {
      await setProgress(
        frVariantId,
        state: CardState.learning,
        scheduledDays: 30,
      );
      final result = await progressRepo.getMasteredVariants(_kUserId);
      expect((result as Success<List<VariantProgress>>).value, isEmpty);
    });

    test('relearning-state card with high scheduledDays is excluded', () async {
      await setProgress(
        frVariantId,
        state: CardState.relearning,
        scheduledDays: 30,
      );
      final result = await progressRepo.getMasteredVariants(_kUserId);
      expect((result as Success<List<VariantProgress>>).value, isEmpty);
    });

    test('results are ordered by scheduledDays descending', () async {
      // Add a second word in its own list.
      final list2 =
          ((await vocabRepo.createList(name: 'List 2', description: null))
                  as Success<VocabularyList>)
              .value;
      final c2 =
          ((await vocabRepo.addConceptWithVariants(
                    listId: list2.id,
                    wordA: 'Merci',
                    wordB: '감사합니다',
                  ))
                  as Success<Concept>)
              .value;
      final variants2 = await db.conceptDao.getVariantsByConcept(c2.id);
      final frVariantId2 = variants2.firstWhere((v) => v.langCode == 'fr').id;

      // First word: scheduledDays=21 (less mastered).
      await setProgress(
        frVariantId,
        state: CardState.review,
        scheduledDays: 21,
      );
      // Second word: scheduledDays=60 (more mastered).
      await setProgress(
        frVariantId2,
        state: CardState.review,
        scheduledDays: 60,
        reps: 5,
      );

      final result = await progressRepo.getMasteredVariants(_kUserId);
      final mastered = (result as Success<List<VariantProgress>>).value;
      expect(mastered.length, 2);
      // Most-mastered (60 days) should come first.
      expect(mastered.first.scheduledDays, 60);
      expect(mastered.last.scheduledDays, 21);
    });

    test('only returns rows for the queried userId', () async {
      await setProgress(
        frVariantId,
        state: CardState.review,
        scheduledDays: 30,
      );

      // Another user's mastered card should not appear.
      final result = await progressRepo.getMasteredVariants('other-user-id');
      expect((result as Success<List<VariantProgress>>).value, isEmpty);
    });
  });

  // ── isMastered getter ─────────────────────────────────────────────────────

  group('isMastered getter', () {
    VariantProgress make({
      required CardState state,
      required int scheduledDays,
    }) => VariantProgress(
      id: 'x',
      userId: 'u',
      variantId: 'v',
      direction: QuizDirection.frToKo,
      state: state,
      scheduledDays: scheduledDays,
      createdAt: DateTime(2024),
      updatedAt: DateTime(2024),
    );

    test('true for review state with scheduledDays==21 (boundary)', () {
      expect(
        make(state: CardState.review, scheduledDays: 21).isMastered,
        isTrue,
      );
    });

    test('true for review state with scheduledDays>21', () {
      expect(
        make(state: CardState.review, scheduledDays: 60).isMastered,
        isTrue,
      );
    });

    test('false for review state with scheduledDays==20 (below boundary)', () {
      expect(
        make(state: CardState.review, scheduledDays: 20).isMastered,
        isFalse,
      );
    });

    test('false for review state with scheduledDays==0', () {
      expect(
        make(state: CardState.review, scheduledDays: 0).isMastered,
        isFalse,
      );
    });

    test('false for newCard state even with scheduledDays>=21', () {
      expect(
        make(state: CardState.newCard, scheduledDays: 30).isMastered,
        isFalse,
      );
    });

    test('false for learning state even with scheduledDays>=21', () {
      expect(
        make(state: CardState.learning, scheduledDays: 30).isMastered,
        isFalse,
      );
    });

    test('false for relearning state even with scheduledDays>=21', () {
      expect(
        make(state: CardState.relearning, scheduledDays: 30).isMastered,
        isFalse,
      );
    });
  });
}
