import 'dart:async';
import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/semantics.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vocab_kr/core/widget_keys.dart';
import 'package:vocab_kr/core/theme/v3_colors.dart';
import 'package:vocab_kr/data/datasources/local/daos/progress_dao.dart';
import 'package:vocab_kr/domain/entities/app_user.dart';
import 'package:vocab_kr/domain/entities/subscription_type.dart';
import 'package:vocab_kr/domain/entities/vocabulary_list.dart';
import 'package:vocab_kr/presentation/providers/settings/default_pair_provider.dart';
import 'package:vocab_kr/presentation/widgets/session_bootstrap.dart';
import 'package:vocab_kr/presentation/providers/auth/auth_provider.dart';
import 'package:vocab_kr/presentation/providers/grammar/grammar_provider.dart';
import 'package:vocab_kr/presentation/providers/lists/vocabulary_provider.dart';
import 'package:vocab_kr/presentation/providers/quiz/quiz_availability_provider.dart';
import 'package:vocab_kr/presentation/providers/quiz/quiz_history_provider.dart';
import 'package:vocab_kr/presentation/screens/home/daily_path_screen.dart';
import 'package:vocab_kr/presentation/screens/home/v3_home_screen.dart';
import 'package:vocab_kr/presentation/screens/lists/lists_screen.dart';
import 'package:vocab_kr/presentation/navigation/shell_route_visibility.dart';

import '../../helpers/pump_screen.dart';

class _ControlledDueQueries implements ProgressDao {
  final requests = <(String, String, String)>[];
  final streams = <StreamController<int>>[];
  int active = 0;

  @override
  Stream<int> watchDueCountForPair(
    String userId,
    String langA,
    String langB, {
    Duration refreshEvery = const Duration(minutes: 1),
  }) {
    requests.add((userId, langA, langB));
    final stream = StreamController<int>(
      onListen: () => active++,
      onCancel: () => active--,
    );
    streams.add(stream);
    return stream.stream;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(initTestLocalization);

  testWidgets('standalone My lists tile preserves the plateau on Back', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      settle: false,
      screen: const V3HomeScreen(),
      overrides: [
        currentUserProvider.overrideWithValue(null),
        myListsProvider.overrideWith((ref) => Stream.value([])),
        dueCountForPairProvider.overrideWith((ref, pair) => Stream.value(0)),
        grammarRulesProvider.overrideWith((_, _) async => const []),
        grammarProgressProvider.overrideWith((_) => Stream.value(const {})),
      ],
      routes: [GoRoute(path: '/lists', builder: (_, _) => const ListsScreen())],
    );
    final entry = find.text('v3.my_lists'.tr());
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    final router = GoRouter.of(tester.element(find.byType(ListsScreen)));
    expect(router.canPop(), isTrue);
    router.pop();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(V3HomeScreen), findsOneWidget);
    expect(router.routeInformationProvider.value.uri.path, '/');
    await unmountScreen(tester);
  });

  Future<void> pumpEmptyHome(WidgetTester tester) => pumpScreen(
    tester,
    screen: const MediaQuery(
      data: MediaQueryData(disableAnimations: true),
      child: V3HomeScreen(),
    ),
    overrides: [
      currentUserProvider.overrideWithValue(null),
      myListsProvider.overrideWith((ref) => Stream.value([])),
      dueCountForPairProvider.overrideWith((ref, pair) => Stream.value(0)),
      grammarRulesProvider.overrideWith((_, _) async => const []),
      grammarProgressProvider.overrideWith((_) => Stream.value(const {})),
    ],
  );

  testWidgets('no card due says there is nothing to review', (tester) async {
    await pumpEmptyHome(tester);
    expect(find.text('v3.nothing_due_label'.tr()), findsOneWidget);
    expect(find.text('v3.nothing_due'.tr()), findsOneWidget);
    expect(find.textContaining('v3.words_due'.tr()), findsNothing);
    await unmountScreen(tester);
  });

  testWidgets('no list offers to create a first list', (tester) async {
    await pumpEmptyHome(tester);
    expect(find.text('v3.prepare_list'.tr()), findsOneWidget);
    final entry = find.byKey(const ValueKey(WidgetKeys.homeGrammar));
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.text('v3.create_list'.tr()), findsOneWidget);
    await unmountScreen(tester);
  });

  testWidgets('Resume opens the list it names, not another one', (
    tester,
  ) async {
    final now = DateTime(2026);
    VocabularyList list(String id, String name) => VocabularyList(
      id: id,
      ownerId: 'u',
      name: name,
      wordCount: 3,
      createdAt: now,
      updatedAt: now,
    );
    String? opened;
    await pumpScreen(
      tester,
      screen: const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: V3HomeScreen(),
      ),
      overrides: [
        currentUserProvider.overrideWithValue(null),
        myListsProvider.overrideWith(
          (ref) => Stream.value([list('a', 'Animaux'), list('b', 'Cuisine')]),
        ),
        // Cuisine was studied last, so it is named although it comes second.
        recentlyStudiedListIdsProvider.overrideWith(
          (ref) => Stream.value(const ['b', 'a']),
        ),
        dueCountForPairProvider.overrideWith((ref, pair) => Stream.value(0)),
        grammarRulesProvider.overrideWith((_, _) async => const []),
        grammarProgressProvider.overrideWith((_) => Stream.value(const {})),
      ],
      routes: [
        GoRoute(
          path: '/lists/:id',
          builder: (_, state) {
            opened = state.pathParameters['id'];
            return const Scaffold();
          },
        ),
      ],
    );
    final entry = find.byKey(const ValueKey(WidgetKeys.homeGrammar));
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    await tester.tap(
      find.text('v3.resume_list'.tr(namedArgs: {'name': 'Cuisine'})),
    );
    await tester.pumpAndSettle();
    expect(opened, 'b');
    await unmountScreen(tester);
  });

  for (final home in [true, false]) {
    testWidgets('${home ? 'Home' : 'Daily Path'} resumes the list studied '
        'last, not the one edited last', (tester) async {
      final now = DateTime(2026);
      VocabularyList list(String id, String name) => VocabularyList(
        id: id,
        ownerId: 'u',
        name: name,
        wordCount: 3,
        createdAt: now,
        updatedAt: now,
      );
      await pumpScreen(
        tester,
        screen: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: home ? const V3HomeScreen() : const DailyPathScreen(),
        ),
        overrides: [
          currentUserProvider.overrideWithValue(null),
          // Edited last first, as the repository orders them.
          myListsProvider.overrideWith(
            (ref) => Stream.value([list('a', 'Animaux'), list('b', 'Cuisine')]),
          ),
          recentlyStudiedListIdsProvider.overrideWith(
            (ref) => Stream.value(['b', 'a']),
          ),
          dueCountForPairProvider.overrideWith((ref, pair) => Stream.value(0)),
          grammarRulesProvider.overrideWith((_, _) async => const []),
          grammarProgressProvider.overrideWith((_) => Stream.value(const {})),
        ],
      );
      if (home) {
        final entry = find.byKey(const ValueKey(WidgetKeys.homeGrammar));
        await tester.ensureVisible(entry);
        await tester.tap(entry);
        await tester.pumpAndSettle();
        expect(
          find.text('v3.resume_list'.tr(namedArgs: {'name': 'Cuisine'})),
          findsOneWidget,
        );
        expect(
          find.text('v3.resume_list'.tr(namedArgs: {'name': 'Animaux'})),
          findsNothing,
        );
      } else {
        expect(find.text('Cuisine'), findsWidgets);
        expect(find.text('Animaux'), findsNothing);
      }
      await unmountScreen(tester);
    });
  }

  testWidgets('pair picker announces selection after change and reopening', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final semantics = tester.ensureSemantics();
    await pumpScreen(
      tester,
      settle: false,
      screen: const V3HomeScreen(),
      overrides: [
        currentUserProvider.overrideWithValue(null),
        myListsProvider.overrideWith((ref) => Stream.value([])),
        dueCountForPairProvider.overrideWith((ref, pair) => Stream.value(0)),
        grammarRulesProvider.overrideWith((_, _) async => const []),
        grammarProgressProvider.overrideWith((_) => Stream.value(const {})),
      ],
    );
    Future<void> open() async {
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.homePairPicker)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    void check(String a, String b, bool selected) {
      final option = find.byKey(ValueKey(WidgetKeys.homePair(a, b)));
      final node = tester.getSemantics(option);
      final flags = node.getSemanticsData().flagsCollection;
      expect(flags.isButton, isTrue);
      expect(flags.isSelected.toBoolOrNull(), selected);
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      expect(node.label, contains('→'));
      expect(node.label, isNot(contains('🇫🇷')));
    }

    await open();
    check('fr', 'ko', true);
    check('ko', 'fr', false);
    await tester.tap(find.byKey(ValueKey(WidgetKeys.homePair('ko', 'fr'))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await open();
    check('fr', 'ko', false);
    check('ko', 'fr', true);
    semantics.dispose();
    await unmountScreen(tester);
  });

  testWidgets('pair picker offers the six V1 directions, each selectable', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await pumpScreen(
      tester,
      settle: false,
      screen: const V3HomeScreen(),
      overrides: [
        currentUserProvider.overrideWithValue(null),
        myListsProvider.overrideWith((ref) => Stream.value([])),
        dueCountForPairProvider.overrideWith((ref, pair) => Stream.value(0)),
        grammarRulesProvider.overrideWith((_, _) async => const []),
        grammarProgressProvider.overrideWith((_) => Stream.value(const {})),
      ],
    );
    expect(guidedLearningPairs, const [
      ('fr', 'ko'),
      ('en', 'ko'),
      ('ko', 'fr'),
      ('ko', 'en'),
      ('fr', 'en'),
      ('en', 'fr'),
    ]);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(V3HomeScreen)),
    );
    for (final (a, b) in guidedLearningPairs.reversed) {
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.homePairPicker)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final option = find.byKey(ValueKey(WidgetKeys.homePair(a, b)));
      await tester.ensureVisible(option);
      await tester.pump();
      await tester.tap(option);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(container.read(defaultPairProvider), (a, b));
    }
    await unmountScreen(tester);
  });

  testWidgets('covered Home and Path release their shared due subscription', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final dao = _ControlledDueQueries();
    final root = GlobalKey<NavigatorState>();
    final router = GoRouter(
      navigatorKey: root,
      initialLocation: '/home',
      routes: [
        ShellRoute(
          builder: (_, _, child) => ShellRouteVisibility(child: child),
          routes: [
            GoRoute(path: '/home', builder: (_, _) => const V3HomeScreen()),
            GoRoute(
              path: '/daily-path',
              builder: (_, _) => const DailyPathScreen(),
            ),
          ],
        ),
        GoRoute(path: '/quiz', builder: (_, _) => const Scaffold()),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(
            AppUser(
              id: 'u',
              email: '',
              username: 'u',
              createdAt: DateTime(2026),
            ),
          ),
          progressDaoProvider.overrideWithValue(dao),
          myListsProvider.overrideWith((ref) => Stream.value([])),
          grammarRulesProvider.overrideWith((_, _) async => const []),
          grammarProgressProvider.overrideWith((_) => Stream.value(const {})),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump();
    expect(dao.active, 1);
    dao.streams.last.add(3);
    await tester.pump();
    router.push('/daily-path');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(dao.active, 1);
    expect(
      dao.requests,
      hasLength(1),
      reason: 'visible consumers share one query',
    );
    router.push('/quiz');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(dao.active, 0);
    await tester.pump(const Duration(minutes: 2));
    expect(dao.active, 0);
    router.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(dao.active, 1);
    expect(dao.requests, hasLength(2));
    dao.streams.last.add(2);
    await tester.pump();
    expect(find.byType(DailyPathScreen), findsOneWidget);
    router.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(dao.active, 1);
    expect(dao.requests, hasLength(2));
    await unmountScreen(tester);
    expect(dao.active, 0);
    for (final stream in dao.streams) {
      unawaited(stream.close());
    }
  });

  for (final unavailable in [false, true]) {
    testWidgets(
      'Mon parcours preserves Back from the real library, unavailable=$unavailable',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        await pumpScreen(
          tester,
          screen: const V3HomeScreen(),
          settle: false,
          overrides: [
            currentUserProvider.overrideWithValue(null),
            myListsProvider.overrideWith(
              (ref) => unavailable
                  ? Stream.error(StateError('local list read failed'))
                  : Stream.value([]),
            ),
            dueCountForPairProvider.overrideWith(
              (ref, pair) => Stream.value(0),
            ),
            grammarRulesProvider.overrideWith((ref, lang) async => const []),
            grammarProgressProvider.overrideWith(
              (ref) => Stream.value(const {}),
            ),
          ],
          routes: [
            GoRoute(path: '/lists', builder: (_, _) => const ListsScreen()),
          ],
        );
        await tester.ensureVisible(
          find.byKey(const ValueKey(WidgetKeys.homeGrammar)),
        );
        await tester.tap(find.byKey(const ValueKey(WidgetKeys.homeGrammar)));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        final entry = find
            .text(unavailable ? 'v3.my_lists'.tr() : 'v3.create_list'.tr())
            .last;
        await tester.ensureVisible(entry);
        await tester.pump();
        await tester.tap(entry);
        await tester.pumpAndSettle();
        expect(find.byType(ListsScreen), findsOneWidget);
        final router = GoRouter.of(tester.element(find.byType(ListsScreen)));
        expect(router.canPop(), isTrue);
        await tester.pageBack();
        // The pond resumes its perpetual animation on return.
        for (var frame = 0; frame < 4; frame++) {
          await tester.pump(const Duration(milliseconds: 250));
        }
        expect(router.routeInformationProvider.value.uri.path, '/');
        expect(find.byType(V3HomeScreen), findsOneWidget);
        expect(find.byType(ListsScreen), findsNothing);
        await unmountScreen(tester);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'header switch keeps shared bootstrap subscribed to the new pair',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final seededPairs = <(String, String)>[];
      await pumpScreen(
        tester,
        settle: false,
        screen: const SessionBootstrap(child: V3HomeScreen()),
        overrides: [
          currentUserProvider.overrideWithValue(
            AppUser(
              id: 'u',
              email: 'u@example.test',
              username: 'u',
              subscriptionType: SubscriptionType.free,
              createdAt: DateTime(2026),
            ),
          ),
          myListsProvider.overrideWith((ref) => Stream.value([])),
          quizAvailabilityProvider.overrideWith((ref, q) => Stream.value(0)),
          dueCountForPairProvider.overrideWith((ref, pair) => Stream.value(0)),
          grammarRulesProvider.overrideWith((_, _) async => const []),
          grammarProgressProvider.overrideWith((_) => Stream.value(const {})),
          seedStarterListsProvider.overrideWith((ref) async {
            seededPairs.add(ref.watch(defaultPairProvider));
          }),
        ],
      );
      expect(seededPairs, [('fr', 'ko')]);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.homePairPicker)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byKey(ValueKey(WidgetKeys.homePair('ko', 'fr'))));
      await tester.pump(const Duration(milliseconds: 400));
      expect(seededPairs, [('fr', 'ko'), ('ko', 'fr')]);
      await unmountScreen(tester);
    },
  );

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('paper sheet titles remain readable in $mode', (tester) async {
      await pumpScreen(
        tester,
        screen: const V3HomeScreen(),
        settle: false,
        themeMode: mode,
        overrides: [
          currentUserProvider.overrideWithValue(null),
          myListsProvider.overrideWith((ref) => Stream.value([])),
          dueCountForPairProvider.overrideWith((ref, pair) => Stream.value(0)),
          grammarRulesProvider.overrideWith((_, _) async => const []),
          grammarProgressProvider.overrideWith((_) => Stream.value(const {})),
        ],
      );
      final sheets = [
        (
          find.byKey(const ValueKey(WidgetKeys.homePairPicker)),
          'Ta langue du moment',
        ),
        (find.byKey(const ValueKey(WidgetKeys.homeGrammar)), 'Mon parcours'),
        (find.text('Choisir une activité'), 'Pratique libre'),
      ];
      for (final (entry, title) in sheets) {
        await tester.ensureVisible(entry);
        await tester.tap(entry);
        await tester.pump(const Duration(milliseconds: 400));
        final titleFinder = find.text(title).last;
        expect(titleFinder, findsOneWidget);
        final text = tester.widget<Text>(titleFinder);
        final foreground = text.style!.color!;
        final background = title == 'Pratique libre'
            ? Theme.of(
                    tester.element(titleFinder),
                  ).bottomSheetTheme.backgroundColor ??
                  Theme.of(tester.element(titleFinder)).colorScheme.surface
            : V3Colors.paper2;
        final a = foreground.computeLuminance();
        final b = background.computeLuminance();
        expect(
          a > b ? (a + 0.05) / (b + 0.05) : (b + 0.05) / (a + 0.05),
          greaterThanOrEqualTo(4.5),
        );
        Navigator.of(tester.element(titleFinder)).pop();
        await tester.pump(const Duration(milliseconds: 400));
      }
      await unmountScreen(tester);
    });
  }

  for (final locale in ['fr', 'en', 'ko']) {
    testWidgets(
      'review counts fail and recover on Home and Daily Path in $locale',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final copy =
            jsonDecode(
                  (await tester.runAsync(
                    () => rootBundle.loadString(
                      'assets/translations/$locale.json',
                    ),
                  ))!,
                )
                as Map<String, dynamic>;
        final translations = Translations(copy);
        Localization.load(
          Locale(locale),
          translations: translations,
          fallbackTranslations: translations,
        );
        addTearDown(initTestLocalization);
        final dao = _ControlledDueQueries();
        await pumpScreen(
          tester,
          screen: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: const V3HomeScreen(),
            ),
          ),
          overrides: [
            currentUserProvider.overrideWithValue(
              AppUser(
                id: 'u',
                email: 'u@example.test',
                username: 'u',
                subscriptionType: SubscriptionType.free,
                createdAt: DateTime(2026),
              ),
            ),
            myListsProvider.overrideWith((ref) => Stream.value([])),
            grammarRulesProvider.overrideWith((_, _) async => const []),
            grammarProgressProvider.overrideWith((_) => Stream.value(const {})),
            progressDaoProvider.overrideWithValue(dao),
          ],
          routes: [
            GoRoute(
              path: '/daily-path',
              builder: (_, _) => const DailyPathScreen(),
            ),
            for (final path in ['/lists', '/grammar'])
              GoRoute(
                path: path,
                builder: (_, _) => Scaffold(key: ValueKey(path)),
              ),
          ],
        );

        final loading = find.text(copy['v3.review_due_loading'] as String);
        final error = find.text(copy['v3.review_due_error'] as String);
        final noReviews = find.text(copy['v3.no_reviews_due'] as String);
        final reviewRetry = find.byKey(
          const ValueKey(WidgetKeys.reviewDueRetry),
        );
        final homeRecommendation = find.descendant(
          of: find.byKey(const ValueKey(WidgetKeys.homeDailyPath)),
          matching: find.text(copy['v3.prepare_list'] as String),
        );
        final homeZeroLabel = find.text(copy['v3.nothing_due'] as String);
        final firstList = find.text(copy['v3.first_list'] as String);

        expect(loading, findsOneWidget);
        expect(homeZeroLabel, findsNothing);
        expect(homeRecommendation, findsNothing);
        expect(dao.requests, [('u', 'fr', 'ko')]);
        dao.streams.single.addError(StateError('test read failure'));
        await tester.pumpAndSettle();
        expect(error, findsOneWidget);
        expect(reviewRetry, findsOneWidget);
        expect(find.text('—'), findsOneWidget);
        expect(homeZeroLabel, findsNothing);
        expect(homeRecommendation, findsNothing);

        await tester.tap(find.byKey(const ValueKey(WidgetKeys.homeDailyPath)));
        await tester.pumpAndSettle();
        expect(error, findsOneWidget);
        expect(noReviews, findsNothing);
        expect(firstList, findsNothing);
        expect(
          find.descendant(
            of: reviewRetry,
            matching: find.text(copy['common.retry'] as String),
          ),
          findsOneWidget,
        );
        for (final (key, path) in [
          (WidgetKeys.dailyPathPractice, '/lists'),
          (WidgetKeys.dailyPathLessons, '/grammar'),
        ]) {
          final entry = find.byKey(ValueKey(key));
          await tester.ensureVisible(entry);
          await tester.tap(entry);
          await tester.pumpAndSettle();
          final destination = find.byKey(ValueKey(path));
          expect(destination, findsOneWidget);
          GoRouter.of(tester.element(destination)).pop();
          await tester.pumpAndSettle();
          // With no visible subscriber the old query is released. A new
          // visible surface starts unknown and can report a fresh failure.
          expect(loading, findsOneWidget);
          dao.streams.last.addError(StateError('read failed again on return'));
          await tester.pumpAndSettle();
          expect(error, findsOneWidget);
        }

        await tester.ensureVisible(reviewRetry);
        await tester.tap(reviewRetry);
        await tester.pumpAndSettle();
        expect(dao.requests, List.filled(4, ('u', 'fr', 'ko')));
        expect(loading, findsOneWidget);
        expect(noReviews, findsNothing);
        dao.streams.last.add(0);
        await tester.pumpAndSettle();
        expect(noReviews, findsOneWidget);
        expect(firstList, findsOneWidget);

        // A stream can fail after emitting a previously valid zero.
        dao.streams.last.addError(StateError('test failure after zero'));
        await tester.pumpAndSettle();
        expect(error, findsOneWidget);
        expect(noReviews, findsNothing);
        expect(firstList, findsNothing);

        GoRouter.of(tester.element(find.byType(DailyPathScreen))).pop();
        await tester.pumpAndSettle();
        expect(homeZeroLabel, findsNothing);
        expect(homeRecommendation, findsNothing);
        await tester.tap(reviewRetry);
        await tester.pumpAndSettle();
        expect(dao.requests, List.filled(5, ('u', 'fr', 'ko')));
        expect(loading, findsOneWidget);
        expect(homeZeroLabel, findsNothing);
        dao.streams.last.add(3);
        await tester.pumpAndSettle();
        expect(
          find.text(
            (copy['v3.words_due'] as String).replaceFirst('{count}', '3'),
          ),
          findsWidgets,
        );
        expect(reviewRetry, findsNothing);
        await unmountScreen(tester);
        for (final stream in dao.streams) {
          unawaited(stream.close());
        }
      },
    );

    testWidgets('home actions remain reachable with large text in $locale', (
      tester,
    ) async {
      final raw = (await tester.runAsync(
        () => rootBundle.loadString('assets/translations/$locale.json'),
      ))!;
      final translations = Translations(
        jsonDecode(raw) as Map<String, dynamic>,
      );
      Localization.load(
        Locale(locale),
        translations: translations,
        fallbackTranslations: translations,
      );
      addTearDown(initTestLocalization);

      await pumpScreen(
        tester,
        settle: false,
        screen: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: const V3HomeScreen(),
          ),
        ),
        overrides: [
          currentUserProvider.overrideWithValue(null),
          myListsProvider.overrideWith((ref) => Stream.value([])),
          dueCountForPairProvider.overrideWith((ref, pair) => Stream.value(0)),
          grammarRulesProvider.overrideWith((_, _) async => const []),
          grammarProgressProvider.overrideWith((_) => Stream.value(const {})),
        ],
      );
      tester.view.physicalSize = const Size(960, 1704);
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(
        find.byKey(const ValueKey(WidgetKeys.homeGrammar)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      await unmountScreen(tester);
    });
  }
}
