// ignore_for_file: invalid_use_of_internal_member
import 'dart:async';

import 'package:audioplayers/audioplayers.dart' show PlayerState;
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/errors/app_exception.dart';
import 'package:ponderin/core/errors/failure.dart';
import 'package:ponderin/core/utils/fsrs_algorithm.dart' show CardState;
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/data/datasources/local/daos/concept_dao.dart';
import 'package:ponderin/data/models/variant_progress_dto.dart';
import 'package:ponderin/data/repositories/progress_repository_impl.dart';
import 'package:ponderin/data/repositories/vocabulary_repository_impl.dart';
import 'package:ponderin/domain/entities/app_user.dart';
import 'package:ponderin/domain/entities/variant_progress.dart';
import 'package:ponderin/domain/repositories/progress_repository.dart';
import 'package:ponderin/domain/usecases/quiz/get_due_cards_usecase.dart';
import 'package:ponderin/presentation/providers/audio/audio_provider.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import 'package:ponderin/presentation/providers/quiz/quiz_provider.dart';
import 'package:ponderin/presentation/providers/quiz/quiz_availability_provider.dart';
import 'package:ponderin/services/audio/audio_player_service.dart';
import '../helpers/fake_remote.dart';
import '../helpers/pump_screen.dart';
import '../helpers/local_owner.dart';

final _quiz = quizProvider(Object());

/// QuizNotifier.loadCards, end to end at the provider level: due-card fetching
/// (single + both directions, failure policy), enrichment against a real
/// in-memory drift DB, the drop rule for unresolvable variants, and padding.
/// Harness follows paywall_gate_test.dart (ProviderContainer + overrides).

final _now = DateTime(2026, 7, 3);

class _NoopAudio implements AudioPlayerService {
  final prefetchedPaths = <String?>[];
  final spokenPaths = <String?>[];
  final prefetchedWords = <String>[];
  final spokenWords = <String>[];
  @override
  Future<void> warmUp(String langCode) async {}
  @override
  Future<void> prefetch(
    String text,
    String langCode, {
    String? audioPath,
  }) async {
    prefetchedPaths.add(audioPath);
    prefetchedWords.add(text);
  }

  @override
  Future<void> speak(
    String text,
    String langCode, {
    String? audioPath,
    bool requirePlayback = false,
    bool Function()? keepGoing,
  }) async {
    spokenPaths.add(audioPath);
    spokenWords.add(text);
  }

  @override
  Future<void> retryDisposal() => stop();
  @override
  Future<void> stop() async {}
  @override
  Future<PlayerState> get state async => PlayerState.stopped;
  @override
  bool get isSpeaking => false;
  @override
  void dispose() {}
}

/// Serves canned due-card lists (or failures) per direction, honoring `limit`
/// the way the real repository would.
class _FakeProgressRepo implements ProgressRepository {
  _FakeProgressRepo(this.responses, {this.delayed, this.delayedDirection});
  final QuizDirection? delayedDirection;
  final Map<QuizDirection, Result<List<VariantProgress>>> responses;
  final Completer<void>? delayed;

  @override
  Future<Result<List<VariantProgress>>> getDueCards({
    required String userId,
    required String listId,
    required QuizDirection direction,
    String? langA,
    String? langB,
    int limit = 20,
    bool includeScheduled = false,
    bool toStudyOnly = false,
  }) async {
    final response = _response(direction, limit);
    if (listId == 'slow' &&
        (delayedDirection == null || delayedDirection == direction)) {
      await delayed?.future;
    }
    return response;
  }

  @override
  Future<Result<List<VariantProgress>>> getAllDueCards({
    required String userId,
    required QuizDirection direction,
    String? langA,
    String? langB,
    int limit = 20,
  }) async => _response(direction, limit);

  @override
  Future<Result<List<VariantProgress>>> getInProgressCards({
    required String userId,
    required QuizDirection direction,
    String? langA,
    String? langB,
    int limit = 20,
  }) async => _response(direction, limit);

  Result<List<VariantProgress>> _response(QuizDirection direction, int limit) {
    final result = responses[direction] ?? const Success([]);
    if (result.isFailure) return result;
    return Success(result.valueOrNull!.take(limit).toList());
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Counts how often the whole vocabulary of the learner is read.
class _CountingConceptDao extends ConceptDao {
  _CountingConceptDao(super.db);
  int wordsOfOwnerReads = 0;

  @override
  Future<List<WordVariantsTableData>> getWordsOfOwner(String ownerId) {
    wordsOfOwnerReads++;
    return super.getWordsOfOwner(ownerId);
  }
}

VariantProgress _due(String variantId, QuizDirection direction) =>
    VariantProgress(
      id: 'p-$variantId',
      userId: 'u',
      variantId: variantId,
      direction: direction,
      createdAt: _now,
      updatedAt: _now,
    );

void main() {
  setUpAll(initTestLocalization);
  late AppDatabase db;
  // fr word → variant ids, seeded in setUp.
  late Map<String, String> frVariantId;
  late Map<String, String> koVariantId;
  late _NoopAudio audio;

  const words = [('chat', '고양이'), ('chien', '개'), ('maison', '집')];

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    final repo = VocabularyRepositoryImpl(
      db.vocabularyListDao,
      db.conceptDao,
      FakeRemote(),
      'u',
      db,
    );
    final list = (await repo.createList(name: 'Quiz List')).valueOrNull!;
    frVariantId = {};
    koVariantId = {};
    for (final (fr, ko) in words) {
      final concept = (await repo.addConceptWithVariants(
        listId: list.id,
        wordA: fr,
        wordB: ko,
      )).valueOrNull!;
      final variants = await db.conceptDao.getVariantsByConcept(concept.id);
      frVariantId[fr] = variants.firstWhere((v) => v.langCode == 'fr').id;
      koVariantId[ko] = variants.firstWhere((v) => v.langCode == 'ko').id;
    }
  });
  tearDown(() => db.close());

  /// Container wired for loadCards; keeps the autoDispose notifier alive.
  (ProviderContainer, ProviderSubscription<QuizState>) harness(
    Map<QuizDirection, Result<List<VariantProgress>>> responses, {
    Completer<void>? delayed,
    QuizDirection? delayedDirection,
    ConceptDao? conceptDao,
  }) {
    final container = ProviderContainer(
      overrides: [
        getDueCardsUseCaseProvider.overrideWithValue(
          GetDueCardsUseCase(
            _FakeProgressRepo(
              responses,
              delayed: delayed,
              delayedDirection: delayedDirection,
            ),
          ),
        ),
        appDatabaseProvider.overrideWithValue(db),
        vocabularyRemoteProvider.overrideWithValue(FakeRemote()),
        conceptDaoProvider.overrideWithValue(conceptDao ?? db.conceptDao),
        ...signedInAs(null),
        audioPlayerServiceProvider.overrideWithValue(audio = _NoopAudio()),
      ],
    );
    addTearDown(container.dispose);
    final sub = container.listen(_quiz, (_, _) {});
    return (container, sub);
  }

  QuizArgs args({
    QuizDirectionChoice direction = QuizDirectionChoice.frToKo,
    int cardLimit = 3,
    String listId = 'ignored-by-fake',
    QuizMode mode = QuizMode.flashcard,
  }) => QuizArgs(
    listId: listId,
    mode: mode,
    direction: direction,
    cardLimit: cardLimit,
  );

  ProviderContainer liveQuizContainer() {
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        vocabularyRemoteProvider.overrideWithValue(FakeRemote()),
        ...signedInAs(
          AppUser(
            id: 'u',
            username: 'learner',
            email: 'u@example.invalid',
            createdAt: _now,
          ),
        ),
        audioPlayerServiceProvider.overrideWithValue(audio = _NoopAudio()),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('the learner\'s whole vocabulary is read only for Korean answers said '
      'aloud', () async {
    for (final (mode, direction, reads) in [
      (QuizMode.voice, QuizDirectionChoice.frToKo, 1),
      (QuizMode.handsFree, QuizDirectionChoice.frToKo, 1),
      (QuizMode.voice, QuizDirectionChoice.koToFr, 0),
      (QuizMode.handsFree, QuizDirectionChoice.koToFr, 0),
      (QuizMode.typing, QuizDirectionChoice.frToKo, 0),
    ]) {
      final dao = _CountingConceptDao(db);
      final (container, _) = harness({
        QuizDirection.frToKo: Success([
          _due(frVariantId['chat']!, QuizDirection.frToKo),
        ]),
        QuizDirection.koToFr: Success([
          _due(koVariantId['고양이']!, QuizDirection.koToFr),
        ]),
      }, conceptDao: dao);
      await container
          .read(_quiz.notifier)
          .loadCards(args(mode: mode, direction: direction));
      final card = container.read(_quiz).cards.first;
      expect(card.knownWords, reads == 0 ? isEmpty : contains('안녕하세요'));
      expect(dao.wordsOfOwnerReads, reads, reason: '$mode $direction');
    }
  });

  test(
    'a 34000-concept list loads a bounded playable deck and progress',
    () async {
      final container = liveQuizContainer();
      final vocab = container.read(vocabularyRepositoryProvider);
      final progress = container.read(progressRepositoryProvider);
      final list = (await vocab.createList(
        name: 'Large imported vocabulary',
      )).valueOrNull!;
      const cards = 34000;
      await db.transaction(() async {
        await db.customStatement(
          '''
        WITH RECURSIVE ids(n) AS (
          VALUES(0) UNION ALL SELECT n+1 FROM ids WHERE n+1 < $cards
        )
        INSERT INTO concepts(id, list_id, is_deleted, created_at, updated_at)
        SELECT 'concept-' || n, ?, n=1, unixepoch(), unixepoch() FROM ids
      ''',
          [list.id],
        );
        await db.customStatement(
          '''
        INSERT INTO word_variants
          (id, concept_id, word, lang_code, is_primary, is_deleted, created_at, updated_at)
        SELECT 'fr-' || id, id, 'mot ' || id, 'fr', 1, 0, unixepoch(), unixepoch()
        FROM concepts WHERE list_id = ?
        UNION ALL
        SELECT 'ko-' || id, id,
          CASE WHEN id = 'concept-0' THEN char(9, 32, 160) ELSE '단어 ' || id END,
          'ko', 1, id = 'concept-2', unixepoch(), unixepoch()
        FROM concepts WHERE list_id = ?
      ''',
          [list.id, list.id],
        );
        await db.customStatement('''
        INSERT INTO word_variants(id, concept_id, word, lang_code, audio_path, created_at, updated_at)
        VALUES('ko-secondary', 'concept-0', '남은 단어', 'ko', 'secondary.mp3', unixepoch(), unixepoch())
      ''');
        await db.customStatement(
          '''
        INSERT INTO variant_progress
          (id, user_id, variant_id, direction, state, next_review, scheduled_days, created_at, updated_at)
        SELECT 'p-' || id, 'u', 'fr-' || id, 'fr>ko', 'review',
          CASE id
            WHEN 'concept-0' THEN NULL
            WHEN 'concept-4' THEN unixepoch() - 3600
            ELSE 4102444800 + CAST(substr(id, 9) AS INTEGER)
          END,
          CASE id WHEN 'concept-4' THEN 21 ELSE 1 END, unixepoch(), unixepoch()
        FROM concepts WHERE list_id = ? AND id <> 'concept-3'
      ''',
          [list.id],
        );
        await db.customStatement('''
        INSERT INTO variant_progress(id, user_id, variant_id, direction, created_at, updated_at)
        VALUES('other-progress', 'other', 'fr-concept-3', 'fr>ko', unixepoch(), unixepoch())
      ''');
      });

      final availability = quizAvailabilityProvider((
        source: QuizSource.list,
        pair: ('fr', 'ko'),
        direction: QuizDirectionChoice.frToKo,
        listId: list.id,
      ));
      expect(await container.read(availability.future), cards - 2);
      final quiz = container.listen(_quiz, (_, _) {});
      addTearDown(quiz.close);
      await container
          .read(_quiz.notifier)
          .loadCards(
            QuizArgs(
              listId: list.id,
              mode: QuizMode.typing,
              direction: QuizDirectionChoice.frToKo,
              cardLimit: 20,
              distinctCardsOnly: true,
            ),
          );
      expect(quiz.read().errorMessage, isNull);
      final deck = quiz.read().cards;
      expect(deck.map((card) => card.progress.variantId), [
        'fr-concept-0',
        'fr-concept-4',
        'fr-concept-3',
        for (var i = 5; i < 22; i++) 'fr-concept-$i',
      ]);
      expect(deck.first.answerWords, ['남은 단어']);
      expect(deck.first.answerAudioPath, 'secondary.mp3');
      expect(deck[2].progress.state, CardState.newCard);
      expect(await db.progressDao.watchStudiedListIds('u').first, {list.id});
      expect((await progress.getListStats(list.id)).valueOrNull, {
        'total': cards - 1,
        'mastered': 1,
        'known': cards - 2,
        'due': 2,
      });
      expect((await progress.resetProgress(list.id)).isSuccess, isTrue);
      expect(await db.progressDao.getById('p-concept-33999'), isNull);
      expect(await db.progressDao.getById('other-progress'), isNotNull);
      expect((await vocab.deleteList(list.id)).isSuccess, isTrue);
      final lastVariant = (await db.conceptDao.getVariantById(
        'fr-concept-33999',
      ))!;
      expect(lastVariant.isDeleted, isTrue);
      expect(lastVariant.isSynced, isFalse);

      await db.vocabularyListDao.rememberSharedImport(
        lastVariant.id,
        lastVariant,
      );
      expect(await db.progressDao.getById('p-concept-1'), isNotNull);
      await db.transaction(() async {
        final deleted = (await db.vocabularyListDao.getById(list.id))!;
        await db.vocabularyListDao.acknowledge(deleted);
        await db.conceptDao.tombstoneListContents(list.id, 'u');
      });
      expect(await db.progressDao.getById('p-concept-1'), isNull);
      expect(await db.progressDao.getById('other-progress'), isNotNull);
      expect(
        (await db.conceptDao.getVariantById(lastVariant.id))!.isSynced,
        isTrue,
      );
      expect(
        await db.vocabularyListDao.getSharedImportBase(lastVariant.id),
        isNull,
      );
    },
  );

  test('a changed ordered pair invalidates a pending list selection', () async {
    final container = liveQuizContainer();
    final repo = container.read(vocabularyRepositoryProvider);
    final list = (await repo.watchMyLists().first).single;
    final query = quizAvailabilityProvider((
      pair: ('fr', 'ko'),
      source: QuizSource.list,
      direction: QuizDirectionChoice.both,
      listId: list.id,
    ));
    final changed = Completer<int>();
    final availability = container.listen(query, (_, value) {
      if (value.valueOrNull == 0 && !changed.isCompleted) changed.complete(0);
    });
    addTearDown(availability.close);
    expect(await container.read(query.future), 6);
    final selected = args(listId: list.id, direction: QuizDirectionChoice.both);

    final update = await repo.updateList(list.copyWith(langA: 'en'));
    expect(update.isSuccess, isTrue);
    expect(await changed.future.timeout(const Duration(seconds: 2)), 0);

    final quiz = container.listen(_quiz, (_, _) {});
    addTearDown(quiz.close);
    await container.read(_quiz.notifier).loadCards(selected);
    expect(quiz.read().isEmpty, isTrue);
    expect(quiz.read().errorMessage, isNull);
    expect(quiz.read().isComplete, isFalse);
    expect(quiz.read().cards, isEmpty);
  });

  test(
    'imported blank variants are excluded by list and smart quizzes',
    () async {
      final container = liveQuizContainer();
      final repo = container.read(vocabularyRepositoryProvider);
      const blank = ' \t\n\u00a0\u0085\u3000\ufeff';
      Map<String, Object> variant(
        String word,
        String lang, {
        bool primary = true,
      }) => {
        'word': word,
        'lang_code': lang,
        'is_primary': primary,
        'position': primary ? 0 : 1,
      };
      final imported = (await repo.importFromJson({
        'list': {
          'name': 'Legacy blanks',
          'lang_a': 'fr',
          'lang_b': 'ko',
          'concepts': [
            {
              'word_variants': [variant('chien', 'fr'), variant('   ', 'ko')],
            },
            {
              'word_variants': [
                variant('chat', 'fr'),
                variant(blank, 'ko'),
                variant('고양이', 'ko', primary: false),
              ],
            },
          ],
        },
      })).valueOrNull!;
      final concepts = await db.conceptDao.getConceptsByList(imported.id);
      final variants = [
        for (final concept in concepts)
          ...await db.conceptDao.getVariantsByConcept(concept.id),
      ];
      final secondary = variants.singleWhere((word) => word.word == '고양이');
      expect(variants.where((word) => word.word.trim().isEmpty), hasLength(2));
      expect(secondary.isPrimary, isFalse);
      expect(secondary.audioPath, isNotNull);
      for (final word in variants) {
        final direction = word.langCode == 'fr'
            ? QuizDirection.frToKo
            : QuizDirection.koToFr;
        await db.progressDao.upsertLocal(
          _due(
            word.id,
            direction,
          ).copyWith(state: CardState.review).toLocalCompanion(),
        );
      }

      final quiz = container.listen(_quiz, (_, _) {});
      addTearDown(quiz.close);
      final notifier = container.read(_quiz.notifier);
      for (final source in [
        QuizSource.list,
        QuizSource.allDue,
        QuizSource.inProgress,
      ]) {
        final listId = source == QuizSource.list ? imported.id : null;
        // Other lists have no progress, so progressive sources are also isolated.
        for (final (direction, count) in [
          (QuizDirectionChoice.frToKo, 1),
          (QuizDirectionChoice.koToFr, 1),
          (QuizDirectionChoice.both, 2),
        ]) {
          expect(
            await container.read(
              quizAvailabilityProvider((
                pair: ('fr', 'ko'),
                source: source,
                direction: direction,
                listId: listId,
              )).future,
            ),
            count,
          );
          await notifier.loadCards(
            QuizArgs(
              source: source,
              listId: listId,
              mode: QuizMode.typing,
              direction: direction,
              cardLimit: count,
              distinctCardsOnly: true,
            ),
          );
          final cards = quiz.read().cards;
          expect(cards, hasLength(count));
          for (final card in cards) {
            if (card.direction == QuizDirection.frToKo) {
              expect(card.questionWord, 'chat');
              expect(card.answerWords, ['고양이']);
              expect(card.answerAudioPath, secondary.audioPath);
            } else {
              expect(card.questionWord, '고양이');
              expect(card.answerWords, ['chat']);
              expect(card.questionAudioPath, secondary.audioPath);
            }
          }
        }
      }
      notifier.submitTextAnswer(quiz.read().currentCard!.answerWords.single);
      expect(quiz.read().answerState, QuizAnswerState.correct);
    },
  );

  test(
    'a direct reload clears previous state and discards a stale load',
    () async {
      final delayed = Completer<void>();
      final (container, sub) = harness({
        QuizDirection.frToKo: Success([
          _due(frVariantId['chat']!, QuizDirection.frToKo),
        ]),
        QuizDirection.koToFr: Success([
          _due(koVariantId['개']!, QuizDirection.koToFr),
        ]),
      }, delayed: delayed);
      final quiz = container.read(_quiz.notifier);
      await quiz.loadCards(args(cardLimit: 1));
      quiz.flipCard();
      quiz.setListening(true);
      quiz.setPartialTranscript('old transcript');
      quiz.setForeground(false);
      quiz.setPaused(true);
      expect(sub.read().isFlipped, isTrue);

      final oldLoad = quiz.loadCards(args(listId: 'slow', cardLimit: 1));
      expect(sub.read().cards, isEmpty);
      expect(sub.read().isLoading, isTrue);
      expect(sub.read().isFlipped, isFalse);
      expect(sub.read().isListening, isFalse);
      expect(sub.read().partialTranscript, isEmpty);
      audio.spokenPaths.clear();

      await quiz.loadCards(
        args(direction: QuizDirectionChoice.koToFr, cardLimit: 1),
      );
      expect(sub.read().currentCard!.questionWord, '개');
      expect(audio.spokenPaths, [sub.read().currentCard!.questionAudioPath]);
      delayed.complete();
      await oldLoad;

      expect(sub.read().currentCard!.questionWord, '개');
      expect(audio.spokenPaths, hasLength(1));
    },
  );

  test(
    'an earlier loading exception leaves the newer successful quiz intact',
    () async {
      final delayed = Completer<void>();
      final (container, sub) = harness({
        QuizDirection.frToKo: Success([
          _due(frVariantId['chat']!, QuizDirection.frToKo),
        ]),
        QuizDirection.koToFr: Success([
          _due(koVariantId['개']!, QuizDirection.koToFr),
        ]),
      }, delayed: delayed);
      final quiz = container.read(_quiz.notifier);
      final oldLoad = quiz.loadCards(args(listId: 'slow', cardLimit: 1));
      await quiz.loadCards(
        args(direction: QuizDirectionChoice.koToFr, cardLimit: 1),
      );
      final active = sub.read();
      expect(active.currentCard?.questionWord, '개');
      delayed.completeError(StateError('Old card query failed'));
      await oldLoad;
      expect(sub.read(), same(active));
      expect(sub.read().errorMessage, isNull);
    },
  );

  test(
    'single direction: cards are enriched with question + answer words',
    () async {
      final (container, sub) = harness({
        QuizDirection.frToKo: Success([
          _due(frVariantId['chat']!, QuizDirection.frToKo),
          _due(frVariantId['chien']!, QuizDirection.frToKo),
          _due(frVariantId['maison']!, QuizDirection.frToKo),
        ]),
      });

      await container.read(_quiz.notifier).loadCards(args());

      final state = sub.read();
      expect(state.isLoading, isFalse);
      expect(state.errorMessage, isNull);
      expect(state.cards.length, 3);
      expect(
        state.cards.map((c) => c.questionWord),
        containsAll(['chat', 'chien', 'maison']),
      );
      final chat = state.cards.firstWhere((c) => c.questionWord == 'chat');
      expect(chat.answerWords, contains('고양이'));
      expect(chat.questionAudioPath, startsWith('users/u/'));
      expect(chat.answerAudioPath, startsWith('users/u/'));
    },
  );

  test(
    'a loaded session prefetches every published prompt and answer',
    () async {
      final (container, _) = harness({
        QuizDirection.frToKo: Success([
          _due(frVariantId['chat']!, QuizDirection.frToKo),
          _due(frVariantId['chien']!, QuizDirection.frToKo),
          _due(frVariantId['maison']!, QuizDirection.frToKo),
        ]),
      });

      await container.read(_quiz.notifier).loadCards(args());
      await Future<void>.delayed(Duration.zero);

      expect(audio.prefetchedPaths, hasLength(6));
      expect(audio.prefetchedPaths, everyElement(startsWith('users/u/')));
    },
  );

  for (final cached in [true, false]) {
    test('the primary synonym supplies the spoken word and audio lookup '
        '(cached path: $cached) while other synonyms are accepted', () async {
      final oldId = frVariantId['chat']!;
      final old = (await db.conceptDao.getVariantById(oldId))!;
      await db.conceptDao.upsertVariant(
        old.copyWith(word: 'minou', isPrimary: false).toCompanion(false),
      );
      final primaryPath = cached ? 'seed/chat.mp3' : null;
      await db.conceptDao.upsertVariant(
        WordVariantsTableCompanion.insert(
          id: 'primary-chat',
          conceptId: old.conceptId,
          word: 'chat',
          langCode: 'fr',
          isPrimary: const Value(true),
          audioPath: Value(primaryPath),
          position: const Value(1),
          createdAt: _now,
          updatedAt: _now,
        ),
      );
      expect(
        (await db.conceptDao.getVariantsByConceptIds([
          old.conceptId,
        ], 'fr')).map((variant) => variant.word),
        ['minou', 'chat'],
      );
      final (container, sub) = harness({
        QuizDirection.koToFr: Success([
          _due(koVariantId['고양이']!, QuizDirection.koToFr),
        ]),
      });
      final quiz = container.read(_quiz.notifier);
      await quiz.loadCards(
        args(direction: QuizDirectionChoice.koToFr, cardLimit: 1),
      );
      await Future<void>.delayed(Duration.zero);
      final card = sub.read().currentCard!;
      expect(card.answerWords, ['chat', 'minou']);
      expect(audio.prefetchedWords.last, 'chat');
      expect(audio.prefetchedPaths.last, primaryPath);
      quiz.flipCard();
      expect(audio.spokenWords.last, 'chat');
      expect(audio.spokenPaths.last, primaryPath);
      quiz.submitTextAnswer('minou');
      expect(sub.read().answerState, QuizAnswerState.correct);
    });
  }

  test('each synonym of a word is accepted as the answer', () async {
    final old = (await db.conceptDao.getVariantById(frVariantId['chat']!))!;
    await db.conceptDao.upsertVariant(
      WordVariantsTableCompanion.insert(
        id: 'synonym-minou',
        conceptId: old.conceptId,
        word: 'minou',
        langCode: 'fr',
        position: const Value(1),
        createdAt: _now,
        updatedAt: _now,
      ),
    );
    for (final answer in ['chat', 'minou']) {
      final (container, sub) = harness({
        QuizDirection.koToFr: Success([
          _due(koVariantId['고양이']!, QuizDirection.koToFr),
        ]),
      });
      final quiz = container.read(_quiz.notifier);
      await quiz.loadCards(
        args(direction: QuizDirectionChoice.koToFr, cardLimit: 1),
      );
      expect(sub.read().currentCard!.answerWords.toSet(), {'chat', 'minou'});
      quiz.submitTextAnswer(answer);
      expect(sub.read().answerState, QuizAnswerState.correct, reason: answer);
    }
  });

  test('both directions fill a due-only limit with 20 distinct real '
      'SQLite cards when only one direction is due', () async {
    final remote = FakeRemote();
    final repo = VocabularyRepositoryImpl(
      db.vocabularyListDao,
      db.conceptDao,
      remote,
      'u',
      db,
    );
    final progressRepo = ProgressRepositoryImpl(
      db.progressDao,
      db.conceptDao,
      remote,
      'u',
    );
    final list = (await repo.createList(name: 'Due-only')).valueOrNull!;
    final variants = <String>{};
    for (var i = 0; i < 20; i++) {
      final concept = (await repo.addConceptWithVariants(
        listId: list.id,
        wordA: 'mot $i',
        wordB: '단어 $i',
      )).valueOrNull!;
      final question = (await db.conceptDao.getVariantsByConcept(
        concept.id,
      )).singleWhere((variant) => variant.langCode == 'fr');
      variants.add(question.id);
      await db.progressDao.upsertLocal(
        _due(question.id, QuizDirection.frToKo).toLocalCompanion(),
      );
    }
    final container = ProviderContainer(
      overrides: [
        getDueCardsUseCaseProvider.overrideWithValue(
          GetDueCardsUseCase(progressRepo),
        ),
        conceptDaoProvider.overrideWithValue(db.conceptDao),
        ...signedInAs(
          AppUser(
            id: 'u',
            username: 'learner',
            email: 'u@example.invalid',
            createdAt: _now,
          ),
        ),
        audioPlayerServiceProvider.overrideWithValue(_NoopAudio()),
      ],
    );
    addTearDown(container.dispose);
    final sub = container.listen(_quiz, (_, _) {});
    await container
        .read(_quiz.notifier)
        .loadCards(
          const QuizArgs(
            mode: QuizMode.flashcard,
            source: QuizSource.allDue,
            direction: QuizDirectionChoice.both,
            cardLimit: 20,
          ),
        );
    final cards = sub.read().cards;
    expect(cards, hasLength(20));
    expect(
      cards.map((card) => card.progress.variantId),
      unorderedEquals(variants),
    );
    expect(cards.map((card) => card.progress.direction).toSet(), {
      QuizDirection.frToKo,
    });
  });

  test('the words to study of a list, started again once they are known, deal '
      'the whole list within the same limit', () async {
    final remote = FakeRemote();
    final repo = VocabularyRepositoryImpl(
      db.vocabularyListDao,
      db.conceptDao,
      remote,
      'u',
      db,
    );
    final progressRepo = ProgressRepositoryImpl(
      db.progressDao,
      db.conceptDao,
      remote,
      'u',
    );
    final list = (await repo.createList(name: 'Longue')).valueOrNull!;
    for (var i = 0; i < 15; i++) {
      final concept = (await repo.addConceptWithVariants(
        listId: list.id,
        wordA: 'mot $i',
        wordB: '단어 $i',
      )).valueOrNull!;
      final question = (await db.conceptDao.getVariantsByConcept(
        concept.id,
      )).singleWhere((variant) => variant.langCode == 'fr');
      await db.progressDao.upsertLocal(
        _due(question.id, QuizDirection.frToKo).toLocalCompanion(),
      );
    }
    Future<void> learn(String where) => db.customUpdate(
      "UPDATE variant_progress SET state = '$where'",
      updates: {db.variantProgressTable},
    );
    final container = ProviderContainer(
      overrides: [
        getDueCardsUseCaseProvider.overrideWithValue(
          GetDueCardsUseCase(progressRepo),
        ),
        conceptDaoProvider.overrideWithValue(db.conceptDao),
        ...signedInAs(
          AppUser(
            id: 'u',
            username: 'learner',
            email: 'u@example.invalid',
            createdAt: _now,
          ),
        ),
        audioPlayerServiceProvider.overrideWithValue(_NoopAudio()),
      ],
    );
    addTearDown(container.dispose);
    final sub = container.listen(_quiz, (_, _) {});
    final again = QuizArgs(
      mode: QuizMode.flashcard,
      source: QuizSource.list,
      listId: list.id,
      direction: QuizDirectionChoice.both,
      cardLimit: 20,
      distinctCardsOnly: true,
      toStudyOnly: true,
    );
    final quiz = container.read(_quiz.notifier);
    await learn('review');
    await db.customUpdate(
      "UPDATE variant_progress SET state = 'learning' WHERE rowid = 1",
      updates: {db.variantProgressTable},
    );
    await quiz.loadCards(again);
    expect(sub.read().cards, hasLength(2), reason: 'one word, both ways');
    await learn('review');
    await quiz.loadCards(again);
    expect(sub.read().cards, hasLength(20));
  });

  test(
    'subsequent and postponed cards retain the published audio clip',
    () async {
      final (container, sub) = harness({
        QuizDirection.frToKo: Success([
          _due(frVariantId['chat']!, QuizDirection.frToKo),
          _due(frVariantId['chien']!, QuizDirection.frToKo),
        ]),
      });
      final notifier = container.read(_quiz.notifier);
      await notifier.loadCards(args(cardLimit: 2));
      final first = sub.read().currentCard!;
      expect(audio.spokenPaths.single, first.questionAudioPath);
      notifier.skipCurrentCard();
      await Future<void>.delayed(Duration.zero);
      final next = sub.read().currentCard!;
      expect(audio.spokenPaths.last, next.questionAudioPath);
      expect(sub.read().cards.last.questionAudioPath, first.questionAudioPath);
      expect(sub.read().cards.last.answerAudioPath, first.answerAudioPath);
    },
  );

  test('both directions: cards mix WITHOUT the same concept back-to-back '
      '(the old strict alternation dealt "chat" then "고양이" — the same '
      'word with the languages swapped; user report 2026-07-21)', () async {
    final (container, sub) = harness({
      QuizDirection.frToKo: Success([
        _due(frVariantId['chat']!, QuizDirection.frToKo),
        _due(frVariantId['chien']!, QuizDirection.frToKo),
      ]),
      QuizDirection.koToFr: Success([
        _due(koVariantId['고양이']!, QuizDirection.koToFr),
        _due(koVariantId['개']!, QuizDirection.koToFr),
      ]),
    });

    await container
        .read(_quiz.notifier)
        .loadCards(args(direction: QuizDirectionChoice.both, cardLimit: 4));

    final cards = sub.read().cards;
    // Both directions are present…
    expect(cards.map((c) => c.progress.direction).toSet(), {
      QuizDirection.frToKo,
      QuizDirection.koToFr,
    });
    // …and the two directions of one concept are spaced as far apart as a
    // 2-concept deck allows (greedy: both FR fronts, then both KO fronts).
    expect(cards.map((c) => c.questionWord).toList(), [
      'chat',
      'chien',
      '고양이',
      '개',
    ]);
  });

  test(
    'both mode: one side failing still builds a session from the other',
    () async {
      final (container, sub) = harness({
        QuizDirection.frToKo: const Failure(NetworkException('down')),
        QuizDirection.koToFr: Success([
          _due(koVariantId['고양이']!, QuizDirection.koToFr),
          _due(koVariantId['개']!, QuizDirection.koToFr),
        ]),
      });

      await container
          .read(_quiz.notifier)
          .loadCards(args(direction: QuizDirectionChoice.both, cardLimit: 4));

      final state = sub.read();
      expect(state.errorMessage, isNull);
      // 2 KO cards padded cyclically to the limit of 4.
      expect(state.cards.length, 4);
      expect(
        state.cards.every((c) => c.progress.direction == QuizDirection.koToFr),
        isTrue,
      );
    },
  );

  for (final source in [
    QuizSource.list,
    QuizSource.allDue,
    QuizSource.inProgress,
  ]) {
    test(
      'a ${source.name} direction failure leaves an otherwise empty pool unknown',
      () async {
        final (container, sub) = harness({
          QuizDirection.frToKo: const Failure(StorageException('read failed')),
          QuizDirection.koToFr: const Success([]),
        });
        await container
            .read(_quiz.notifier)
            .loadCards(
              QuizArgs(
                mode: QuizMode.flashcard,
                source: source,
                listId: source == QuizSource.list ? 'fixture' : null,
                direction: QuizDirectionChoice.both,
                cardLimit: 4,
              ),
            );

        final state = sub.read();
        expect(state.errorMessage, 'quiz.load_failed'.tr());
        expect(state.isLoading, isFalse);
        expect(state.isEmpty, isFalse);
        expect(state.cards, isEmpty);
      },
    );
  }

  test(
    'a direction failure still surfaces if the healthy card loses its answer',
    () async {
      await db.conceptDao.softDeleteVariant(frVariantId['chat']!);
      final (container, sub) = harness({
        QuizDirection.frToKo: const Failure(StorageException('read failed')),
        QuizDirection.koToFr: Success([
          _due(koVariantId['고양이']!, QuizDirection.koToFr),
        ]),
      });
      await container
          .read(_quiz.notifier)
          .loadCards(args(direction: QuizDirectionChoice.both, cardLimit: 4));

      final state = sub.read();
      expect(state.errorMessage, 'quiz.load_failed'.tr());
      expect(state.isEmpty, isFalse);
      expect(state.cards, isEmpty);
    },
  );

  test('a late partial failure cannot override a newer quiz', () async {
    final delayed = Completer<void>();
    final responses = <QuizDirection, Result<List<VariantProgress>>>{
      QuizDirection.frToKo: const Failure(StorageException('read failed')),
      QuizDirection.koToFr: const Success([]),
    };
    final (container, sub) = harness(
      responses,
      delayed: delayed,
      delayedDirection: QuizDirection.koToFr,
    );
    final quiz = container.read(_quiz.notifier);
    final oldLoad = quiz.loadCards(
      args(direction: QuizDirectionChoice.both, listId: 'slow', cardLimit: 4),
    );
    await Future<void>.delayed(Duration.zero);
    responses[QuizDirection.koToFr] = Success([
      _due(koVariantId['고양이']!, QuizDirection.koToFr),
    ]);
    await quiz.loadCards(
      args(direction: QuizDirectionChoice.koToFr, cardLimit: 1),
    );
    final active = sub.read();
    expect(active.currentCard?.questionWord, '고양이');
    delayed.complete();
    await oldLoad;

    expect(sub.read(), same(active));
    expect(sub.read().errorMessage, isNull);
  });

  test('both mode: both sides failing → error state, no session', () async {
    final (container, sub) = harness({
      QuizDirection.frToKo: const Failure(NetworkException('down')),
      QuizDirection.koToFr: const Failure(NetworkException('down')),
    });

    await container
        .read(_quiz.notifier)
        .loadCards(args(direction: QuizDirectionChoice.both, cardLimit: 4));

    final state = sub.read();
    expect(state.errorMessage, isNotNull);
    expect(state.isLoading, isFalse);
    expect(state.cards, isEmpty);
  });

  test('single direction failure → error state', () async {
    final (container, sub) = harness({
      QuizDirection.frToKo: const Failure(NetworkException('down')),
    });

    await container.read(_quiz.notifier).loadCards(args());

    expect(sub.read().errorMessage, isNotNull);
  });

  test(
    'no due cards exposes a retryable empty state without a result',
    () async {
      final (container, sub) = harness({
        QuizDirection.frToKo: const Success([]),
      });

      await container.read(_quiz.notifier).loadCards(args());

      final state = sub.read();
      expect(state.isEmpty, isTrue);
      expect(state.isComplete, isFalse);
      expect(state.errorMessage, isNull);
      expect(state.cards, isEmpty);
    },
  );

  test(
    'availability matches the live quiz for the pair, source and direction',
    () async {
      final remote = FakeRemote();
      final repo = VocabularyRepositoryImpl(
        db.vocabularyListDao,
        db.conceptDao,
        remote,
        'u',
        db,
      );
      final list = (await repo.watchMyLists().first).single;
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          vocabularyRemoteProvider.overrideWithValue(remote),
          ...signedInAs(
            AppUser(
              id: 'u',
              username: 'learner',
              email: 'u@example.invalid',
              createdAt: _now,
            ),
          ),
          audioPlayerServiceProvider.overrideWithValue(_NoopAudio()),
        ],
      );
      addTearDown(container.dispose);
      QuizAvailabilityQuery query(
        QuizSource source,
        QuizDirectionChoice direction, {
        (String, String) pair = ('fr', 'ko'),
      }) => (
        pair: pair,
        source: source,
        direction: direction,
        listId: source == QuizSource.list ? list.id : null,
      );
      Future<int> count(QuizAvailabilityQuery query) =>
          container.read(quizAvailabilityProvider(query).future);

      const forward = QuizDirectionChoice.frToKo;
      const backward = QuizDirectionChoice.koToFr;
      const both = QuizDirectionChoice.both;
      expect(await count(query(QuizSource.inProgress, both)), 0);
      expect(await count(query(QuizSource.allDue, both)), 0);
      expect(await count(query(QuizSource.list, both)), 6);

      final saved = _due(
        frVariantId['chat']!,
        QuizDirection.frToKo,
      ).copyWith(state: CardState.review, timesShown: 1);
      await db.progressDao.upsertLocal(saved.toLocalCompanion());
      final incomplete = (await repo.createConcept(
        listId: list.id,
      )).valueOrNull!;
      final noTranslation = (await repo.createVariant(
        conceptId: incomplete.id,
        word: 'unanswered',
        langCode: 'fr',
      )).valueOrNull!;
      await db.progressDao.upsertLocal(
        _due(
          noTranslation.id,
          QuizDirection.frToKo,
        ).copyWith(state: CardState.review).toLocalCompanion(),
      );
      expect(await count(query(QuizSource.allDue, backward)), 0);
      expect(
        await count(query(QuizSource.allDue, both, pair: ('ko', 'fr'))),
        0,
      );
      expect(await count(query(QuizSource.inProgress, forward)), 1);
      expect(await count(query(QuizSource.inProgress, backward)), 0);
      expect(await count(query(QuizSource.list, both)), 6);

      final due = quizAvailabilityProvider(query(QuizSource.allDue, forward));
      final disappeared = Completer<void>();
      final availability = container.listen(due, (_, value) {
        if (value.valueOrNull == 0 && !disappeared.isCompleted) {
          disappeared.complete();
        }
      });
      addTearDown(availability.close);
      expect(await container.read(due.future), 1);
      final keptQuiz = container.listen(_quiz, (_, _) {});
      addTearDown(keptQuiz.close);
      final quiz = container.read(_quiz.notifier);
      const args = QuizArgs(
        source: QuizSource.allDue,
        mode: QuizMode.flashcard,
        direction: forward,
        cardLimit: 1,
      );
      await quiz.loadCards(args);
      expect(keptQuiz.read().cards.single.questionWord, 'chat');

      await db.progressDao.upsertLocal(
        saved
            .copyWith(nextReview: DateTime.now().add(const Duration(days: 1)))
            .toLocalCompanion(),
      );
      await disappeared.future.timeout(const Duration(seconds: 2));
      expect(await count(query(QuizSource.inProgress, forward)), 1);
      await quiz.loadCards(args);
      expect(keptQuiz.read().isEmpty, isTrue);
      expect(keptQuiz.read().isComplete, isFalse);
      expect(await db.quizSessionDao.getSessionsByUser('u'), isEmpty);
    },
  );

  test(
    'a progress row pointing at a missing variant is dropped, not crashed',
    () async {
      final (container, sub) = harness({
        QuizDirection.frToKo: Success([
          _due(frVariantId['chat']!, QuizDirection.frToKo),
          _due('no-such-variant', QuizDirection.frToKo),
        ]),
      });

      await container.read(_quiz.notifier).loadCards(args(cardLimit: 2));

      final state = sub.read();
      expect(state.errorMessage, isNull);
      // The broken row is dropped; the survivor is padded up to the limit.
      expect(state.cards.length, 2);
      expect(state.cards.every((c) => c.questionWord == 'chat'), isTrue);
    },
  );

  for (final source in [QuizSource.list, QuizSource.inProgress]) {
    test(
      'a prepared session loads the advertised distinct ${source.name} cards',
      () async {
        final remote = FakeRemote();
        final repo = VocabularyRepositoryImpl(
          db.vocabularyListDao,
          db.conceptDao,
          remote,
          'u',
          db,
        );
        final list = (await repo.createList(
          name: 'Practice selection',
        )).valueOrNull!;
        final expected = <String>{};
        final total = source == QuizSource.list ? 10 : 6;
        for (var i = 0; i < total; i++) {
          final concept = (await repo.addConceptWithVariants(
            listId: list.id,
            wordA: 'mot $i',
            wordB: '단어 $i',
          )).valueOrNull!;
          final variant = (await db.conceptDao.getVariantsByConcept(
            concept.id,
          )).singleWhere((word) => word.langCode == 'fr');
          expected.add(variant.id);
          await db.progressDao.upsertLocal(
            _due(variant.id, QuizDirection.frToKo)
                .copyWith(
                  state: CardState.review,
                  nextReview: i == 0
                      ? _now
                      : DateTime.now().add(const Duration(days: 1)),
                )
                .toLocalCompanion(),
          );
        }
        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            vocabularyRemoteProvider.overrideWithValue(remote),
            ...signedInAs(
              AppUser(
                id: 'u',
                username: 'learner',
                email: 'u@example.invalid',
                createdAt: _now,
              ),
            ),
            audioPlayerServiceProvider.overrideWithValue(_NoopAudio()),
          ],
        );
        addTearDown(container.dispose);
        final configuredList = source == QuizSource.list ? list.id : null;
        final direction = source == QuizSource.list
            ? QuizDirectionChoice.frToKo
            : QuizDirectionChoice.both;
        final available = await container.read(
          quizAvailabilityProvider((
            pair: ('fr', 'ko'),
            source: source,
            direction: direction,
            listId: configuredList,
          )).future,
        );
        expect(available, total);
        final reading = container.listen(_quiz, (_, _) {});
        addTearDown(reading.close);
        final quiz = container.read(_quiz.notifier);
        await quiz.loadCards(
          QuizArgs(
            listId: configuredList,
            source: source,
            mode: QuizMode.flashcard,
            direction: direction,
            cardLimit: available,
            distinctCardsOnly: true,
          ),
        );
        expect(
          reading.read().cards.map((card) => card.progress.variantId),
          unorderedEquals(expected),
        );
        if (source == QuizSource.list) {
          await quiz.loadCards(
            QuizArgs(
              listId: configuredList,
              mode: QuizMode.flashcard,
              direction: direction,
              cardLimit: total,
            ),
          );
          expect(reading.read().cards, hasLength(total));
          expect(
            reading.read().cards.map((card) => card.progress.variantId).toSet(),
            hasLength(1),
          );
        }
      },
    );
  }

  test(
    'fewer due cards than the limit → padded cyclically to the limit',
    () async {
      final (container, sub) = harness({
        QuizDirection.frToKo: Success([
          _due(frVariantId['chat']!, QuizDirection.frToKo),
        ]),
      });

      await container.read(_quiz.notifier).loadCards(args(cardLimit: 3));

      final state = sub.read();
      expect(state.cards.length, 3);
      expect(state.cards.every((c) => c.questionWord == 'chat'), isTrue);
      expect(state.isComplete, isFalse);
    },
  );

  group('session sources on the real database', () {
    /// Seeds [words] in a new list and returns the list id with the variant
    /// ids of each word, French then Korean.
    Future<(String, Map<String, (String, String)>)> seedList(
      ProviderContainer container,
      String name,
      List<(String, String)> words,
    ) async {
      final vocab = container.read(vocabularyRepositoryProvider);
      final list = (await vocab.createList(name: name)).valueOrNull!;
      final ids = <String, (String, String)>{};
      for (final (fr, ko) in words) {
        final concept = (await vocab.addConceptWithVariants(
          listId: list.id,
          wordA: fr,
          wordB: ko,
        )).valueOrNull!;
        final variants = await db.conceptDao.getVariantsByConcept(concept.id);
        ids[fr] = (
          variants.firstWhere((v) => v.langCode == 'fr').id,
          variants.firstWhere((v) => v.langCode == 'ko').id,
        );
      }
      return (list.id, ids);
    }

    Future<void> schedule(String variantId, DateTime nextReview) =>
        db.progressDao.upsert(
          VariantProgressTableCompanion.insert(
            id: 'p-$variantId',
            userId: 'u',
            variantId: variantId,
            direction: QuizDirection.frToKo.name,
            state: const Value('review'),
            nextReview: Value(nextReview),
            createdAt: _now,
            updatedAt: _now,
          ),
        );

    Future<QuizState> load(ProviderContainer container, QuizArgs args) async {
      final quiz = container.listen(_quiz, (_, _) {});
      addTearDown(quiz.close);
      await container.read(_quiz.notifier).loadCards(args);
      expect(quiz.read().errorMessage, isNull);
      return quiz.read();
    }

    test('a list session only loads cards from the chosen list', () async {
      final container = liveQuizContainer();
      // The other list comes first, and the limit is above the chosen list's
      // size: a missing list filter would let its words in.
      await seedList(container, 'Fruits', [('pomme', '사과'), ('poire', '배')]);
      final (chosen, _) = await seedList(container, 'Animaux', [
        ('lapin', '토끼'),
        ('cheval', '말'),
      ]);

      final state = await load(
        container,
        QuizArgs(
          listId: chosen,
          mode: QuizMode.flashcard,
          direction: QuizDirectionChoice.frToKo,
          cardLimit: 4,
        ),
      );
      expect(state.cards.map((card) => card.questionWord).toSet(), {
        'lapin',
        'cheval',
      });
    });

    test('a due-only session loads the due cards of every list and no '
        'other card', () async {
      final container = liveQuizContainer();
      final (_, animals) = await seedList(container, 'Animaux', [
        ('lapin', '토끼'),
        ('cheval', '말'),
      ]);
      final (_, fruits) = await seedList(container, 'Fruits', [
        ('pomme', '사과'),
        ('poire', '배'),
      ]);
      final now = DateTime.now();
      await schedule(
        animals['lapin']!.$1,
        now.subtract(const Duration(days: 1)),
      );
      await schedule(animals['cheval']!.$1, now.add(const Duration(days: 30)));
      await schedule(
        fruits['pomme']!.$1,
        now.subtract(const Duration(hours: 2)),
      );
      // 'poire' was never studied: a new card is not due. The limit is above
      // the two due cards, so a card let in by mistake would show.

      final state = await load(
        container,
        const QuizArgs(
          source: QuizSource.allDue,
          mode: QuizMode.flashcard,
          direction: QuizDirectionChoice.frToKo,
          cardLimit: 5,
        ),
      );
      expect(state.cards.map((card) => card.questionWord).toSet(), {
        'lapin',
        'pomme',
      });
    });

    Future<void> expectAsked(
      QuizDirectionChoice direction, {
      required String question,
      required String answer,
    }) async {
      final container = liveQuizContainer();
      final (list, _) = await seedList(container, 'Animaux', [('lapin', '토끼')]);
      final state = await load(
        container,
        QuizArgs(
          listId: list,
          mode: QuizMode.flashcard,
          direction: direction,
          cardLimit: 1,
        ),
      );
      expect(state.cards, hasLength(1));
      expect(state.cards.single.questionWord, question);
      expect(state.cards.single.answerWords, [answer]);
    }

    test('the list direction asks in French and expects Korean', () async {
      await expectAsked(
        QuizDirectionChoice.frToKo,
        question: 'lapin',
        answer: '토끼',
      );
    });

    test('the reverse direction asks in Korean and expects French', () async {
      await expectAsked(
        QuizDirectionChoice.koToFr,
        question: '토끼',
        answer: 'lapin',
      );
    });
  });
}
