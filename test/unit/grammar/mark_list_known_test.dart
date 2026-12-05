import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vocab_kr/data/datasources/local/app_database.dart';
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

    for (final token in before.rule.prerequisiteLists) {
      final list = lists.singleWhere(
        (l) => l.seedId?.startsWith('$token:fr>ko') == true,
      );
      final concepts = await db.conceptDao.getConceptsByList(list.id);
      final fresh = await quizCards(list.id);
      expect(fresh, hasLength(concepts.length), reason: token);
      expect(fresh.map((c) => c.progress), everyElement(isNull));

      final marked = await container.read(markListKnownProvider)(list);
      expect(marked, concepts.length, reason: token);
      // The quiz's own cards were marked: none is new or due any more.
      final served = await quizCards(list.id);
      expect(served, hasLength(concepts.length), reason: token);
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
  });
}
