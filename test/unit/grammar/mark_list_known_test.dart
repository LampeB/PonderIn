import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vocab_kr/core/errors/app_exception.dart';
import 'package:vocab_kr/core/errors/failure.dart';
import 'package:vocab_kr/data/datasources/local/app_database.dart';
import 'package:vocab_kr/domain/entities/vocabulary_list.dart';
import 'package:vocab_kr/domain/repositories/progress_repository.dart';
import 'package:vocab_kr/services/test_tools/mark_list_known.dart';
import 'package:vocab_kr/services/test_tools/reset_progress.dart';
import 'package:vocab_kr/domain/entities/app_user.dart';
import 'package:vocab_kr/domain/entities/subscription_type.dart';
import 'package:vocab_kr/domain/entities/variant_progress.dart';
import 'package:vocab_kr/presentation/providers/auth/auth_provider.dart';
import 'package:vocab_kr/presentation/providers/grammar/grammar_provider.dart';
import 'package:vocab_kr/presentation/providers/lists/vocabulary_provider.dart';
import 'package:vocab_kr/presentation/providers/test_tools/test_tools_providers.dart';
import '../../helpers/fake_remote.dart';

/// Test tools « Marquer connue » (docs/test-tools.md), shared with the Patrol
/// step theStarterListIsKnown: real seeded starter lists, real repositories,
/// and the real prerequisite gate reading the result.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('marking its starter lists known unlocks a Korean lesson', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        vocabularyRemoteProvider.overrideWithValue(FakeRemote()),
        currentUserProvider.overrideWithValue(
          AppUser(
            id: 'u',
            email: 'qa@example.com',
            username: 'qa',
            subscriptionType: SubscriptionType.free,
            createdAt: DateTime(2026),
          ),
        ),
        grammarProgressProvider.overrideWith((ref) => Stream.value({})),
      ],
    );
    addTearDown(container.dispose);
    await container.read(starterSeederProvider).ensureSeededForPair('fr', 'ko');

    Future<RuleStatus> status() async {
      final sub = container.listen(
        ruleStatusesProvider('ko').future,
        (_, _) {},
      );
      try {
        return (await sub.read()).singleWhere(
          (s) => s.rule.id == 'particule-theme-eun-neun',
        );
      } finally {
        sub.close();
      }
    }

    final before = await status();
    expect(before.availability, RuleAvailability.locked);
    expect(before.rule.prerequisiteLists, isNotEmpty);

    final lists = await container
        .read(vocabularyRepositoryProvider)
        .watchMyLists()
        .first;
    // The list quiz in the list's direction. Its cards with no progress are
    // new; once marked, it only falls back to scheduled cards.
    Future<List<({String variantId, VariantProgressTableData? progress})>>
    quizCards(String listId) => db.progressDao.getListQuizCards(
      userId: 'u',
      listId: listId,
      direction: QuizDirection.frToKo,
      langA: 'fr',
      langB: 'ko',
      now: DateTime.now(),
      limit: 1000,
      includeScheduled: false,
    );

    // A word with a second question-language variant: the quiz serves both.
    final firstList = lists.singleWhere(
      (l) =>
          l.seedId?.startsWith(
            '${before.rule.prerequisiteLists.first}:fr>ko',
          ) ==
          true,
    );
    final firstConcept = (await db.conceptDao.getConceptsByList(
      firstList.id,
    )).first;
    await db.conceptDao.upsertVariant(
      WordVariantsTableCompanion.insert(
        id: 'extra-fr-variant',
        conceptId: firstConcept.id,
        word: 'synonyme',
        langCode: 'fr',
        position: const Value(9),
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      ),
    );

    for (final token in before.rule.prerequisiteLists) {
      final list = lists.singleWhere(
        (l) => l.seedId?.startsWith('$token:fr>ko') == true,
      );
      final concepts = await db.conceptDao.getConceptsByList(list.id);
      final fresh = await quizCards(list.id);
      expect(
        fresh,
        hasLength(concepts.length + (list.id == firstList.id ? 1 : 0)),
        reason: token,
      );
      expect(fresh.map((c) => c.progress), everyElement(isNull));

      final marked = await container.read(markListKnownProvider)(list);
      expect(marked, fresh.length, reason: token);
      // The quiz's own cards were marked: none is new or due any more.
      final served = await quizCards(list.id);
      expect(served, hasLength(fresh.length), reason: token);
      for (final card in served) {
        expect(card.progress?.state, 'review');
        expect(card.progress?.scheduledDays, 21);
        expect(card.progress!.nextReview!.isAfter(DateTime.now()), isTrue);
      }
    }

    final after = await status();
    expect(after.availability, RuleAvailability.unlocked);
    expect(after.prereqProgress.values, everyElement(1.0));
    // Known words also feed the drills: the lesson has exercises.
    expect(after.enoughWords, isTrue);

    // « Remettre à zéro » (lot 3): every progress row of this account goes,
    // so the words are new again and the lesson locks again. Another
    // account's rows on the same device stay.
    final someVariant = (await quizCards(firstList.id)).first.variantId;
    await db
        .into(db.variantProgressTable)
        .insert(
          VariantProgressTableCompanion.insert(
            id: 'other-row',
            userId: 'other',
            variantId: someVariant,
            direction: QuizDirection.frToKo.name,
            createdAt: DateTime(2026),
            updatedAt: DateTime(2026),
          ),
        );
    final rows = await db.select(db.variantProgressTable).get();
    var remoteCalls = 0;
    final deleted = await ResetProgress(
      deleteRemote: () async => remoteCalls++,
      deleteLocal: () => db.progressDao.deleteAllProgress(userId: 'u'),
    )();
    expect(remoteCalls, 1);
    expect(deleted, rows.where((r) => r.userId == 'u').length);
    expect(deleted, greaterThan(0));
    expect(
      (await quizCards(firstList.id)).map((c) => c.progress),
      everyElement(isNull),
    );
    final left = await db.select(db.variantProgressTable).get();
    expect(left.map((r) => r.userId), ['other']);
    expect((await status()).availability, RuleAvailability.locked);
  });

  test('an empty list or a failed save is reported, never hidden', () async {
    final list = VocabularyList(
      id: 'l',
      ownerId: 'u',
      name: 'Vide',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    final empty = _FakeProgress(cards: const []);
    await expectLater(
      MarkListKnown(empty, 'u')(list),
      throwsA(isA<StateError>()),
    );

    final card = VariantProgress(
      id: 'p',
      userId: 'u',
      variantId: 'v',
      direction: QuizDirection.frToKo,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    final failing = _FakeProgress(cards: [card, card], failSaves: true);
    await expectLater(
      MarkListKnown(failing, 'u')(list),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          contains('0 of 2'),
        ),
      ),
    );
  });
}

class _FakeProgress implements ProgressRepository {
  _FakeProgress({required this.cards, this.failSaves = false});

  final List<VariantProgress> cards;
  final bool failSaves;

  @override
  Future<Result<List<VariantProgress>>> getDueCards({
    required String userId,
    required String listId,
    required QuizDirection direction,
    String? langA,
    String? langB,
    int limit = 20,
    bool includeScheduled = false,
  }) async => Success(cards);

  @override
  Future<Result<VariantProgress>> mutateProgress({
    required String variantId,
    required QuizDirection direction,
    required VariantProgress Function(VariantProgress) mutate,
  }) async => failSaves
      ? const Failure(StorageException('disk full'))
      : Success(mutate(cards.first));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
