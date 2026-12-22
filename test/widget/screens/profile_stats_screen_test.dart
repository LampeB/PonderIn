import 'dart:convert';
import 'dart:math' as math;

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ponderin/core/errors/failure.dart';
import 'package:ponderin/core/theme/app_colors.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/data/repositories/progress_repository_impl.dart';
import 'package:ponderin/data/repositories/vocabulary_repository_impl.dart';
import 'package:ponderin/domain/entities/app_user.dart';
import 'package:ponderin/domain/entities/quiz_session.dart';
import 'package:ponderin/presentation/providers/quiz/quiz_provider.dart';
import 'package:ponderin/domain/entities/subscription_type.dart';
import 'package:ponderin/core/utils/fsrs_algorithm.dart';
import 'package:ponderin/domain/entities/variant_progress.dart';
import 'package:ponderin/presentation/providers/auth/auth_provider.dart'
    show accountsEnabledProvider;
import 'package:ponderin/presentation/providers/purchases/purchase_provider.dart';
import 'package:ponderin/presentation/providers/grammar/grammar_provider.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import 'package:ponderin/presentation/providers/notifications/notification_provider.dart'
    show notificationClockProvider;
import 'package:ponderin/presentation/providers/quiz/quiz_history_provider.dart';
import 'package:ponderin/presentation/providers/quiz/streak_provider.dart';
import 'package:ponderin/presentation/screens/home/v3_home_screen.dart';
import 'package:ponderin/presentation/widgets/frosted_box.dart';
import 'package:ponderin/presentation/screens/profile/profile_screen.dart';
import 'package:ponderin/presentation/screens/stats/stats_screen.dart';
import '../../helpers/fake_remote.dart';
import '../../helpers/pump_screen.dart';
import '../../helpers/local_owner.dart';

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

/// The texts of the profile card labelled [label], top to bottom.
Iterable<String> _profileCard(WidgetTester tester, String label) => tester
    .widgetList<Text>(
      find.descendant(
        of: find.ancestor(
          of: find.text(label),
          matching: find.byType(FrostedBox),
        ),
        matching: find.byType(Text),
      ),
    )
    .map((text) => text.data!);

/// The "Mastered words" figure on the profile, above its label.
String _profileMastered(WidgetTester tester) =>
    _profileCard(tester, 'profile.stat_mastered'.tr()).first;

/// The "Best streak" figure on the profile with its unit, above its label.
String _profileBestStreak(WidgetTester tester) {
  final label = 'profile.stat_best_streak'.tr();
  return _profileCard(tester, label).takeWhile((text) => text != label).join();
}

Future<void> _studyOn(AppDatabase db, String day) => db
    .into(db.quizStudyDaysTable)
    .insert(QuizStudyDaysTableCompanion.insert(userId: 'u', studyDate: day));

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
    Future<void> pump(
      WidgetTester tester, {
      bool premium = false,
      bool accounts = false,
      Stream<int>? mastered,
    }) {
      navigatedTo = null;
      return pumpScreen(
        tester,
        screen: const ProfileScreen(),
        overrides: [
          accountsEnabledProvider.overrideWithValue(accounts),
          ...signedInAs(
            _user(
              sub: premium ? SubscriptionType.premium : SubscriptionType.free,
            ),
          ),
          isPremiumProvider.overrideWithValue(premium),
          masteredWordsProvider.overrideWith(
            (ref) => mastered ?? Stream.value(0),
          ),
        ],
        routes: [stub('/stats'), stub('/settings'), stub('/notifications')],
      );
    }

    testWidgets('with accounts, shows the user identity, subscription and '
        'sign-out', (tester) async {
      await pump(tester, accounts: true);
      expect(
        find.byKey(const ValueKey(WidgetKeys.screenProfile)),
        findsOneWidget,
      );
      expect(find.text('Thomas'), findsWidgets);
      expect(find.text('profile.section_subscription'.tr()), findsOneWidget);
      expect(find.text('profile.section_account'.tr()), findsOneWidget);
      expect(
        find.byKey(const ValueKey(WidgetKeys.profileSignOut)),
        findsOneWidget,
      );
    });

    // OFF-12 (V1-06): the V1 local profile has no name, no subscription and
    // no sign-out, even if an old account row is still readable.
    testWidgets('V1 shows no identity, subscription or sign-out', (
      tester,
    ) async {
      await pump(tester);
      expect(
        find.byKey(const ValueKey(WidgetKeys.screenProfile)),
        findsOneWidget,
      );
      expect(find.text('Thomas'), findsNothing);
      expect(find.textContaining('@'), findsNothing);
      expect(find.text('?'), findsNothing);
      expect(find.byIcon(Icons.person_rounded), findsOneWidget);
      expect(find.text('profile.section_preferences'.tr()), findsOneWidget);
      for (final key in [
        'profile.section_subscription',
        'profile.upgrade_button',
        'profile.section_account',
        'profile.nav_signout',
      ]) {
        expect(find.text(key.tr()), findsNothing, reason: key);
      }
      expect(
        find.byKey(const ValueKey(WidgetKeys.profileSignOut)),
        findsNothing,
      );
    });

    // STAT-12: neither 0 nor the account's total (42 in _user).
    testWidgets('an unreadable mastered count shows a dash on the profile', (
      tester,
    ) async {
      await pump(tester, mastered: Stream.error(StateError('disk')));
      expect(_profileMastered(tester), '—');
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
    // The French interface the copy comes from: figures in French format
    // (no-break space before "%", narrow no-break space between thousands).
    setUp(() {
      final previousLocale = Intl.defaultLocale;
      Intl.defaultLocale = 'fr';
      addTearDown(() => Intl.defaultLocale = previousLocale);
    });

    Future<void> pump(
      WidgetTester tester, {
      List<QuizSession> sessions = const [],
      ({int sessions, int cards})? totals,
      int? mastered = 5,
      ThemeMode themeMode = ThemeMode.light,
    }) {
      return pumpScreen(
        tester,
        screen: const StatsScreen(),
        themeMode: themeMode,
        overrides: [
          ...signedInAs(_user()),
          masteredWordsProvider.overrideWith(
            (ref) => mastered == null
                ? Stream.error(StateError('disk'))
                : Stream.value(mastered),
          ),
          quizHistoryProvider.overrideWith((ref) async => sessions),
          statsTotalsProvider.overrideWith(
            (ref) async =>
                totals ??
                (
                  sessions: sessions.length,
                  cards: sessions.fold(0, (sum, s) => sum + s.cardCount),
                ),
          ),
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
      expect(inRow('Animaux', find.text('67\u00a0%')), findsOne);
      expect(inRow('Fruits', find.byIcon(Icons.mic_rounded)), findsOne);
      expect(
        inRow(
          'Fruits',
          find.textContaining('${'stats.session_dir_kr_to_fr'.tr()} · 4 '),
        ),
        findsOne,
      );
      expect(inRow('Fruits', find.text('25\u00a0%')), findsOne);
    });

    testWidgets('the summary counts every session and card and the mastered '
        'words', (tester) async {
      await pump(
        tester,
        sessions: [
          _session(total: 4),
          _session(id: 's2', total: 6),
          _session(id: 's3', total: 8),
        ],
        // The whole history, beyond the sessions listed (V1-13).
        totals: (sessions: 120, cards: 1500),
        mastered: 7,
      );
      // The value sits in the same small column as its label.
      Finder chip(String label, String value) => find.descendant(
        of: find
            .ancestor(of: find.text(label.tr()), matching: find.byType(Column))
            .first,
        matching: find.text(value),
      );
      expect(chip('stats.chip_sessions', '120'), findsOneWidget);
      expect(chip('stats.chip_cards', '1\u202f500'), findsOneWidget);
      // Not the latest session's own count (5 in _session).
      expect(chip('stats.chip_mastered', '7'), findsOneWidget);
    });

    testWidgets('an unreadable mastered count shows a dash, never the last '
        "session's count", (tester) async {
      await pump(tester, sessions: [_session()], mastered: null);
      final chip = find
          .ancestor(
            of: find.text('stats.chip_mastered'.tr()),
            matching: find.byType(Column),
          )
          .first;
      expect(
        find.descendant(of: chip, matching: find.text('—')),
        findsOneWidget,
      );
    });

    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('every summary figure and session score reads at 4.5:1 '
          'on its card (${mode.name} theme)', (tester) async {
        await pump(
          tester,
          themeMode: mode,
          sessions: [
            _session(correct: 3, total: 3), // 100 %
            _session(id: 's2', listName: 'Fruits', correct: 2, total: 3),
            _session(id: 's3', listName: 'Mer', correct: 1, total: 4),
          ],
        );
        // A card is the FrostedBox fill laid over the screen's ground.
        final dark = mode == ThemeMode.dark;
        final card = Color.alphaBlend(
          dark ? const Color(0x14FFFFFF) : const Color(0xF2FFFFFF),
          dark ? AppColors.paperDark : AppColors.paper,
        );
        double contrast(Color a, Color b) {
          final la = a.computeLuminance(), lb = b.computeLuminance();
          return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
        }

        final figures = [
          for (final text in [
            '100\u00a0%',
            '67\u00a0%',
            '25\u00a0%',
            '3',
            '10',
            '5',
          ]) ...[...tester.widgetList<Text>(find.text(text))],
          // The streak value carries its unit.
          ...tester.widgetList<Text>(
            find.text('stats.streak_value'.tr(namedArgs: {'count': '0'})),
          ),
        ];
        expect(figures.length, greaterThanOrEqualTo(7));
        for (final text in figures) {
          final color = text.style!.color!;
          expect(
            contrast(color, card),
            greaterThanOrEqualTo(4.5),
            reason: '"${text.data}" in $color',
          );
        }
      });
    }

    testWidgets('unreadable totals fall back to the listed sessions', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        screen: const StatsScreen(),
        overrides: [
          ...signedInAs(_user()),
          masteredWordsProvider.overrideWith((ref) => Stream.value(0)),
          quizHistoryProvider.overrideWith(
            (ref) async => [_session(total: 4), _session(id: 's2', total: 6)],
          ),
          statsTotalsProvider.overrideWith(
            (ref) async => throw StateError('disk'),
          ),
          masteredOverTimeProvider.overrideWith((ref) async => []),
        ],
      );
      Finder chip(String label, String value) => find.descendant(
        of: find
            .ancestor(of: find.text(label.tr()), matching: find.byType(Column))
            .first,
        matching: find.text(value),
      );
      expect(chip('stats.chip_sessions', '2'), findsOneWidget);
      expect(chip('stats.chip_cards', '10'), findsOneWidget);
    });

    testWidgets('an unreadable history shows a translated error, never the '
        'raw one (UI-02)', (tester) async {
      await pumpScreen(
        tester,
        screen: const StatsScreen(),
        overrides: [
          ...signedInAs(_user()),
          masteredWordsProvider.overrideWith((ref) => Stream.value(0)),
          quizHistoryProvider.overrideWith(
            (ref) async => throw StateError('disk'),
          ),
          masteredOverTimeProvider.overrideWith((ref) async => []),
        ],
      );
      expect(find.text('common.error'.tr()), findsOneWidget);
      expect(find.textContaining('disk'), findsNothing);
    });

    testWidgets('an empty history says there is no session yet', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('stats.sessions_empty'.tr()), findsOneWidget);
    });

    testWidgets('the mastered chart draws one point per session, in order', (
      tester,
    ) async {
      await pump(tester, sessions: [_session()]);
      final chart = tester.widget<LineChart>(find.byType(LineChart));
      expect(
        chart.data.lineBarsData.single.spots.map((spot) => (spot.x, spot.y)),
        [(0.0, 3.0), (1.0, 5.0)],
      );
      // Its dates read day/month in French (STAT-08).
      expect(find.text('1/7'), findsOneWidget);
      expect(find.text('2/7'), findsOneWidget);
    });
  });

  // STAT-03, STAT-12: "Mastered" is counted in the database, on Progress and
  // on the profile. Neither the last session's summary (2) nor the account's
  // total (42 in _user) may show once a list is reset or deleted.
  testWidgets('the mastered figure follows a reset list and a deleted list '
      'without a new session, on Progress and on the profile', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final vocabulary = VocabularyRepositoryImpl(
      db.vocabularyListDao,
      db.conceptDao,
      FakeRemote(),
      'u',
      db,
    );
    final progress = ProgressRepositoryImpl(
      db.progressDao,
      db.conceptDao,
      FakeRemote(),
      'u',
    );
    Future<String> listWithMasteredWord(String name, String a, String b) async {
      final list = (await vocabulary.createList(name: name)).valueOrNull!;
      final concept = (await vocabulary.addConceptWithVariants(
        listId: list.id,
        wordA: a,
        wordB: b,
      )).valueOrNull!;
      final variants = await db.conceptDao.getVariantsByConcept(concept.id);
      final fresh = (await progress.getProgress(
        variantId: variants.firstWhere((v) => v.langCode == 'fr').id,
        direction: QuizDirection.frToKo,
      )).valueOrNull!;
      await progress.updateProgress(
        fresh.copyWith(state: CardState.review, scheduledDays: 30, reps: 2),
      );
      return list.id;
    }

    final animals = await listWithMasteredWord('Animaux', 'chat', '고양이');
    final fruits = await listWithMasteredWord('Fruits', 'pomme', '사과');
    await db.quizSessionDao.insertSession(
      QuizSessionsTableCompanion.insert(
        id: 's1',
        userId: 'u',
        listId: Value(animals),
        listName: 'Animaux',
        mode: QuizMode.typing.name,
        direction: QuizDirectionChoice.frToKo.name,
        cardCount: 2,
        correctCount: 2,
        durationSeconds: 61,
        masteredWordCount: 2,
        completedAt: _now,
      ),
      studyDate: _now,
    );

    await pumpScreen(
      tester,
      screen: const ProfileScreen(),
      overrides: [
        ...signedInAs(_user()),
        isPremiumProvider.overrideWithValue(false),
        displayedStreakProvider.overrideWith((ref) => 5),
        appDatabaseProvider.overrideWithValue(db),
        progressRepositoryProvider.overrideWithValue(progress),
      ],
      routes: [GoRoute(path: '/stats', builder: (_, _) => const StatsScreen())],
    );
    // Reads the profile, which stays open, then opens Progress from it, reads
    // the figure there and comes back.
    Future<(String, String)> masteredShown() async {
      await tester.pumpAndSettle();
      final onProfile = _profileMastered(tester);
      final tile = find.byKey(const ValueKey(WidgetKeys.profileTileStats));
      await tester.ensureVisible(tile);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      final chip = find
          .ancestor(
            of: find.text('stats.chip_mastered'.tr()),
            matching: find.byType(Column),
          )
          .first;
      final value = tester
          .widgetList<Text>(
            find.descendant(of: chip, matching: find.byType(Text)),
          )
          .first
          .data!;
      await tester.tap(find.byTooltip('common.back'.tr()));
      await tester.pumpAndSettle();
      return (onProfile, value);
    }

    expect(await masteredShown(), ('2', '2'));
    expect((await progress.resetProgress(animals)).isSuccess, isTrue);
    expect(await masteredShown(), ('1', '1'));
    expect((await vocabulary.deleteList(fruits)).isSuccess, isTrue);
    expect(await masteredShown(), ('0', '0'));
    await unmountScreen(tester);
  });

  // STAT-08 (V1-13, fixed): the streak unit follows the interface language,
  // like the dates.
  for (final (locale, streak) in [('en', '5 d'), ('ko', '5일')]) {
    testWidgets('the streak and dates follow the $locale interface', (
      tester,
    ) async {
      final copy =
          jsonDecode(
                (await tester.runAsync(
                  () =>
                      rootBundle.loadString('assets/translations/$locale.json'),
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
      await pumpScreen(
        tester,
        screen: const StatsScreen(),
        overrides: [
          ...signedInAs(_user()),
          displayedStreakProvider.overrideWith((ref) => 5),
          masteredWordsProvider.overrideWith((ref) => Stream.value(0)),
          quizHistoryProvider.overrideWith((ref) async => [_session()]),
          statsTotalsProvider.overrideWith(
            (ref) async => (sessions: 1, cards: 3),
          ),
          masteredOverTimeProvider.overrideWith((ref) async => []),
        ],
      );
      expect(find.text(copy['stats.chip_streak'] as String), findsOneWidget);
      expect(find.text(streak), findsOneWidget);
      expect(find.text('5 j'), findsNothing);
      final months = (copy['date.months_short'] as String).split(',');
      expect(find.textContaining(months[6]), findsOneWidget);
      await unmountScreen(tester);

      // The profile's best streak uses the same unit.
      await pumpScreen(
        tester,
        screen: const ProfileScreen(),
        overrides: [
          masteredWordsProvider.overrideWith((ref) => Stream.value(0)),
          ...signedInAs(_user()),
          bestStreakProvider.overrideWith((ref) => Stream.value(5)),
          isPremiumProvider.overrideWithValue(false),
          displayedStreakProvider.overrideWith((ref) => 5),
        ],
      );
      expect(_profileBestStreak(tester), streak);
    });

    // STAT-08 (V1-13, fixed): numbers are grouped and percentages written
    // the way the interface language writes them.
    testWidgets('numbers and percentages follow the $locale interface', (
      tester,
    ) async {
      final copy =
          jsonDecode(
                (await tester.runAsync(
                  () =>
                      rootBundle.loadString('assets/translations/$locale.json'),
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
      // The interface language, as the screen reads it outside the app's
      // EasyLocalization (uiLocaleCode falls back to Intl's default locale).
      final previousLocale = Intl.defaultLocale;
      Intl.defaultLocale = locale;
      addTearDown(() => Intl.defaultLocale = previousLocale);
      await pumpScreen(
        tester,
        screen: const StatsScreen(),
        overrides: [
          ...signedInAs(_user()),
          displayedStreakProvider.overrideWith((ref) => 5),
          masteredWordsProvider.overrideWith((ref) => Stream.value(0)),
          quizHistoryProvider.overrideWith(
            (ref) async => [_session(correct: 1, total: 4)],
          ),
          statsTotalsProvider.overrideWith(
            (ref) async => (sessions: 1, cards: 1500),
          ),
          masteredOverTimeProvider.overrideWith(
            (ref) async => [
              (DateTime(2026, 7, 14), 3),
              (DateTime(2026, 7, 15), 5),
            ],
          ),
        ],
      );
      // The chart's dates read month/day in both languages.
      expect(find.text('7/14'), findsOneWidget);
      expect(find.text('14/7'), findsNothing);
      // Digit grouping, as English and Korean write it.
      expect(find.text('1,500'), findsOneWidget);
      expect(find.text('1500'), findsNothing);
      // No space before the percent sign in either language.
      await tester.scrollUntilVisible(find.text('25%'), 200);
      expect(find.text('25%'), findsOneWidget);
      expect(find.textContaining(' %'), findsNothing);
      expect(find.textContaining('\u00a0%'), findsNothing);
      await unmountScreen(tester);

      // The profile's mastered words use the same format.
      await pumpScreen(
        tester,
        screen: const ProfileScreen(),
        overrides: [
          ...signedInAs(_user()),
          isPremiumProvider.overrideWithValue(false),
          displayedStreakProvider.overrideWith((ref) => 5),
          masteredWordsProvider.overrideWith((ref) => Stream.value(1500)),
        ],
      );
      expect(_profileMastered(tester), '1,500');
    });
  }

  // STAT-09 (V1-12, fixed): Back returns to the profile when Progress was
  // pushed from it; as a root tab there is no Back to fail.
  group('Back from Progress', () {
    List<Override> overrides() => [
      ...signedInAs(_user()),
      isPremiumProvider.overrideWithValue(false),
      masteredWordsProvider.overrideWith((ref) => Stream.value(0)),
      quizHistoryProvider.overrideWith((ref) async => const []),
      masteredOverTimeProvider.overrideWith((ref) async => []),
      statsTotalsProvider.overrideWith((ref) async => (sessions: 0, cards: 0)),
    ];

    testWidgets('opened from the profile returns to the profile', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        screen: const ProfileScreen(),
        overrides: overrides(),
        routes: [
          GoRoute(path: '/stats', builder: (_, _) => const StatsScreen()),
        ],
      );
      final tile = find.byKey(const ValueKey(WidgetKeys.profileTileStats));
      await tester.ensureVisible(tile);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('common.back'.tr()));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey(WidgetKeys.screenProfile)), findsOne);

      // The system Back follows the same route.
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey(WidgetKeys.screenStats)), findsOne);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey(WidgetKeys.screenProfile)), findsOne);
    });

    testWidgets('opened as a tab has no Back and stays in the tab', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        screen: const StatsScreen(),
        overrides: overrides(),
      );
      expect(find.byTooltip('common.back'.tr()), findsNothing);
      expect(find.byType(BackButton), findsNothing);
      // The system Back has nothing to pop here: no routing error.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey(WidgetKeys.screenStats)), findsOne);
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
          ...signedInAs(_user(streak: 2)),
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
          masteredWordsProvider.overrideWith((ref) => Stream.value(0)),
          ...signedInAs(_user(streak: 2)),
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
          ...signedInAs(_user(streak: 2)),
          streakOf,
          masteredWordsProvider.overrideWith((ref) => Stream.value(0)),
          quizHistoryProvider.overrideWith((ref) async => const []),
          masteredOverTimeProvider.overrideWith((ref) async => const []),
          statsTotalsProvider.overrideWith(
            (ref) async => (sessions: 0, cards: 0),
          ),
        ],
      );
      expect(find.text('5 j'), findsOneWidget);
    });

    // STRK-07: the record comes from the study days kept on the device, not
    // from the account (a record of 12 days in _user below).
    Future<AppDatabase> pumpProfile(
      WidgetTester tester,
      List<String> studyDays,
    ) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      for (final day in studyDays) {
        await _studyOn(db, day);
      }
      await pumpScreen(
        tester,
        screen: const ProfileScreen(),
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          notificationClockProvider.overrideWithValue(
            () => DateTime(2026, 12, 22, 12),
          ),
          masteredWordsProvider.overrideWith((ref) => Stream.value(0)),
          ...signedInAs(_user(longest: 12)),
          isPremiumProvider.overrideWithValue(false),
        ],
      );
      return db;
    }

    testWidgets('the profile best streak is the longest run of study days, '
        'kept after a break', (tester) async {
      await pumpProfile(tester, [
        for (final day in ['11-27', '11-28', '11-29', '11-30', '12-01'])
          '2026-$day',
        '2026-12-20',
        '2026-12-21',
      ]);
      expect(_profileBestStreak(tester), '5 j');
      expect(find.text('2'), findsOneWidget); // the current streak
      await unmountScreen(tester);
    });

    testWidgets('the profile best streak grows with the current streak while '
        'the profile stays open', (tester) async {
      final db = await pumpProfile(tester, [
        '2026-12-15',
        '2026-12-16',
        '2026-12-20',
        '2026-12-21',
      ]);
      expect(_profileBestStreak(tester), '2 j');
      await _studyOn(db, '2026-12-22');
      await tester.pumpAndSettle();
      expect(_profileBestStreak(tester), '3 j');
      await unmountScreen(tester);
    });

    testWidgets('an unreadable best streak shows a dash on the profile', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        screen: const ProfileScreen(),
        overrides: [
          bestStreakProvider.overrideWith(
            (ref) => Stream.error(StateError('disk')),
          ),
          masteredWordsProvider.overrideWith((ref) => Stream.value(0)),
          ...signedInAs(_user(longest: 12)),
          isPremiumProvider.overrideWithValue(false),
          displayedStreakProvider.overrideWith((ref) => 5),
        ],
      );
      expect(_profileBestStreak(tester), '—');
    });
  });
}
