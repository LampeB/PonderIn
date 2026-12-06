// ignore_for_file: invalid_use_of_internal_member
import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Locale;

import 'package:audioplayers/audioplayers.dart' show PlayerState;
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/drift.dart'
    show
        ApplyInterceptor,
        BooleanExpressionOperators,
        QueryExecutor,
        QueryInterceptor,
        Value;
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unorm_dart/unorm_dart.dart' as unorm;
import 'package:vocab_kr/core/errors/failure.dart';
import 'package:vocab_kr/core/grammar/grammar_drill_generator.dart';
import 'package:vocab_kr/core/grammar/rule_mastery.dart';
import 'package:vocab_kr/core/utils/fsrs_algorithm.dart';
import 'package:vocab_kr/core/utils/list_mastery.dart';
import 'package:vocab_kr/data/datasources/local/app_database.dart';
import 'package:vocab_kr/data/sync/push_sync.dart';
import 'package:vocab_kr/domain/entities/app_user.dart';
import 'package:vocab_kr/domain/entities/subscription_type.dart';
import 'package:vocab_kr/domain/repositories/auth_repository.dart';
import 'package:vocab_kr/domain/usecases/quiz/get_due_cards_usecase.dart';
import 'package:vocab_kr/presentation/providers/audio/audio_provider.dart';
import 'package:vocab_kr/presentation/providers/auth/auth_provider.dart';
import 'package:vocab_kr/presentation/providers/grammar/grammar_provider.dart';
import 'package:vocab_kr/presentation/providers/lists/vocabulary_provider.dart';
import 'package:vocab_kr/presentation/providers/notifications/notification_provider.dart';
import 'package:vocab_kr/presentation/providers/quiz/quiz_provider.dart';
import 'package:vocab_kr/presentation/providers/settings/dev_grammar_unlock_provider.dart';
import 'package:vocab_kr/presentation/widgets/app_shell.dart';
import 'package:vocab_kr/services/audio/audio_player_service.dart';
import 'package:vocab_kr/services/notifications/notification_service.dart';
import '../helpers/fake_remote.dart';
import '../helpers/pump_screen.dart' show initTestLocalization;

final _quiz = quizProvider(Object());

class _GrammarReads extends QueryInterceptor {
  final selects = <({String sql, List<Object?> args})>[];
  final started = Completer<void>();
  Completer<void>? holdDrill;
  bool record = false;

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    if (record) selects.add((sql: statement, args: args));
    final held = holdDrill;
    if (held != null && statement.contains('MAX(p.scheduled_days)')) {
      holdDrill = null;
      started.complete();
      await held.future;
    }
    return super.runSelect(executor, statement, args);
  }
}

/// Grammar drill sessions through the REAL quiz flow: cards generated from
/// the rule + mastered words, answers recording rule progress (never FSRS),
/// cartes never counting, mastery reached at the target.

class _NoopAudio implements AudioPlayerService {
  @override
  Future<void> warmUp(String langCode) async {}
  @override
  Future<void> prefetch(
    String text,
    String langCode, {
    String? audioPath,
  }) async {}
  @override
  Future<void> speak(
    String text,
    String langCode, {
    String? audioPath,
    bool requirePlayback = false,
    bool Function()? keepGoing,
  }) async {}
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

class _FakeAuthRepo implements AuthRepository {
  @override
  AppUser? get currentUser => null;
  @override
  Future<Result<void>> updateStreak({
    required String userId,
    required DateTime studyDate,
  }) async => const Success(null);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FixedGrammarUnlock extends DevGrammarUnlockNotifier {
  _FixedGrammarUnlock(this.value);

  final bool value;

  @override
  bool build() => value;
}

class _FakeAuthNotifier extends AuthNotifier {
  @override
  Future<AppUser?> build() async => null;
  @override
  Future<void> reloadProfile() async {}
}

class _FakeNotifService implements NotificationService {
  @override
  Future<void> cancelStreakWarning() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CountingPushSync implements PushSync {
  int drains = 0;
  final firstDrain = Completer<void>();

  @override
  Future<int> pushAll() async {
    if (++drains == 1) firstDrain.complete();
    return 0;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late DrillWord catalogKimchi;
  late DrillWord catalogFrenchWater;
  final localeCopies = <String, Map<String, dynamic>>{};
  setUpAll(() async {
    await initTestLocalization();
    final layer =
        jsonDecode(
              await rootBundle.loadString('assets/seed/vocab/lang/en.json'),
            )
            as Map<String, dynamic>;
    final registry =
        jsonDecode(
              await rootBundle.loadString('assets/seed/vocab/registry.json'),
            )
            as Map<String, dynamic>;
    final entry =
        (layer['entries'] as Map<String, dynamic>)['kimchi']
            as Map<String, dynamic>;
    final primary = (entry['words'] as List)
        .cast<Map<String, dynamic>>()
        .singleWhere((word) => word['is_primary'] == true);
    final concept = (registry['concepts'] as List)
        .cast<Map<String, dynamic>>()
        .singleWhere((concept) => concept['id'] == 'kimchi');
    final food = (registry['lists'] as List)
        .cast<Map<String, dynamic>>()
        .singleWhere((list) => list['id'] == 'starter-food');
    expect(food['concepts'] as List, contains('kimchi'));
    catalogKimchi = DrillWord(
      word: primary['word'] as String,
      category: concept['category'] as String,
    );
    final frenchLayer =
        jsonDecode(
              await rootBundle.loadString('assets/seed/vocab/lang/fr.json'),
            )
            as Map<String, dynamic>;
    final water =
        (frenchLayer['entries'] as Map<String, dynamic>)['eau']
            as Map<String, dynamic>;
    final waterPrimary = (water['words'] as List)
        .cast<Map<String, dynamic>>()
        .singleWhere((word) => word['is_primary'] == true);
    final waterMetadata = (registry['concepts'] as List)
        .cast<Map<String, dynamic>>()
        .singleWhere((concept) => concept['id'] == 'eau');
    expect(food['concepts'] as List, contains('eau'));
    catalogFrenchWater = DrillWord(
      word: waterPrimary['word'] as String,
      category: waterMetadata['category'] as String,
    );
    for (final locale in ['fr', 'en', 'ko']) {
      localeCopies[locale] =
          jsonDecode(
                await rootBundle.loadString('assets/translations/$locale.json'),
              )
              as Map<String, dynamic>;
    }
  });

  late AppDatabase db;
  late ProviderContainer container;
  late _GrammarReads sql;

  const words = [
    DrillWord(word: '학생', category: 'nom'),
    DrillWord(word: '친구', category: 'nom'),
    DrillWord(word: '물', category: 'nom'),
    DrillWord(word: '커피', category: 'nom'),
    DrillWord(word: '밥', category: 'nom'),
  ];
  const frenchVerbs = [
    DrillWord(word: 'travailler', category: 'verbe'),
    DrillWord(word: 'parler', category: 'verbe'),
    DrillWord(word: 'écouter', category: 'verbe'),
    DrillWord(word: 'regarder', category: 'verbe'),
    DrillWord(word: 'manger', category: 'verbe'),
  ];
  const frenchFoods = [
    DrillWord(word: 'eau', category: 'nom', tags: ['f']),
    DrillWord(word: 'pomme', category: 'nom', tags: ['f']),
    DrillWord(word: 'pain', category: 'nom', tags: ['m']),
    DrillWord(word: 'riz', category: 'nom', tags: ['m']),
    DrillWord(word: 'soupe', category: 'nom', tags: ['f']),
  ];

  ProviderContainer makeContainer({
    List<Override> overrides = const [],
    StateProvider<AppUser?>? account,
    bool useCatalog = false,
  }) {
    final c = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        vocabularyRemoteProvider.overrideWithValue(FakeRemote()),
        if (!useCatalog)
          grammarQuizPreparationProvider.overrideWithValue(
            (rule, _, targetLang) async => (
              prerequisites: (
                progress: {
                  for (final token in rule.prerequisiteLists)
                    token: const PrerequisiteProgress(known: 5, total: 5),
                },
                names: const <String, String>{},
                listIds: const <String, String>{},
                sources: const <String, String>{},
              ),
              words: switch ((ruleId: rule.id, targetLang: targetLang)) {
                (
                  ruleId: 'fr-negation-ne-pas' || 'fr-present-er',
                  targetLang: 'fr',
                ) =>
                  frenchVerbs,
                (ruleId: 'en-negation-dont', targetLang: 'en') => const [
                  DrillWord(word: 'to work', category: 'verbe'),
                  DrillWord(word: 'to speak', category: 'verbe'),
                  DrillWord(word: 'to listen', category: 'verbe'),
                  DrillWord(word: 'to watch', category: 'verbe'),
                  DrillWord(word: 'to eat', category: 'verbe'),
                ],
                (ruleId: 'en-plural-s-es', targetLang: 'en') => [
                  const DrillWord(word: 'water', category: 'nom'),
                  const DrillWord(word: 'coffee', category: 'nom'),
                  const DrillWord(word: 'milk', category: 'nom'),
                  const DrillWord(word: 'bread', category: 'nom'),
                  catalogKimchi,
                ],
                (ruleId: _, targetLang: 'fr') => frenchFoods,
                _ => words,
              },
            ),
          ),
        if (account == null)
          currentUserProvider.overrideWithValue(
            AppUser(
              id: 'u',
              email: 't@t.fr',
              username: 't',
              subscriptionType: SubscriptionType.free,
              createdAt: DateTime(2026),
            ),
          )
        else
          currentUserProvider.overrideWith((ref) => ref.watch(account)),
        audioPlayerServiceProvider.overrideWithValue(_NoopAudio()),
        authRepositoryProvider.overrideWithValue(_FakeAuthRepo()),
        authStateProvider.overrideWith(_FakeAuthNotifier.new),
        notificationServiceProvider.overrideWithValue(_FakeNotifService()),
        ...overrides,
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    sql = _GrammarReads();
    db = AppDatabase.forTesting(NativeDatabase.memory().interceptWith(sql));
    container = makeContainer();
    addTearDown(db.close);
  });

  QuizArgs args({QuizMode mode = QuizMode.typing, int cardLimit = 3}) =>
      QuizArgs(
        source: QuizSource.grammar,
        ruleId: 'particule-theme-eun-neun',
        ruleTitle: 'La particule de thème 은/는',
        mode: mode,
        direction: QuizDirectionChoice.frToKo,
        cardLimit: cardLimit,
      );

  Future<ProviderContainer> masterCatalog(
    String langA,
    String langB, {
    ProviderContainer? inSession,
  }) async {
    final session = inSession ?? makeContainer(useCatalog: true);
    await session.read(starterSeederProvider).ensureSeededForPair(langA, langB);
    final lists = await session
        .read(vocabularyRepositoryProvider)
        .watchMyLists()
        .first;
    final now = DateTime(2026);
    for (final list in lists.where(
      (list) => list.langA == langA && list.langB == langB,
    )) {
      final concepts = await db.conceptDao.getConceptsByList(list.id);
      final variants = await db.conceptDao.getVariantsByConceptIds([
        for (final concept in concepts) concept.id,
      ], langB);
      for (final variant in variants) {
        await db.progressDao.upsert(
          VariantProgressTableCompanion.insert(
            id: 'progress-${variant.id}',
            userId: 'u',
            variantId: variant.id,
            direction: '$langA>$langB',
            state: const Value('review'),
            createdAt: now,
            updatedAt: now,
          ),
        );
      }
    }
    return session;
  }

  test(
    'live grammar projections stay scoped and stop after both lessons close',
    () async {
      final account = StateProvider<AppUser?>(
        (ref) => AppUser(
          id: 'u',
          email: 'u@test.example',
          username: 'Learner',
          createdAt: DateTime(2026),
        ),
      );
      final session = makeContainer(useCatalog: true, account: account);
      await masterCatalog('en', 'ko', inSession: session);
      await masterCatalog('ko', 'fr', inSession: session);

      final korean = ruleStatusesProvider('ko');
      final french = ruleStatusesProvider('fr');
      var statusUpdates = 0;
      final ko = session.listen(korean, (_, _) => statusUpdates++);
      final fr = session.listen(french, (_, _) => statusUpdates++);
      addTearDown(ko.close);
      addTearDown(fr.close);
      const articleRule = 'fr-articles-le-la';
      final initialKo = await session.read(korean.future);
      expect(initialKo.any((s) => s.enoughWords), isTrue);
      final initialFr = (await session.read(
        french.future,
      )).singleWhere((s) => s.rule.id == articleRule);
      expect(initialFr.availability, RuleAvailability.unlocked);
      expect(initialFr.enoughWords, isTrue);

      final now = DateTime(2026);
      // Simulate a restore arriving through the same DAO writes that update the
      // local tables. Even a retained cross-account FSRS reference cannot make
      // the other account's row part of the current learner's projection.
      Future<void> restoreWord(String id, String owner, String target) =>
          db.transaction(() async {
            await db.vocabularyListDao.upsert(
              VocabularyListsTableCompanion.insert(
                id: id,
                ownerId: owner,
                name: id,
                langA: const Value('ko'),
                langB: Value(target),
                seedId: Value('starter-food:ko>$target'),
                createdAt: now,
                updatedAt: now,
              ),
            );
            await db.conceptDao.upsert(
              ConceptsTableCompanion.insert(
                id: 'concept-$id',
                listId: id,
                category: const Value('nom'),
                createdAt: now,
                updatedAt: now,
              ),
            );
            await db.conceptDao.upsertVariant(
              WordVariantsTableCompanion.insert(
                id: 'variant-$id',
                conceptId: 'concept-$id',
                langCode: target,
                word: 'mot-$id',
                createdAt: now,
                updatedAt: now,
              ),
            );
            await db.batch((batch) {
              for (final userId in {'u', owner}) {
                batch.insert(
                  db.variantProgressTable,
                  VariantProgressTableCompanion.insert(
                    id: 'progress-$id-$userId',
                    userId: userId,
                    variantId: 'variant-$id',
                    direction: 'ko>$target',
                    state: const Value('review'),
                    createdAt: now,
                    updatedAt: now,
                  ),
                );
              }
            });
          });

      Future<void> settleReads() async {
        await Future<void>.delayed(const Duration(milliseconds: 25));
        await session.pump();
      }

      await settleReads();
      final beforeRestore = statusUpdates;
      sql.record = true;
      await restoreWord('foreign', 'another-account', 'fr');
      await settleReads();
      await restoreWord('other-language', 'u', 'es');
      await settleReads();
      expect(statusUpdates, beforeRestore);
      expect(sql.selects, hasLength(8)); // two snapshots per target per commit
      expect(
        sql.selects.every(
          (select) =>
              select.args.contains('u') &&
              (select.args.contains('ko') || select.args.contains('fr')) &&
              !select.sql.contains('GROUP_CONCAT') &&
              (select.sql.contains('MAX(p.scheduled_days)') ||
                  select.sql.contains('WITH tokens')),
        ),
        isTrue,
      );

      final denominator = initialFr.prereqTotals['starter-food']! + 1;
      final changed = Completer<RuleStatus>();
      final updates = session.listen(french, (_, next) {
        final article = next.asData?.value.singleWhere(
          (s) => s.rule.id == articleRule,
        );
        if (article?.prereqTotals['starter-food'] == denominator &&
            !changed.isCompleted) {
          changed.complete(article);
        }
      });
      addTearDown(updates.close);
      await db.conceptDao.upsert(
        ConceptsTableCompanion.insert(
          id: 'a-new-food-concept',
          listId: initialFr.prereqListIds['starter-food']!,
          createdAt: now,
          updatedAt: now,
        ),
      );
      expect(
        (await changed.future.timeout(
          const Duration(seconds: 3),
        )).prereqProgress['starter-food'],
        lessThan(1),
      );
      updates.close();

      session.read(account.notifier).state = session
          .read(account)!
          .copyWith(id: 'another-account');
      await session.pump();
      final switchedFr = (await session.read(
        french.future,
      )).singleWhere((s) => s.rule.id == articleRule);
      expect(switchedFr.prereqListIds['starter-food'], 'foreign');
      expect(switchedFr.prereqTotals['starter-food'], 1);
      expect(switchedFr.enoughWords, isFalse);
      expect(
        (await session.read(korean.future)).every((s) => !s.enoughWords),
        isTrue,
      );

      ko.close();
      fr.close();
      await settleReads();
      await settleReads();
      expect(session.exists(korean), isFalse);
      expect(session.exists(french), isFalse);
      expect(session.exists(grammarProgressProvider), isFalse);
      expect(session.exists(grammarPrerequisitesProvider('fr')), isFalse);
      expect(session.exists(grammarPrerequisitesProvider('ko')), isFalse);
      expect(session.exists(drillWordsProvider('ko')), isFalse);
      sql.selects.clear();
      await restoreWord('after-closing', 'u', 'fr');
      await settleReads();
      expect(sql.selects, isEmpty);
    },
  );

  test(
    'quiz waits for the catalog snapshot without opening live subscriptions',
    () async {
      final session = await masterCatalog('en', 'ko');
      final quiz = session.listen(_quiz, (_, _) {});
      addTearDown(quiz.close);
      final held = Completer<void>();
      sql.holdDrill = held;
      addTearDown(() {
        if (!held.isCompleted) held.complete();
      });

      final loading = session.read(_quiz.notifier).loadCards(args());
      await sql.started.future.timeout(const Duration(seconds: 3));
      await session.pump();
      expect(quiz.read().isLoading, isTrue);
      expect(session.exists(drillWordsProvider('ko')), isFalse);
      expect(session.exists(grammarPrerequisitesProvider('ko')), isFalse);
      held.complete();
      await loading.timeout(const Duration(seconds: 3));
      expect(quiz.read().isLoading, isFalse);
      expect(quiz.read().cards, hasLength(3));

      await session.pump();
      await session.pump();
      await session.pump();
      expect(session.exists(drillWordsProvider('ko')), isFalse);
      expect(session.exists(grammarPrerequisitesProvider('ko')), isFalse);
      expect(quiz.read().cards, hasLength(3));
    },
  );

  test(
    'restarting checks the current number of eligible French nouns',
    () async {
      const ruleId = 'fr-articles-le-la';
      final session = await masterCatalog('ko', 'fr');
      final statuses = ruleStatusesProvider('fr');
      final lesson = session.listen(statuses, (_, _) {});
      addTearDown(lesson.close);
      final status = (await session.read(
        statuses.future,
      )).singleWhere((s) => s.rule.id == ruleId);
      final foodId = status.prereqListIds['starter-food']!;
      final food = await db.conceptDao.getConceptsByList(foodId);
      final variants = await db.conceptDao.getVariantsByConceptIds(
        food.map((row) => row.id).toList(),
        'fr',
      );
      final prepare = session.read(grammarQuizPreparationProvider);
      final module = (await session.read(grammarModuleProvider('fr').future))!;
      final generator = GrammarDrillGenerator(module);
      final initial = await prepare(status.rule, 'u', 'fr');
      final otherNames = generator
          .eligibleWords(status.rule, initial.words)
          .where((word) => word.word != 'eau')
          .take(4)
          .map((word) => word.word)
          .toSet();
      expect(otherNames, hasLength(4));

      Future<void> removeGenderExcept(Set<String> remaining) =>
          (db.update(db.wordVariantsTable)..where(
                (v) => v.id.isIn(
                  variants
                      .where((w) => !remaining.contains(w.word))
                      .map((w) => w.id),
                ),
              ))
              .write(
                const WordVariantsTableCompanion(contextTags: Value('[]')),
              );

      await removeGenderExcept({'eau', ...otherNames});
      final quiz = session.listen(_quiz, (_, _) {});
      addTearDown(quiz.close);
      final notifier = session.read(_quiz.notifier);
      const selected = QuizArgs(
        source: QuizSource.grammar,
        ruleId: ruleId,
        mode: QuizMode.typing,
        direction: QuizDirectionChoice.frToKo,
        cardLimit: 10,
        langA: 'ko',
        langB: 'fr',
      );
      expect(
        generator.eligibleWords(
          status.rule,
          (await prepare(status.rule, 'u', 'fr')).words,
        ),
        hasLength(5),
      );
      await notifier.loadCards(selected);
      expect(quiz.read().cards, hasLength(10));

      await removeGenderExcept({'eau'});
      await notifier.loadCards(selected);
      expect(quiz.read().isGrammarBlocked, isTrue);
      expect(quiz.read().grammarPrerequisiteListId, foodId);
      expect(quiz.read().cards, isEmpty);
      expect(quiz.read().isComplete, isFalse);
      notifier.submitTextAnswer("l'eau");
      expect(await db.grammarProgressDao.get('u', ruleId), isNull);
      expect(await db.reviewEventDao.getByUser('u'), isEmpty);

      final (:words, :prerequisites) = await prepare(status.rule, 'u', 'fr');
      expect(generator.eligibleWords(status.rule, words).map((w) => w.word), [
        'eau',
      ]);
      expect(grammarPrerequisitesAreKnown(status.rule, prerequisites), isTrue);
    },
  );

  test(
    'a direct a/an relaunch also checks both current prerequisite lists',
    () async {
      const ruleId = 'en-articles-a-an';
      final session = await masterCatalog('fr', 'en');
      final statuses = ruleStatusesProvider('en');
      final lesson = session.listen(statuses, (_, _) {});
      addTearDown(lesson.close);
      final status = (await session.read(
        statuses.future,
      )).singleWhere((s) => s.rule.id == ruleId);
      expect(status.rule.prerequisiteLists, [
        'starter-food',
        'starter-greetings',
      ]);
      expect(status.rule.minKnownWords, {'nom': 5});
      final module = (await session.read(grammarModuleProvider('en').future))!;
      final generator = GrammarDrillGenerator(module);
      final prepare = session.read(grammarQuizPreparationProvider);
      final initial = await prepare(status.rule, 'u', 'en');
      expect(
        generator
            .eligibleWords(status.rule, initial.words)
            .where((word) => word.category == 'nom'),
        hasLength(7),
      );

      final quiz = session.listen(_quiz, (_, _) {});
      addTearDown(quiz.close);
      final notifier = session.read(_quiz.notifier);
      const selected = QuizArgs(
        source: QuizSource.grammar,
        ruleId: ruleId,
        mode: QuizMode.typing,
        direction: QuizDirectionChoice.frToKo,
        cardLimit: 10,
        langB: 'en',
      );
      await notifier.loadCards(selected);
      expect(quiz.read().cards, hasLength(10));

      final greetingsId = status.prereqListIds['starter-greetings']!;
      final now = DateTime(2026);
      await db.batch((batch) {
        for (var i = 0; i < status.prereqTotals['starter-greetings']!; i++) {
          final id = 'new-greeting-$i';
          batch.insert(
            db.conceptsTable,
            ConceptsTableCompanion.insert(
              id: id,
              listId: greetingsId,
              createdAt: now,
              updatedAt: now,
            ),
          );
          batch.insert(
            db.wordVariantsTable,
            WordVariantsTableCompanion.insert(
              id: '$id-en',
              conceptId: id,
              langCode: 'en',
              word: 'Greeting $i',
              createdAt: now,
              updatedAt: now,
            ),
          );
        }
      });
      await notifier.loadCards(selected);
      expect(quiz.read().isGrammarBlocked, isTrue);
      expect(quiz.read().grammarPrerequisiteListId, greetingsId);
      expect(quiz.read().cards, isEmpty);
      final (:words, :prerequisites) = await prepare(status.rule, 'u', 'en');
      expect(prerequisites.progress['starter-greetings']!.fraction, 0.5);
      expect(grammarPrerequisitesAreKnown(status.rule, prerequisites), isFalse);
      expect(generator.canGenerate(status.rule, words), isTrue);
    },
  );

  void moveToExercise(
    ProviderSubscription<QuizState> sub,
    QuizNotifier notifier,
    String word, {
    String? person,
  }) {
    final state = sub.read();
    final index = state.cards.indexWhere(
      (card) =>
          !card.isRequeue &&
          card.grammarAudioPrompt?.word == word &&
          (person == null || card.progress.variantId.endsWith('|$person')),
      state.currentIndex,
    );
    expect(
      index,
      isNonNegative,
      reason: 'The deck must exercise $word $person',
    );
    while (sub.read().currentIndex < index) {
      notifier.skipCurrentCard();
    }
  }

  Future<void> gradeCatalogAnswers(
    ProviderContainer session, {
    required String ruleId,
    required String targetLang,
    required Map<String, Map<String, bool>> cases,
    String sourceLang = 'fr',
    Map<String, String> persons = const {},
    List<QuizMode> modes = const [QuizMode.typing, QuizMode.voice],
  }) async {
    final sub = session.listen(_quiz, (_, _) {});
    final notifier = session.read(_quiz.notifier);
    var shown = 0;
    var correct = 0;
    for (final mode in modes) {
      for (final MapEntry(key: word, value: answers) in cases.entries) {
        final person = persons[word];
        for (final MapEntry(key: answer, value: accepted) in answers.entries) {
          await notifier.loadCards(
            QuizArgs(
              source: QuizSource.grammar,
              ruleId: ruleId,
              mode: mode,
              direction: QuizDirectionChoice.frToKo,
              cardLimit: 40,
              langA: sourceLang,
              langB: targetLang,
            ),
          );
          moveToExercise(sub, notifier, word, person: person);
          if (mode == QuizMode.voice) {
            notifier.submitVoiceAnswer('$answer.', isDrivingMode: true);
          } else {
            notifier.submitTextAnswer(answer);
          }
          expect(
            sub.read().answerState,
            accepted ? QuizAnswerState.correct : QuizAnswerState.incorrect,
            reason: '$mode, $word: $answer',
          );
          shown++;
          if (accepted) correct++;
        }
      }
    }
    final progress = await db.grammarProgressDao
        .watchByUser('u')
        .expand((rows) => rows)
        .firstWhere((row) => row.ruleId == ruleId && row.shown == shown)
        .timeout(const Duration(seconds: 2));
    expect(progress.correct, correct);
  }

  test(
    'KO to FR present cards grade the lesson forms from the catalog',
    () async {
      const ruleId = 'fr-present-er';
      final session = await masterCatalog('ko', 'fr');
      final sub = session.listen(_quiz, (_, _) {});
      final notifier = session.read(_quiz.notifier);
      addTearDown(initTestLocalization);
      for (final (locale, hint) in [
        ('fr', 'avec ou sans le sujet'),
        ('en', 'with or without the subject'),
        ('ko', '주어는 써도 되고 생략해도 됩니다'),
      ]) {
        Localization.load(
          Locale(locale),
          translations: Translations(localeCopies[locale]!),
          fallbackTranslations: Translations(localeCopies['fr']!),
        );
        await notifier.loadCards(
          const QuizArgs(
            source: QuizSource.grammar,
            ruleId: ruleId,
            mode: QuizMode.typing,
            direction: QuizDirectionChoice.frToKo,
            cardLimit: 3,
            langA: 'ko',
            langB: 'fr',
          ),
          promptLocale: locale,
        );
        expect(sub.read().cards, hasLength(3));
        for (final card in sub.read().cards) {
          expect(card.questionWord, contains(hint));
        }
      }
      await gradeCatalogAnswers(
        session,
        ruleId: ruleId,
        targetLang: 'fr',
        sourceLang: 'ko',
        persons: const {
          'travailler': 'p1sg',
          'acheter': 'p1sg',
          'se lever': 'p1sg',
        },
        modes: const [QuizMode.typing],
        cases: const {
          'travailler': {
            'travaille': true,
            'je travaille': true,
            'il travaille': false,
            'je travailles': false,
          },
          'acheter': {'achète': true, 'j’achète': true, 'je achète': false},
          'se lever': {
            'me lève': true,
            'je me lève': true,
            'je se lève': false,
          },
        },
      );
    },
  );

  test('real Korean negation grades lexical exceptions and antonyms', () async {
    final session = await masterCatalog('fr', 'ko');
    await gradeCatalogAnswers(
      session,
      ruleId: 'negation-an',
      targetLang: 'ko',
      cases: const {
        '좋아하다': {'안 좋아해요': true, '좋아 안 해요': false},
        '맛있다': {'맛없어요': true, '안 맛있어요': true},
        '공부하다': {'공부 안 해요': true, '안 공부해요': false},
      },
    );
  });

  // GRAM-09: catalog nouns ending in a vowel or a consonant take their own
  // topic particle in a real session.
  test('catalog nouns take the topic particle of their last sound', () async {
    final session = await masterCatalog('fr', 'ko');
    final sub = session.listen(_quiz, (_, _) {});
    addTearDown(sub.close);
    final notifier = session.read(_quiz.notifier);
    for (final (word, right, wrong) in [
      ('친구', '친구는', '친구은'),
      ('저', '저는', '저은'),
      ('사람', '사람은', '사람는'),
      ('선생님', '선생님은', '선생님는'),
      ('이름', '이름은', '이름는'),
    ]) {
      for (final (answer, verdict) in [
        (right, QuizAnswerState.correct),
        (wrong, QuizAnswerState.incorrect),
      ]) {
        await notifier.loadCards(
          const QuizArgs(
            source: QuizSource.grammar,
            ruleId: 'particule-theme-eun-neun',
            mode: QuizMode.typing,
            direction: QuizDirectionChoice.frToKo,
            cardLimit: 40,
          ),
        );
        final index = sub.read().cards.indexWhere(
          (card) => card.grammarAudioPrompt!.word.endsWith(' $word'),
        );
        expect(index, isNonNegative, reason: word);
        for (var i = 0; i < index; i++) {
          notifier.skipCurrentCard();
        }
        expect(sub.read().currentCard!.answerWords, [right]);
        notifier.submitTextAnswer(answer);
        expect(sub.read().answerState, verdict, reason: answer);
      }
    }
  });

  // GRAM-09: subject and object particles follow the last sound too, and the
  // humble 저 takes its own forms.
  test('catalog nouns take the subject and object particles', () async {
    final session = await masterCatalog('fr', 'ko');
    final sub = session.listen(_quiz, (_, _) {});
    addTearDown(sub.close);
    final notifier = session.read(_quiz.notifier);
    const forms = {
      '선생님': {'sujet': ('선생님이', '선생님가'), 'objet': ('선생님을', '선생님를')},
      '친구': {'sujet': ('친구가', '친구이'), 'objet': ('친구를', '친구을')},
      '밥': {'sujet': ('밥이', '밥가'), 'objet': ('밥을', '밥를')},
      '우유': {'sujet': ('우유가', '우유이'), 'objet': ('우유를', '우유을')},
      '저': {'sujet': ('제가', '저가'), 'objet': ('저를', '저을')},
    };
    // The drill shuffles its words and gives each one the subject or the
    // object, so drills are drawn again until every noun was asked both ways.
    final graded = <String>{};
    for (var draw = 0; draw < 60 && graded.length < 20; draw++) {
      await notifier.loadCards(
        const QuizArgs(
          source: QuizSource.grammar,
          ruleId: 'particules-sujet-objet-i-ga-eul-reul',
          mode: QuizMode.typing,
          direction: QuizDirectionChoice.frToKo,
          cardLimit: 40,
        ),
      );
      final cards = sub.read().cards;
      final index = cards.indexWhere((card) {
        final noun = forms.keys.where(
          (noun) => card.questionWord.contains('« $noun »'),
        );
        if (noun.isEmpty) return false;
        final role = card.questionWord.contains('de sujet') ? 'sujet' : 'objet';
        final (right, wrong) = forms[noun.single]![role]!;
        return !graded.contains(right) || !graded.contains(wrong);
      });
      if (index < 0) continue;
      for (var i = 0; i < index; i++) {
        notifier.skipCurrentCard();
      }
      final card = sub.read().currentCard!;
      final noun = forms.keys.singleWhere(
        (noun) => card.questionWord.contains('« $noun »'),
      );
      final role = card.questionWord.contains('de sujet') ? 'sujet' : 'objet';
      final (right, wrong) = forms[noun]![role]!;
      expect(card.answerWords, [right]);
      final answer = graded.contains(right) ? wrong : right;
      notifier.submitTextAnswer(answer);
      expect(
        sub.read().answerState,
        answer == right ? QuizAnswerState.correct : QuizAnswerState.incorrect,
        reason: answer,
      );
      graded.add(answer);
    }
    // Every right and wrong form of the five nouns was graded.
    expect(graded, {
      for (final byRole in forms.values)
        for (final (right, wrong) in byRole.values) ...[right, wrong],
    });
  });

  // GRAM-10: the Korean polite present on catalog verbs in a real session.
  test('catalog verbs take the Korean polite present', () async {
    final session = await masterCatalog('fr', 'ko');
    await gradeCatalogAnswers(
      session,
      ruleId: 'present-poli-ayo-eoyo',
      targetLang: 'ko',
      modes: const [QuizMode.typing],
      cases: const {
        '가다': {'가요': true, '가어요': false},
        '공부하다': {'공부해요': true, '공부하어요': false},
        '좋아하다': {'좋아해요': true, '좋아하요': false},
      },
    );
  });

  test(
    'a decomposed Korean catalog word still takes the batchim particle',
    () async {
      final session = await masterCatalog('fr', 'ko');
      final input = unorm.nfd('밥');
      final rice = db.wordVariantsTable;
      expect(
        await (db.update(
              rice,
            )..where((row) => row.langCode.equals('ko') & row.word.equals('밥')))
            .write(WordVariantsTableCompanion(word: Value(input))),
        greaterThan(0),
      );
      final sub = session.listen(_quiz, (_, _) {});
      addTearDown(sub.close);
      final notifier = session.read(_quiz.notifier);
      for (final (mode, expectedVerdict) in [
        (QuizMode.typing, QuizAnswerState.correct),
        (QuizMode.voice, QuizAnswerState.incorrect),
        (QuizMode.voice, QuizAnswerState.correct),
      ]) {
        await notifier.loadCards(
          QuizArgs(
            source: QuizSource.grammar,
            ruleId: 'particules-sujet-objet-i-ga-eul-reul',
            mode: mode,
            direction: QuizDirectionChoice.frToKo,
            cardLimit: 40,
          ),
        );
        final state = sub.read();
        final index = state.cards.indexWhere(
          (card) => card.grammarAudioPrompt!.word.endsWith(' $input'),
        );
        expect(index, isNonNegative);
        for (var i = 0; i < index; i++) {
          notifier.skipCurrentCard();
        }
        final exercise = sub.read().currentCard!;
        final subject = exercise.progress.variantId.endsWith('|subject');
        final (correct, wrong) = subject ? ('밥이', '밥가') : ('밥을', '밥를');
        expect(exercise.answerWords, [correct]);
        if (mode == QuizMode.typing) {
          notifier.submitTextAnswer(correct);
        } else {
          final spoken = expectedVerdict == QuizAnswerState.correct
              ? unorm.nfd(correct)
              : wrong;
          notifier.submitVoiceAnswer('$spoken.', isDrivingMode: true);
        }
        expect(sub.read().answerState, expectedVerdict);
      }
    },
  );

  for (final (target, rule, prompt, lemma, answers) in [
    (
      'ko',
      'negation-an',
      'negate_ko_short_polite',
      '가다',
      {'안 가요': true, '가지 않아요': false, '안 가': false},
    ),
    (
      'es',
      'es-negation-no',
      'negate_first_person_no_subject',
      'trabajar',
      {'no trabajo': true, 'no trabaja': false, 'yo no trabajo': false},
    ),
    (
      'it',
      'it-negation-non',
      'negate_first_person_no_subject',
      'alzarsi',
      {
        'non mi alzo': true,
        'non ti alzi': false,
        'io non mi alzo': false,
        'non alzo': false,
      },
    ),
    (
      'de',
      'de-negation-nicht',
      'negate_first_person_no_subject',
      'aufstehen',
      {
        'stehe nicht auf': true,
        'stehst nicht auf': false,
        'ich stehe nicht auf': false,
        'stehe auf nicht': false,
      },
    ),
    (
      'fr',
      'fr-negation-ne-pas',
      'negate_fr_first_person',
      'travailler',
      {
        'ne travaille pas': true,
        'je ne travaille pas': true,
        'tu ne travailles pas': false,
        'je travaille pas': false,
      },
    ),
    (
      'en',
      'en-negation-dont',
      'negate_en_first_person',
      'to work',
      {
        "don't work": true,
        'I do not work': true,
        "he doesn't work": false,
        "don't works": false,
      },
    ),
  ]) {
    test(
      '$target catalog negation gives its expected form in each quiz locale',
      () async {
        final source = target == 'fr' ? 'ko' : 'fr';
        final session = await masterCatalog(source, target);
        final sub = session.listen(_quiz, (_, _) {});
        addTearDown(sub.close);
        addTearDown(initTestLocalization);
        final notifier = session.read(_quiz.notifier);
        for (final locale in ['fr', 'en', 'ko']) {
          final strings = localeCopies[locale]!;
          Localization.load(
            Locale(locale),
            translations: Translations(strings),
            fallbackTranslations: Translations(localeCopies['fr']!),
          );
          await notifier.loadCards(
            QuizArgs(
              source: QuizSource.grammar,
              ruleId: rule,
              mode: QuizMode.handsFree,
              direction: QuizDirectionChoice.frToKo,
              cardLimit: 40,
              langA: source,
              langB: target,
            ),
            promptLocale: locale,
          );
          final template = strings['grammar.drill.$prompt'] as String;
          expect(template, isNot(strings['grammar.drill.negate']));
          final card = sub.read().cards.firstWhere(
            (card) => card.grammarAudioPrompt?.word == lemma,
          );
          expect(card.questionWord, template.replaceAll('{word}', lemma));
          expect(card.grammarAudioPrompt, (
            instruction: template.replaceAll(
              '{word}',
              strings['grammar.drill.spoken_word'] as String,
            ),
            locale: locale,
            word: lemma,
          ));
          if (target == 'fr') {
            for (final instruction in [
              card.questionWord,
              card.grammarAudioPrompt!.instruction,
            ]) {
              expect(instruction, matches(RegExp(r'\bne\b')));
              expect(instruction, contains('n’'));
              expect(instruction, matches(RegExp(r'\bpas\b')));
              expect(
                instruction,
                contains(switch (locale) {
                  'fr' => 'même à l’oral',
                  'ko' => '말할 때도',
                  _ => 'even when speaking',
                }),
              );
            }
          }
        }
        await gradeCatalogAnswers(
          session,
          ruleId: rule,
          sourceLang: source,
          targetLang: target,
          cases: {lemma: answers},
        );
      },
    );
  }

  test(
    'real Korean particle cards show and speak each selected form',
    () async {
      final session = await masterCatalog('fr', 'ko');
      final sub = session.listen(_quiz, (_, _) {});
      final notifier = session.read(_quiz.notifier);
      addTearDown(initTestLocalization);
      for (final locale in ['fr', 'en', 'ko']) {
        Localization.load(
          Locale(locale),
          translations: Translations(localeCopies[locale]!),
          fallbackTranslations: Translations(localeCopies['fr']!),
        );
        for (final ruleId in [
          'particule-theme-eun-neun',
          'particules-sujet-objet-i-ga-eul-reul',
          'particules-lieu-e-eseo',
        ]) {
          await notifier.loadCards(
            QuizArgs(
              source: QuizSource.grammar,
              ruleId: ruleId,
              mode: QuizMode.handsFree,
              direction: QuizDirectionChoice.frToKo,
              cardLimit: 6,
            ),
            promptLocale: locale,
          );
          final cards = sub.read().cards;
          expect(cards, hasLength(6));
          expect(
            cards
                .map((card) => card.progress.variantId.split('|').last)
                .toSet(),
            switch (ruleId) {
              'particule-theme-eun-neun' => {''},
              'particules-sujet-objet-i-ga-eul-reul' => {'subject', 'object'},
              _ => {'destination_or_time', 'action_location'},
            },
          );
          for (final card in cards) {
            final variant = card.progress.variantId.split('|').last;
            final spoken = card.grammarAudioPrompt!;
            expect(card.direction.answerLang, 'ko');
            expect(spoken.locale, locale);
            if (variant.isNotEmpty) {
              final hint = 'grammar.hint.$variant'.tr();
              expect(card.questionWord, contains(hint));
              expect(spoken.instruction, contains(hint));
            }
            final forms = switch (variant) {
              'subject' => '이/가',
              'object' => '을/를',
              '' => '은/는',
              _ => null,
            };
            if (forms != null) {
              expect(card.questionWord, contains(forms));
              final prefix = '${forms.split('/').join('. ')}. ';
              expect(spoken.word, startsWith(prefix));
              expect(
                card.questionWord,
                contains(spoken.word.substring(prefix.length)),
              );
            } else {
              expect(spoken.word, isNot(contains('. ')));
              expect(card.questionWord, contains(spoken.word));
            }
          }
        }
      }
    },
  );

  test('English catalog drills admit authored forms of to be busy', () async {
    final session = await masterCatalog('fr', 'en');
    final sub = session.listen(_quiz, (_, _) {});
    final notifier = session.read(_quiz.notifier);
    final statuses = await session.read(ruleStatusesProvider('en').future);
    final module = (await session.read(grammarModuleProvider('en').future))!;
    final generator = GrammarDrillGenerator(module);

    for (final ruleId in ['en-present-3sg-s', 'en-negation-dont']) {
      final status = statuses.singleWhere((status) => status.rule.id == ruleId);
      final rule = status.rule;
      expect(status.availability, RuleAvailability.unlocked);
      expect(status.enoughWords, isTrue);
      final pool = await session.read(
        ruleDrillWordsProvider((ruleId: ruleId, targetLang: 'en')).future,
      );
      final busy = pool.singleWhere((word) => word.word == 'to be busy');
      expect(busy.category, 'adjectif');
      final verbs = pool.where((word) => word.category == 'verbe');
      expect(generator.canGenerate(rule, [...verbs.take(4), busy]), isFalse);
      expect(generator.canGenerate(rule, verbs.take(5).toList()), isTrue);
    }

    await notifier.loadCards(
      const QuizArgs(
        source: QuizSource.grammar,
        ruleId: 'en-present-3sg-s',
        mode: QuizMode.typing,
        direction: QuizDirectionChoice.frToKo,
        cardLimit: 40,
        langB: 'en',
      ),
    );
    final busy = sub.read().cards.firstWhere(
      (card) => card.grammarAudioPrompt?.word == 'to be busy',
    );
    expect(
      busy.answerWords.first,
      busy.progress.variantId.endsWith('p1sg') ? 'am busy' : 'is busy',
    );

    await gradeCatalogAnswers(
      session,
      ruleId: 'en-present-3sg-s',
      targetLang: 'en',
      persons: const {
        'to work': 'p1sg',
        'to study': 'p3sg',
        'to be busy': 'p1sg',
      },
      cases: const {
        'to work': {'work': true, 'I work': true, 'he work': false},
        'to study': {
          'studies': true,
          'she studies': true,
          'I studies': false,
          'she study': false,
        },
        'to be busy': {'I am busy': true, 'I is busy': false},
      },
    );

    await gradeCatalogAnswers(
      session,
      ruleId: 'en-negation-dont',
      targetLang: 'en',
      cases: const {
        'to be busy': {
          'am not busy': true,
          'I am not busy': true,
          'I’m not busy': true,
          'I don’t be busy': false,
        },
      },
    );
  });

  test('Italian catalog present grades studi for studiare in p2sg', () async {
    final session = await masterCatalog('fr', 'it');
    await gradeCatalogAnswers(
      session,
      ruleId: 'it-present-indicative',
      targetLang: 'it',
      persons: const {'studiare': 'p2sg'},
      cases: const {
        'studiare': {'studi': true, 'studii': false, 'studia': false},
      },
    );
  });

  test(
    'German catalog present grades the taught subject and verb order',
    () async {
      final session = await masterCatalog('fr', 'de');
      await gradeCatalogAnswers(
        session,
        ruleId: 'de-present-regular',
        targetLang: 'de',
        persons: const {
          'aufstehen': 'p1sg',
          'arbeiten': 'p2sg',
          'gehen': 'p3sg',
        },
        cases: const {
          'aufstehen': {
            'stehe auf': true,
            'ich stehe auf': true,
            'ich aufstehe': false,
          },
          'arbeiten': {
            'du arbeitest': true,
            'du arbeitet': false,
            'ich arbeitest': false,
          },
          'gehen': {
            'er geht': true,
            'sie geht': true,
            'es geht': true,
            'du geht': false,
          },
        },
      );
    },
  );

  test(
    'loadCards generates localized drill cards from mastered words',
    () async {
      final sub = container.listen(_quiz, (_, _) {});
      await container.read(_quiz.notifier).loadCards(args());

      final state = sub.read();
      expect(state.cards, hasLength(3));
      for (final card in state.cards) {
        expect(card.questionWord, contains('particule')); // localized FR prompt
        expect(card.answerWords.first, anyOf(endsWith('은'), endsWith('는')));
      }
    },
  );

  test('a rejected grammar snapshot settles the loading state', () async {
    final session = makeContainer(
      useCatalog: true,
      overrides: [
        grammarQuizPreparationProvider.overrideWithValue(
          (_, _, _) async => throw StateError('Could not read grammar words'),
        ),
      ],
    );
    final sub = session.listen(_quiz, (_, _) {});
    await session.read(_quiz.notifier).loadCards(args());

    expect(sub.read().isLoading, isFalse);
    expect(sub.read().isEmpty, isFalse);
    expect(sub.read().cards, isEmpty);
    expect(sub.read().errorMessage, 'quiz.load_failed'.tr());
  });

  for (final ruleId in ['fr-plural-s', 'fr-present-er']) {
    test(
      'direct spoken entry cannot grade ambiguous French spelling in $ruleId',
      () async {
        final sub = container.listen(_quiz, (_, _) {});
        final notifier = container.read(_quiz.notifier);
        for (final mode in [QuizMode.voice, QuizMode.handsFree]) {
          await notifier.loadCards(
            QuizArgs(
              source: QuizSource.grammar,
              ruleId: ruleId,
              mode: mode,
              direction: QuizDirectionChoice.frToKo,
              cardLimit: 3,
              langA: 'ko',
              langB: 'fr',
            ),
          );
          expect(sub.read().cards, isEmpty);
          expect(sub.read().errorMessage, 'grammar.written_only'.tr());
          notifier.submitVoiceAnswer('pommes', isDrivingMode: true);
          expect(sub.read().answerState, QuizAnswerState.idle);
        }
        expect(await db.grammarProgressDao.get('u', ruleId), isNull);
      },
    );
  }

  for (final (answer, accepted) in [
    ('travaille', false),
    ('travailles', true),
    ('tu travailles', true),
    ('tu travaille', false),
    ('il travailles', false),
  ]) {
    test(
      'French present evaluates the written second-person ending in $answer',
      () async {
        const ruleId = 'fr-present-er';
        final sub = container.listen(_quiz, (_, _) {});
        final notifier = container.read(_quiz.notifier);
        await notifier.loadCards(
          const QuizArgs(
            source: QuizSource.grammar,
            ruleId: ruleId,
            mode: QuizMode.typing,
            direction: QuizDirectionChoice.frToKo,
            cardLimit: 45,
            langA: 'ko',
            langB: 'fr',
          ),
        );
        moveToExercise(sub, notifier, 'travailler', person: 'p1sg');
        expect(sub.read().currentCard!.answerWords.first, 'travaille');
        notifier.submitTextAnswer('travaille');
        expect(sub.read().answerState, QuizAnswerState.correct);
        notifier.advance();
        moveToExercise(sub, notifier, 'travailler', person: 'p2sg');
        expect(sub.read().currentCard!.answerWords.first, 'travailles');
        notifier.submitTextAnswer(answer);
        expect(
          sub.read().answerState,
          accepted ? QuizAnswerState.correct : QuizAnswerState.incorrect,
        );
        notifier.advance();
        moveToExercise(sub, notifier, 'travailler', person: 'p3sg');
        expect(sub.read().currentCard!.answerWords, [
          'travaille',
          'il travaille',
          'elle travaille',
        ]);
        notifier.submitTextAnswer('elle travaille');
        expect(sub.read().answerState, QuizAnswerState.correct);
        final progress = await db.grammarProgressDao
            .watchByUser('u')
            .expand((rows) => rows)
            .firstWhere((row) => row.ruleId == ruleId && row.shown == 3)
            .timeout(const Duration(seconds: 2));
        expect(progress.correct, accepted ? 3 : 2);
      },
    );
  }

  test('the French plural drill requires the written s', () async {
    final sub = container.listen(_quiz, (_, _) {});
    final notifier = container.read(_quiz.notifier);
    await notifier.loadCards(
      const QuizArgs(
        source: QuizSource.grammar,
        ruleId: 'fr-plural-s',
        mode: QuizMode.typing,
        direction: QuizDirectionChoice.frToKo,
        cardLimit: 10,
        langA: 'ko',
        langB: 'fr',
      ),
    );
    moveToExercise(sub, notifier, 'pomme');
    expect(sub.read().currentCard!.answerWords, ['pommes']);
    notifier.submitTextAnswer('pomme');
    expect(sub.read().answerState, QuizAnswerState.incorrect);
    Future<GrammarProgressTableData> afterAnswers(int shown) => db
        .grammarProgressDao
        .watchByUser('u')
        .expand((rows) => rows)
        .firstWhere((row) => row.ruleId == 'fr-plural-s' && row.shown == shown)
        .timeout(const Duration(seconds: 2));
    expect((await afterAnswers(1)).correct, 0);
    notifier.advance();
    moveToExercise(sub, notifier, 'pomme');
    notifier.submitTextAnswer('pommes');
    expect(sub.read().answerState, QuizAnswerState.correct);
    expect((await afterAnswers(2)).correct, 1);
  });

  for (final locale in ['fr', 'ko']) {
    test(
      'French catalog water keeps the generic plural instruction in $locale',
      () async {
        final copy = Translations(localeCopies[locale]!);
        Localization.load(
          Locale(locale),
          translations: copy,
          fallbackTranslations: copy,
        );
        addTearDown(initTestLocalization);
        final session = await masterCatalog('ko', 'fr');
        final sub = session.listen(_quiz, (_, _) {});
        final notifier = session.read(_quiz.notifier);
        await notifier.loadCards(
          const QuizArgs(
            source: QuizSource.grammar,
            ruleId: 'fr-plural-s',
            mode: QuizMode.typing,
            direction: QuizDirectionChoice.frToKo,
            cardLimit: 40,
            langA: 'ko',
            langB: 'fr',
          ),
          promptLocale: locale,
        );
        moveToExercise(sub, notifier, catalogFrenchWater.word);
        final card = sub.read().currentCard!;
        expect(
          card.questionWord,
          (localeCopies[locale]!['grammar.drill.plural'] as String).replaceAll(
            '{word}',
            catalogFrenchWater.word,
          ),
        );
        expect(card.answerWords, ['eaux']);
        notifier.submitTextAnswer('eaux');
        expect(sub.read().answerState, QuizAnswerState.correct);
        final progress = await db.grammarProgressDao
            .watchByUser('u')
            .expand((rows) => rows)
            .firstWhere((row) => row.ruleId == 'fr-plural-s' && row.shown == 1)
            .timeout(const Duration(seconds: 2));
        expect(progress.correct, 1);
      },
    );
  }

  for (final voice in [false, true]) {
    test(
      'English plural accepts catalog kimchi and distinguishes water and coffees, voice=$voice',
      () async {
        final sub = container.listen(_quiz, (_, _) {});
        final notifier = container.read(_quiz.notifier);
        await notifier.loadCards(
          QuizArgs(
            source: QuizSource.grammar,
            ruleId: 'en-plural-s-es',
            mode: voice ? QuizMode.voice : QuizMode.typing,
            direction: QuizDirectionChoice.frToKo,
            cardLimit: 10,
            langA: 'fr',
            langB: 'en',
          ),
          promptLocale: 'fr',
        );
        var rejectedWaterPlural = false;
        var acceptedWater = false;
        var acceptedCoffees = false;
        var acceptedKimchi = false;
        while (!sub.read().isComplete) {
          final card = sub.read().currentCard!;
          expect(card.questionWord, contains('indénombrable inchangé'));
          final expected = card.answerWords.single;
          if (card.questionWord.endsWith(catalogKimchi.word)) {
            expect(expected, catalogKimchi.word);
            expect(card.answerWords, isNot(contains('kimchis')));
            acceptedKimchi = true;
          }
          final reject = expected == 'water' && !rejectedWaterPlural;
          final answer = reject ? 'waters' : expected;
          if (voice) {
            notifier.submitVoiceAnswer(answer);
          } else {
            notifier.submitTextAnswer(answer);
          }
          expect(
            sub.read().answerState,
            reject ? QuizAnswerState.incorrect : QuizAnswerState.correct,
          );
          if (reject) rejectedWaterPlural = true;
          if (!reject && expected == 'water') acceptedWater = true;
          if (expected == 'coffees') acceptedCoffees = true;
          notifier.advance();
        }
        expect(
          rejectedWaterPlural &&
              acceptedWater &&
              acceptedCoffees &&
              acceptedKimchi,
          isTrue,
        );
        final progress = await db.grammarProgressDao
            .watchByUser('u')
            .expand((rows) => rows)
            .firstWhere(
              (row) => row.ruleId == 'en-plural-s-es' && row.shown == 10,
            )
            .timeout(const Duration(seconds: 2));
        expect(progress.correct, 9);
      },
    );
  }

  test(
    'direct account replacement leaves a stale grammar drill ungraded',
    () async {
      AppUser user(String id) => AppUser(
        id: id,
        email: '$id@example.com',
        username: id,
        createdAt: DateTime(2026),
      );
      final accounts = StateProvider<AppUser?>((_) => user('u'));
      final session = makeContainer(account: accounts);
      final sub = session.listen(_quiz, (_, _) {});
      final quiz = session.read(_quiz.notifier);
      await quiz.loadCards(args());
      final oldAnswer = sub.read().currentCard!.answerWords.first;
      session.read(accounts.notifier).state = user('b');
      quiz.submitTextAnswer(oldAnswer);
      quiz.submitVoiceAnswer(oldAnswer, isDrivingMode: true);

      expect(sub.read().cards, isEmpty);
      expect(sub.read().errorMessage, 'quiz.account_changed'.tr());
      for (final id in ['u', 'b']) {
        expect(
          await db.grammarProgressDao.get(id, 'particule-theme-eun-neun'),
          isNull,
        );
        expect(await db.reviewEventDao.getByUser(id), isEmpty);
      }
    },
  );

  test('French negation accepts the full first-person answer', () async {
    const ruleId = 'fr-negation-ne-pas';
    final sub = container.listen(_quiz, (_, _) {});
    final notifier = container.read(_quiz.notifier);
    await notifier.loadCards(
      const QuizArgs(
        source: QuizSource.grammar,
        ruleId: ruleId,
        mode: QuizMode.typing,
        direction: QuizDirectionChoice.frToKo,
        cardLimit: 10,
        langA: 'ko',
        langB: 'fr',
      ),
      promptLocale: 'fr',
    );
    moveToExercise(sub, notifier, 'travailler');
    final card = sub.read().currentCard!;
    expect(card.questionWord, contains('première personne du singulier'));
    expect(card.questionWord, contains('avec ou sans « je »'));
    expect(card.answerWords, ['ne travaille pas', 'je ne travaille pas']);

    notifier.submitTextAnswer('je travaille pas');
    expect(sub.read().answerState, QuizAnswerState.incorrect);
    notifier.advance();
    moveToExercise(sub, notifier, 'travailler');
    notifier.submitTextAnswer('je ne travaille pas');
    expect(sub.read().answerState, QuizAnswerState.correct);
    final progress = await db.grammarProgressDao
        .watchByUser('u')
        .expand((rows) => rows)
        .firstWhere((row) => row.ruleId == ruleId && row.shown == 2)
        .timeout(const Duration(seconds: 2));
    expect(progress.correct, 1);
  });

  for (final voice in [false, true]) {
    for (final answer in [
      "don't work",
      'do not work',
      "I don't work",
      'I do not work',
    ]) {
      test(
        'English negation accepts $answer by ${voice ? 'voice' : 'typing'}',
        () async {
          const ruleId = 'en-negation-dont';
          final sub = container.listen(_quiz, (_, _) {});
          final notifier = container.read(_quiz.notifier);
          await notifier.loadCards(
            QuizArgs(
              source: QuizSource.grammar,
              ruleId: ruleId,
              mode: voice ? QuizMode.voice : QuizMode.typing,
              direction: QuizDirectionChoice.frToKo,
              cardLimit: 5,
              langA: 'fr',
              langB: 'en',
            ),
            promptLocale: 'fr',
          );
          moveToExercise(sub, notifier, 'to work');
          expect(sub.read().currentCard!.answerWords, contains(answer));
          if (voice) {
            notifier.submitVoiceAnswer(answer);
          } else {
            notifier.submitTextAnswer(answer);
          }
          expect(sub.read().answerState, QuizAnswerState.correct);
          final progress = await db.grammarProgressDao
              .watchByUser('u')
              .expand((rows) => rows)
              .firstWhere((row) => row.ruleId == ruleId && row.shown == 1)
              .timeout(const Duration(seconds: 2));
          expect(progress.correct, 1);
          expect(await db.progressDao.getUnsyncedProgress(), isEmpty);
        },
      );
    }
  }

  test('a correct typed answer records rule progress — never FSRS', () async {
    final sub = container.listen(_quiz, (_, _) {});
    final notifier = container.read(_quiz.notifier);
    await notifier.loadCards(args());

    final card = sub.read().currentCard!;
    notifier.submitTextAnswer(card.answerWords.first);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final progress = await db.grammarProgressDao.get(
      'u',
      'particule-theme-eun-neun',
    );
    expect(progress!.shown, 1);
    expect(progress.correct, 1);
    expect(progress.masteredAt, isNull);
    // FSRS untouched:
    expect(await db.progressDao.getUnsyncedProgress(), isEmpty);
  });

  test(
    'quiz answers queue offline and the shell drains them once on reconnect',
    () async {
      final connectivity = StreamController<List<ConnectivityResult>>();
      addTearDown(connectivity.close);
      final push = _CountingPushSync();
      final session = makeContainer(
        overrides: [
          connectivityStreamProvider.overrideWith((ref) => connectivity.stream),
          pushSyncProvider.overrideWithValue(push),
        ],
      );
      session.read(pushOnReconnectProvider);
      connectivity.add([ConnectivityResult.none]);
      await session.read(connectivityStreamProvider.future);

      final quiz = session.listen(_quiz, (_, _) {});
      final notifier = session.read(_quiz.notifier);
      await notifier.loadCards(args(cardLimit: 3));
      while (!quiz.read().isComplete) {
        notifier.submitTextAnswer(quiz.read().currentCard!.answerWords.first);
        notifier.advance();
      }
      expect(await db.reviewEventDao.getUnsynced(userId: 'u'), hasLength(3));
      final studyDays = await db
          .select(db.quizStudyDaysTable)
          .watch()
          .firstWhere((rows) => rows.isNotEmpty)
          .timeout(const Duration(seconds: 2));
      expect(studyDays.single.userId, 'u');
      final history = (await db.quizSessionDao.getSessionsByUser('u')).single;
      expect(history.cardCount, 3);
      expect(history.listId, isNull);
      const debounce = Duration(milliseconds: 350);
      await Future<void>.delayed(debounce);
      expect(push.drains, 0);

      connectivity.add([ConnectivityResult.wifi]);
      await push.firstDrain.future.timeout(const Duration(seconds: 2));
      await Future<void>.delayed(debounce);
      expect(push.drains, 1);
    },
  );

  test('a wrong answer counts shown but not correct', () async {
    final sub = container.listen(_quiz, (_, _) {});
    final notifier = container.read(_quiz.notifier);
    await notifier.loadCards(args());
    expect(sub.read().cards, isNotEmpty);

    notifier.submitTextAnswer('완전히 틀린 답');
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final progress = await db.grammarProgressDao.get(
      'u',
      'particule-theme-eun-neun',
    );
    expect(progress!.shown, 1);
    expect(progress.correct, 0);
  });

  for (final mode in [QuizMode.typing, QuizMode.voice]) {
    test('KO→FR ${mode.name} grading requires the elided article', () async {
      const articleRule = 'fr-articles-le-la';
      final sub = container.listen(_quiz, (_, _) {});
      final notifier = container.read(_quiz.notifier);
      await notifier.loadCards(
        QuizArgs(
          source: QuizSource.grammar,
          ruleId: articleRule,
          mode: mode,
          direction: QuizDirectionChoice.frToKo,
          cardLimit: 10,
          langA: 'ko',
          langB: 'fr',
        ),
      );
      moveToExercise(sub, notifier, 'eau');
      expect(sub.read().currentCard!.answerWords, ["l'eau"]);

      void submit(String answer) {
        if (mode == QuizMode.voice) {
          notifier.submitVoiceAnswer(answer, isDrivingMode: true);
        } else {
          notifier.submitTextAnswer(answer);
        }
      }

      Future<GrammarProgressTableData> afterAnswers(int shown) => db
          .grammarProgressDao
          .watchByUser('u')
          .expand((rows) => rows)
          .firstWhere((row) => row.ruleId == articleRule && row.shown == shown)
          .timeout(const Duration(seconds: 2));

      submit('eau');
      expect(sub.read().answerState, QuizAnswerState.incorrect);
      expect((await afterAnswers(1)).correct, 0);
      notifier.advance();
      moveToExercise(sub, notifier, 'eau');
      submit(mode == QuizMode.voice ? 'L’eau.' : 'l’eau');
      expect(sub.read().answerState, QuizAnswerState.correct);
      expect((await afterAnswers(2)).correct, 1);
    });
  }

  test(
    'a voice answer grades, stops listening, and records grammar progress',
    () async {
      final sub = container.listen(_quiz, (_, _) {});
      final notifier = container.read(_quiz.notifier);
      await notifier.loadCards(args());
      final card = sub.read().currentCard!;

      notifier.setListening(true);
      notifier.submitVoiceAnswer(card.answerWords.first);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(sub.read().answerState, QuizAnswerState.correct);
      expect(sub.read().isListening, isFalse);
      expect(sub.read().userAnswer, card.answerWords.first);
      expect(
        (await db.grammarProgressDao.get(
          'u',
          'particule-theme-eun-neun',
        ))!.correct,
        1,
      );
    },
  );

  test(
    'a hands-free correct answer advances only after its audio window',
    () async {
      final sub = container.listen(_quiz, (_, _) {});
      final notifier = container.read(_quiz.notifier);
      await notifier.loadCards(args(cardLimit: 2));
      final answer = sub.read().currentCard!.answerWords.first;

      notifier.submitVoiceAnswer(answer, isDrivingMode: true);
      expect(sub.read().currentIndex, 0);

      await Future<void>.delayed(const Duration(milliseconds: 950));
      expect(sub.read().currentIndex, 1);
      expect(sub.read().answerState, QuizAnswerState.idle);
    },
  );

  test('cartes NEVER records grammar progress (practice only)', () async {
    final sub = container.listen(_quiz, (_, _) {});
    final notifier = container.read(_quiz.notifier);
    await notifier.loadCards(args(mode: QuizMode.flashcard));
    expect(sub.read().cards, isNotEmpty);

    notifier.flipCard();
    notifier.gradeFlashcard(FsrsRating.good);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(
      await db.grammarProgressDao.get('u', 'particule-theme-eun-neun'),
      isNull,
    );
  });

  test(
    'backgrounding feedback holds the graded card until one foreground advance',
    () async {
      final sub = container.listen(_quiz, (_, _) {});
      final notifier = container.read(_quiz.notifier);
      await notifier.loadCards(args(cardLimit: 3));
      notifier.submitVoiceAnswer(
        sub.read().currentCard!.answerWords.first,
        isDrivingMode: true,
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
      notifier.setForeground(false);
      await Future<void>.delayed(const Duration(milliseconds: 1000));
      expect(sub.read().currentIndex, 0);
      expect(sub.read().answerState, QuizAnswerState.correct);
      notifier.setForeground(true);
      await Future<void>.delayed(const Duration(milliseconds: 1000));
      expect(sub.read().currentIndex, 1);
      expect(
        (await db.grammarProgressDao.get(
          'u',
          'particule-theme-eun-neun',
        ))!.shown,
        1,
      );
    },
  );

  for (final (ruleId, count, variantCount) in [
    ('particule-theme-eun-neun', 2, 1),
    ('particules-sujet-objet-i-ga-eul-reul', 3, 2),
  ]) {
    test(
      'skipped $ruleId exercises each replay once without grading',
      () async {
        final session = await masterCatalog('fr', 'ko');
        final sub = session.listen(_quiz, (_, _) {});
        final notifier = session.read(_quiz.notifier);
        final originalProgress = await db.progressDao.getUnsyncedProgress();
        await notifier.loadCards(
          QuizArgs(
            source: QuizSource.grammar,
            ruleId: ruleId,
            mode: QuizMode.handsFree,
            direction: QuizDirectionChoice.frToKo,
            cardLimit: count,
          ),
        );

        final original = sub.read().cards;
        expect(
          original.map((card) => card.questionWord).toSet(),
          hasLength(count),
        );
        expect(
          original.map((card) => card.progress.variantId).toSet(),
          hasLength(variantCount),
        );
        for (final card in original) {
          expect(sub.read().currentCard, same(card));
          notifier.skipCurrentCard();
        }
        expect(sub.read().total, count * 2);
        expect(sub.read().displayTotal, count);
        expect(sub.read().inReviewTail, isTrue);
        for (final card in original) {
          final replay = sub.read().currentCard!;
          expect(replay.isRequeue, isTrue);
          expect(replay.grammarCardIndex, card.grammarCardIndex);
          expect(replay.progress.variantId, card.progress.variantId);
          expect(replay.questionWord, card.questionWord);
          expect(replay.grammarAudioPrompt, card.grammarAudioPrompt);
          expect(replay.answerWords, card.answerWords);
          notifier.skipCurrentCard();
          expect(sub.read().total, count * 2);
          expect(sub.read().answerState, QuizAnswerState.idle);
        }
        expect(sub.read().isComplete, isTrue);
        expect(sub.read().correctCount, 0);
        final history = await db
            .select(db.quizSessionsTable)
            .watch()
            .firstWhere((rows) => rows.isNotEmpty)
            .timeout(const Duration(seconds: 2));
        expect(history.single.cardCount, count);
        expect(history.single.correctCount, 0);
        expect(await db.grammarProgressDao.get('u', ruleId), isNull);
        expect(await db.reviewEventDao.getByUser('u'), isEmpty);
        expect(
          await db.progressDao.getUnsyncedProgress(),
          unorderedEquals(originalProgress),
        );
      },
    );
  }

  test('the mastery target sets masteredAt exactly once', () async {
    for (var i = 0; i < kRuleMasteryTarget; i++) {
      await db.grammarProgressDao.recordAnswer(
        userId: 'u',
        ruleId: 'r',
        correct: true,
        masteredWhenCorrectReaches: kRuleMasteryTarget,
      );
    }
    final atTarget = await db.grammarProgressDao.get('u', 'r');
    expect(atTarget!.masteredAt, isNotNull);

    final firstMasteredAt = atTarget.masteredAt;
    await db.grammarProgressDao.recordAnswer(
      userId: 'u',
      ruleId: 'r',
      correct: true,
      masteredWhenCorrectReaches: kRuleMasteryTarget,
    );
    expect(
      (await db.grammarProgressDao.get('u', 'r'))!.masteredAt,
      firstMasteredAt,
    );
  });

  test(
    'concurrent correct and wrong answers both count and unlock mastery',
    () async {
      final dao = db.grammarProgressDao;
      Future<GrammarProgressTableData> answer(bool correct) => dao.recordAnswer(
        userId: 'u',
        ruleId: 'concurrent-rule',
        correct: correct,
        masteredWhenCorrectReaches: kRuleMasteryTarget,
      );

      final first = await Future.wait([answer(false), answer(true)]);
      expect(first.map((row) => row.shown), unorderedEquals([1, 2]));
      final firstRow = (await dao.get('u', 'concurrent-rule'))!;
      expect(firstRow.shown, 2);
      expect(firstRow.correct, 1);

      for (
        var correctCount = 1;
        correctCount < kRuleMasteryTarget - 1;
        correctCount++
      ) {
        await answer(true);
      }
      final before = (await dao.get('u', 'concurrent-rule'))!;
      expect(before.masteredAt, isNull);
      final next = await Future.wait([answer(false), answer(true)]);
      expect(
        next.map((row) => row.shown),
        unorderedEquals([before.shown + 1, before.shown + 2]),
      );
      final after = (await dao.get('u', 'concurrent-rule'))!;
      expect(after.correct, kRuleMasteryTarget);
      expect(after.shown, before.shown + 2);
      expect(after.masteredAt, isNotNull);
    },
  );

  for (final unlock in [false, true]) {
    test('the test tools grammar unlock (unlock=$unlock) opens a rule whose '
        'starter lists are not known yet', () async {
      final session = makeContainer(
        useCatalog: true,
        overrides: [
          devGrammarUnlockProvider.overrideWith(
            () => _FixedGrammarUnlock(unlock),
          ),
        ],
      );
      await session.read(starterSeederProvider).ensureSeededForPair('fr', 'ko');
      final statuses = ruleStatusesProvider('ko');
      final lesson = session.listen(statuses, (_, _) {});
      addTearDown(lesson.close);
      final status = (await session.read(
        statuses.future,
      )).singleWhere((s) => s.rule.id == 'particule-theme-eun-neun');
      expect(
        status.availability,
        unlock ? RuleAvailability.unlocked : RuleAvailability.locked,
      );
      expect(status.missingLists, unlock ? isEmpty : isNotEmpty);

      final quiz = session.listen(_quiz, (_, _) {});
      addTearDown(quiz.close);
      await session.read(_quiz.notifier).loadCards(args());
      expect(quiz.read().isGrammarBlocked, !unlock);
      // Drills still draw on known words only: with no known word the
      // unlocked quiz has no cards, hence lot 2 (mark a list as known).
      expect(quiz.read().cards, isEmpty);
    });
  }
}
