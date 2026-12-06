import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:vocab_kr/core/widget_keys.dart';
import 'package:vocab_kr/domain/entities/app_user.dart';
import 'package:vocab_kr/domain/entities/quiz_session.dart';
import 'package:vocab_kr/presentation/providers/quiz/quiz_provider.dart';
import 'package:vocab_kr/domain/entities/subscription_type.dart';
import 'package:vocab_kr/presentation/providers/auth/auth_provider.dart';
import 'package:vocab_kr/presentation/providers/purchases/purchase_provider.dart';
import 'package:vocab_kr/presentation/providers/grammar/grammar_provider.dart';
import 'package:vocab_kr/presentation/providers/lists/vocabulary_provider.dart';
import 'package:vocab_kr/presentation/providers/quiz/quiz_history_provider.dart';
import 'package:vocab_kr/presentation/providers/quiz/streak_provider.dart';
import 'package:vocab_kr/presentation/screens/home/v3_home_screen.dart';
import 'package:vocab_kr/presentation/widgets/frosted_box.dart';
import 'package:vocab_kr/presentation/screens/profile/profile_screen.dart';
import 'package:vocab_kr/presentation/screens/stats/stats_screen.dart';
import '../../helpers/pump_screen.dart';

/// Profile screen (identity, premium badge, nav tiles) and stats screen
/// (session history + mastered-over-time from canned providers).

final _now = DateTime(2026, 7, 3);

AppUser _user({
  int streak = 4,
  int longest = 0,
  SubscriptionType sub = SubscriptionType.free,
}) => AppUser(
  id: 'u',
  email: 't@t.fr',
  username: 'thomas',
  displayName: 'Thomas',
  currentStreak: streak,
  longestStreak: longest,
  totalWordsMastered: 42,
  subscriptionType: sub,
  createdAt: _now,
);

QuizSession _session({
  int correct = 3,
  int total = 3,
  String id = 's1',
  String listName = 'Animaux',
  QuizMode mode = QuizMode.typing,
  QuizDirectionChoice direction = QuizDirectionChoice.frToKo,
}) => QuizSession(
  id: id,
  userId: 'u',
  listName: listName,
  mode: mode,
  direction: direction,
  cardCount: total,
  correctCount: correct,
  durationSeconds: 61,
  masteredWordCount: 5,
  completedAt: _now,
);

void main() {
  setUpAll(initTestLocalization);

  String? navigatedTo;

  GoRoute stub(String path) => GoRoute(
    path: path,
    pageBuilder: (_, state) {
      navigatedTo = state.uri.toString();
      return const MaterialPage<void>(child: Scaffold(body: SizedBox()));
    },
  );

  group('profile screen', () {
    Future<void> pump(WidgetTester tester, {bool premium = false}) {
      navigatedTo = null;
      return pumpScreen(
        tester,
        screen: const ProfileScreen(),
        overrides: [
          currentUserProvider.overrideWithValue(
            _user(
              sub: premium ? SubscriptionType.premium : SubscriptionType.free,
            ),
          ),
          isPremiumProvider.overrideWithValue(premium),
        ],
        routes: [stub('/stats'), stub('/settings'), stub('/notifications')],
      );
    }

    testWidgets('shows the user identity', (tester) async {
      await pump(tester);
      expect(
        find.byKey(const ValueKey(WidgetKeys.screenProfile)),
        findsOneWidget,
      );
      expect(find.text('Thomas'), findsWidgets);
    });

    testWidgets('stats tile navigates to /stats', (tester) async {
      await pump(tester);
      await tester.ensureVisible(
        find.byKey(const ValueKey(WidgetKeys.profileTileStats)),
      );
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.profileTileStats)));
      await tester.pumpAndSettle();
      expect(navigatedTo, '/stats');
    });

    testWidgets('settings tile navigates to /settings', (tester) async {
      await pump(tester);
      await tester.ensureVisible(
        find.byKey(const ValueKey(WidgetKeys.profileTileSettings)),
      );
      await tester.tap(
        find.byKey(const ValueKey(WidgetKeys.profileTileSettings)),
      );
      await tester.pumpAndSettle();
      expect(navigatedTo, '/settings');
    });
  });

  group('stats screen', () {
    Future<void> pump(
      WidgetTester tester, {
      List<QuizSession> sessions = const [],
    }) {
      return pumpScreen(
        tester,
        screen: const StatsScreen(),
        overrides: [
          currentUserProvider.overrideWithValue(_user()),
          quizHistoryProvider.overrideWith((ref) async => sessions),
          masteredOverTimeProvider.overrideWith(
            (ref) async => [
              (DateTime(2026, 7, 1), 3),
              (DateTime(2026, 7, 2), 5),
            ],
          ),
        ],
      );
    }

    testWidgets('renders with streak and mastered data', (tester) async {
      await pump(tester, sessions: [_session()]);
      expect(
        find.byKey(const ValueKey(WidgetKeys.screenStats)),
        findsOneWidget,
      );
      expect(find.text('Animaux'), findsWidgets); // session history entry
    });

    testWidgets('renders the empty-history state without errors', (
      tester,
    ) async {
      await pump(tester);
      expect(
        find.byKey(const ValueKey(WidgetKeys.screenStats)),
        findsOneWidget,
      );
      expect(find.text('Animaux'), findsNothing);
    });

    testWidgets('a history row shows the list, the mode, the direction and '
        'the score', (tester) async {
      await pump(
        tester,
        sessions: [
          _session(correct: 2, total: 3),
          _session(
            id: 's2',
            listName: 'Fruits',
            mode: QuizMode.voice,
            direction: QuizDirectionChoice.koToFr,
            correct: 1,
            total: 4,
          ),
        ],
      );
      Finder row(String list) =>
          find.ancestor(of: find.text(list), matching: find.byType(FrostedBox));
      Finder inRow(String list, Finder finder) =>
          find.descendant(of: row(list), matching: finder);

      expect(inRow('Animaux', find.byIcon(Icons.keyboard_rounded)), findsOne);
      expect(
        inRow(
          'Animaux',
          find.textContaining(
            '${'stats.session_dir_fr_to_kr'.tr()} · 3 '
            '${'stats.session_cards_unit'.tr()}',
          ),
        ),
        findsOne,
      );
      expect(inRow('Animaux', find.text('67 %')), findsOne);
      expect(inRow('Fruits', find.byIcon(Icons.mic_rounded)), findsOne);
      expect(
        inRow(
          'Fruits',
          find.textContaining('${'stats.session_dir_kr_to_fr'.tr()} · 4 '),
        ),
        findsOne,
      );
      expect(inRow('Fruits', find.text('25 %')), findsOne);
    });
  });

  group('streak everywhere', () {
    final streakOf = displayedStreakProvider.overrideWith((ref) => 5);

    testWidgets('home, profile and statistics show the same streak', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        settle: false,
        screen: const V3HomeScreen(),
        overrides: [
          currentUserProvider.overrideWithValue(_user(streak: 2)),
          streakOf,
          myListsProvider.overrideWith((ref) => Stream.value([])),
          dueCountForPairProvider.overrideWith((ref, pair) => Stream.value(0)),
          grammarRulesProvider.overrideWith((_, _) async => const []),
          grammarProgressProvider.overrideWith((_) => Stream.value(const {})),
        ],
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        find.text('v3.streak_days'.tr(namedArgs: {'count': '5'})),
        findsOneWidget,
      );
      await unmountScreen(tester);

      await pumpScreen(
        tester,
        screen: const ProfileScreen(),
        overrides: [
          currentUserProvider.overrideWithValue(_user(streak: 2)),
          isPremiumProvider.overrideWithValue(false),
          streakOf,
        ],
      );
      expect(find.text('5'), findsWidgets);
      expect(find.text('home.streak_days_other'.tr()), findsOneWidget);
      expect(find.text('2'), findsNothing);
      await unmountScreen(tester);

      await pumpScreen(
        tester,
        screen: const StatsScreen(),
        overrides: [
          currentUserProvider.overrideWithValue(_user(streak: 2)),
          streakOf,
          quizHistoryProvider.overrideWith((ref) async => const []),
          masteredOverTimeProvider.overrideWith((ref) async => const []),
        ],
      );
      expect(find.text('5 j'), findsOneWidget);
    });

    Future<String> bestStreak(
      WidgetTester tester, {
      required int longest,
      required int current,
    }) async {
      await pumpScreen(
        tester,
        screen: const ProfileScreen(),
        overrides: [
          currentUserProvider.overrideWithValue(_user(longest: longest)),
          isPremiumProvider.overrideWithValue(false),
          displayedStreakProvider.overrideWith((ref) => current),
        ],
      );
      final card = find.ancestor(
        of: find.text('profile.stat_best_streak'.tr()),
        matching: find.byType(FrostedBox),
      );
      final values = tester
          .widgetList<Text>(
            find.descendant(of: card, matching: find.byType(Text)),
          )
          .map((text) => text.data)
          .toList();
      await unmountScreen(tester);
      return values.take(2).join();
    }

    testWidgets('the profile best streak is the longest one, never below '
        'the current streak', (tester) async {
      expect(await bestStreak(tester, longest: 12, current: 5), '12 j');
      expect(await bestStreak(tester, longest: 3, current: 5), '5 j');
    });
  });
}
