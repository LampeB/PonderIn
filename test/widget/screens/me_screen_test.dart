import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ponderin/core/errors/failure.dart';
import 'package:ponderin/core/utils/fsrs_algorithm.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/data/repositories/progress_repository_impl.dart';
import 'package:ponderin/data/repositories/vocabulary_repository_impl.dart';
import 'package:ponderin/domain/entities/app_user.dart';
import 'package:ponderin/domain/entities/variant_progress.dart';
import 'package:ponderin/presentation/providers/auth/auth_provider.dart';
import 'package:ponderin/presentation/providers/grammar/grammar_provider.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import 'package:ponderin/presentation/providers/notifications/notification_provider.dart';
import 'package:ponderin/presentation/providers/profile/local_profile_provider.dart';
import 'package:ponderin/presentation/providers/quiz/quiz_provider.dart';
import 'package:ponderin/presentation/providers/quiz/streak_provider.dart';
import 'package:ponderin/presentation/providers/settings/default_pair_provider.dart';
import 'package:ponderin/presentation/providers/settings/pond_settings_provider.dart';
import 'package:ponderin/presentation/providers/settings/settings_provider.dart';
import 'package:ponderin/presentation/screens/home/today_screen.dart';
import 'package:ponderin/presentation/screens/profile/profile_screen.dart';
import 'package:ponderin/presentation/screens/sessions/sessions_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_remote.dart';
import '../../helpers/pump_screen.dart';

/// Me: its figures, its settings, and what only accounts add.

class _FakeAuth extends AuthNotifier {
  bool signedOut = false;

  @override
  Future<AppUser?> build() async => null;

  @override
  Future<void> signOut() async => signedOut = true;
}

class _FakeReminders extends NotificationSettingsNotifier {
  _FakeReminders({this.daily = true, this.streakWarning = true});

  final bool daily;
  final bool streakWarning;

  @override
  StudyNotifSettings build() => StudyNotifSettings(
    dailyReminderEnabled: daily,
    streakWarningEnabled: streakWarning,
    reminderHour: 7,
    reminderMinute: 5,
  );
}

Finder _key(String key) => find.byKey(ValueKey(key));

Finder _in(String key, Finder finder) =>
    find.descendant(of: _key(key), matching: finder);

/// The figure under its name, then the name itself.
(String, String) _figure(WidgetTester tester, String name) {
  final texts = tester
      .widgetList<Text>(_in(WidgetKeys.profileFigure(name), find.byType(Text)))
      .map((text) => text.data!)
      .toList();
  return (texts.first, texts.last);
}

String _best(WidgetTester tester) =>
    tester.widget<Text>(_key(WidgetKeys.profileBestStreak)).data!;

Future<void> _studyOn(AppDatabase db, String day) => db
    .into(db.quizStudyDaysTable)
    .insert(QuizStudyDaysTableCompanion.insert(userId: 'u', studyDate: day));

void main() {
  setUpAll(initTestLocalization);

  late _FakeAuth auth;
  String? opened;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    auth = _FakeAuth();
    opened = null;
    final previousLocale = Intl.defaultLocale;
    Intl.defaultLocale = 'fr';
    addTearDown(() => Intl.defaultLocale = previousLocale);
  });

  Future<void> pump(
    WidgetTester tester, {
    bool accounts = false,
    bool daily = true,
    bool streakWarning = true,
    Stream<({int known, int total})>? words,
    int streak = 5,
    Stream<int>? best,
    AppDatabase? db,
    List<Override> overrides = const [],
  }) => pumpScreen(
    tester,
    screen: const ProfileScreen(),
    overrides: [
      accountsEnabledProvider.overrideWithValue(accounts),
      authStateProvider.overrideWith(() => auth),
      localOwnerIdProvider.overrideWithValue('u'),
      currentUserProvider.overrideWithValue(
        AppUser(
          id: 'u',
          email: 't@t.fr',
          username: 'sora',
          displayName: 'Sora',
          currentStreak: 40,
          longestStreak: 41,
          totalWordsMastered: 42,
          createdAt: DateTime(2026),
        ),
      ),
      notificationSettingsProvider.overrideWith(
        () => _FakeReminders(daily: daily, streakWarning: streakWarning),
      ),
      if (db == null) ...[
        knownWordsProvider.overrideWith(
          (ref, pair) => words ?? Stream.value((known: 12, total: 30)),
        ),
        ruleStatusesProvider.overrideWith((ref, lang) async => const []),
        displayedStreakProvider.overrideWith((ref) => streak),
        bestStreakProvider.overrideWith((ref) => best ?? Stream.value(9)),
      ] else
        appDatabaseProvider.overrideWithValue(db),
      ...overrides,
    ],
    routes: [
      for (final path in ['/sessions', '/notifications', '/voice', '/welcome'])
        GoRoute(
          path: path,
          pageBuilder: (_, _) {
            opened = path;
            return const MaterialPage<void>(child: Scaffold());
          },
        ),
    ],
  );

  ProviderContainer container(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(ProfileScreen)));

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  group('figures', () {
    testWidgets('show the words and rules known, the days in a row and the '
        'longest streak', (tester) async {
      await pump(tester);
      expect(_figure(tester, 'me.words_known'), ('12', 'mots connus'));
      expect(_figure(tester, 'me.rules_known'), ('0', 'règles connues'));
      expect(_figure(tester, 'me.streak'), ('5', 'jours d’affilée'));
      expect(_best(tester), 'Plus longue série : 9 jours');
    });

    testWidgets('are named in the singular for one', (tester) async {
      await pump(
        tester,
        words: Stream.value((known: 1, total: 30)),
        streak: 1,
        best: Stream.value(1),
      );
      expect(_figure(tester, 'me.words_known'), ('1', 'mot connu'));
      expect(_figure(tester, 'me.streak'), ('1', 'jour d’affilée'));
      expect(_best(tester), 'Plus longue série : 1 jour');
    });

    // Neither 0 nor the account's totals.
    testWidgets('that cannot be read are a dash', (tester) async {
      await pump(
        tester,
        words: Stream.error(StateError('disk')),
        best: Stream.error(StateError('disk')),
        overrides: [
          ruleStatusesProvider.overrideWith(
            (ref, lang) async => throw StateError('disk'),
          ),
        ],
      );
      expect(_figure(tester, 'me.words_known').$1, '—');
      expect(_figure(tester, 'me.rules_known').$1, '—');
      expect(_best(tester), 'Plus longue série : — jours');
    });

    for (final (locale, words, best) in [
      ('en', 'words known', 'Longest streak: 1,500 days'),
      ('ko', '아는 단어', '최장 연속 학습: 1,500일'),
    ]) {
      testWidgets('follow the $locale interface', (tester) async {
        final copy = (await tester.runAsync(
          () => rootBundle.loadString('assets/translations/$locale.json'),
        ))!;
        loadTestLocalization(locale, jsonDecode(copy) as Map<String, dynamic>);
        addTearDown(initTestLocalization);
        Intl.defaultLocale = locale;
        await pump(
          tester,
          words: Stream.value((known: 1200, total: 3000)),
          best: Stream.value(1500),
        );
        expect(_figure(tester, 'me.words_known'), ('1,200', words));
        expect(_best(tester), best);
      });
    }

    testWidgets('Today and Me show the same streak', (tester) async {
      await pumpScreen(
        tester,
        settle: false,
        screen: const TodayScreen(),
        overrides: [
          localOwnerIdProvider.overrideWithValue('u'),
          displayedStreakProvider.overrideWith((ref) => 5),
          myListsProvider.overrideWith((ref) => Stream.value([])),
          dueCountForPairProvider.overrideWith((ref, pair) => Stream.value(0)),
          knownWordsProvider.overrideWith(
            (ref, pair) => Stream.value((known: 0, total: 0)),
          ),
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
      await pump(tester);
      expect(_figure(tester, 'me.streak').$1, '5');
    });

    // STRK-07: the record comes from the study days kept on the device, not
    // from the account (41 days in pump).
    testWidgets('the longest streak is the longest run of study days, kept '
        'after a break, and grows with the current one', (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      for (final day in ['12-01', '12-02', '12-20', '12-21']) {
        await _studyOn(db, '2026-$day');
      }
      await pump(
        tester,
        db: db,
        overrides: [
          ruleStatusesProvider.overrideWith((ref, lang) async => const []),
          notificationClockProvider.overrideWithValue(
            () => DateTime(2026, 12, 22, 12),
          ),
        ],
      );
      expect(_figure(tester, 'me.streak').$1, '2');
      expect(_best(tester), 'Plus longue série : 2 jours');
      await _studyOn(db, '2026-12-22');
      await tester.pumpAndSettle();
      expect(_figure(tester, 'me.streak').$1, '3');
      expect(_best(tester), 'Plus longue série : 3 jours');
      await unmountScreen(tester);
    });
  });

  // STAT-03, STAT-12: counted in the database. Neither the last session's
  // summary (2) nor the account's total (42) may show once a list is reset or
  // deleted.
  testWidgets('the words known and mastered follow a reset list and a deleted '
      'list without a new session', (tester) async {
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
        completedAt: DateTime(2026, 7, 3),
      ),
      studyDate: DateTime(2026, 7, 3),
    );
    await pumpScreen(
      tester,
      screen: const ProfileScreen(),
      overrides: [
        localOwnerIdProvider.overrideWithValue('u'),
        displayedStreakProvider.overrideWith((ref) => 5),
        ruleStatusesProvider.overrideWith((ref, lang) async => const []),
        notificationSettingsProvider.overrideWith(_FakeReminders.new),
        appDatabaseProvider.overrideWithValue(db),
        progressRepositoryProvider.overrideWithValue(progress),
      ],
      routes: [
        GoRoute(path: '/sessions', builder: (_, _) => const SessionsScreen()),
      ],
    );
    // On Me, which stays open, then on My sessions opened from it, and back.
    Future<(String, bool)> shown(String count) async {
      await tester.pumpAndSettle();
      final onMe = _figure(tester, 'me.words_known').$1;
      await tap(tester, _key(WidgetKeys.profileTileSessions));
      final mastered = _in(
        WidgetKeys.sessionsMastered,
        find.text(count),
      ).evaluate().isNotEmpty;
      await tap(tester, find.byTooltip('common.back'.tr()));
      return (onMe, mastered);
    }

    expect(await shown('2'), ('2', true));
    expect((await progress.resetProgress(animals)).isSuccess, isTrue);
    expect(await shown('1'), ('1', true));
    expect((await vocabulary.deleteList(fruits)).isSuccess, isTrue);
    expect(await shown('0'), ('0', true));
    await unmountScreen(tester);
  });

  group('learning', () {
    for (final (key, path) in [
      (WidgetKeys.profileTileSessions, '/sessions'),
      (WidgetKeys.profileTileNotifications, '/notifications'),
      (WidgetKeys.profileTileVoice, '/voice'),
    ]) {
      testWidgets('$key opens $path', (tester) async {
        await pump(tester);
        await tap(tester, _key(key));
        expect(opened, path);
      });
    }

    // STAT-09: Back returns to Me, by the button and by the system.
    testWidgets('My sessions opened from Me returns to Me', (tester) async {
      await pumpScreen(
        tester,
        screen: const ProfileScreen(),
        overrides: [
          localOwnerIdProvider.overrideWithValue(null),
          displayedStreakProvider.overrideWith((ref) => 0),
          bestStreakProvider.overrideWith((ref) => Stream.value(0)),
          ruleStatusesProvider.overrideWith((ref, lang) async => const []),
          notificationSettingsProvider.overrideWith(_FakeReminders.new),
        ],
        routes: [
          GoRoute(path: '/sessions', builder: (_, _) => const SessionsScreen()),
        ],
      );
      for (final back in [
        () => tester.tap(find.byTooltip('common.back'.tr())),
        () => tester.binding.handlePopRoute(),
      ]) {
        await tap(tester, _key(WidgetKeys.profileTileSessions));
        expect(_key(WidgetKeys.screenSessions), findsOne);
        await back();
        await tester.pumpAndSettle();
        expect(_key(WidgetKeys.screenProfile), findsOne);
      }
    });

    testWidgets('the row of the reminders says when, or that there is none', (
      tester,
    ) async {
      await pump(tester);
      expect(
        _in(WidgetKeys.profileTileNotifications, find.text('07:05')),
        findsOne,
      );
      await unmountScreen(tester);
      // The streak warning alone still comes, at 20:00.
      await pump(tester, daily: false);
      expect(
        _in(WidgetKeys.profileTileNotifications, find.text('20:00')),
        findsOne,
      );
      await unmountScreen(tester);
      await pump(tester, daily: false, streakWarning: false);
      expect(
        _in(
          WidgetKeys.profileTileNotifications,
          find.text('me.reminder_off'.tr()),
        ),
        findsOne,
      );
    });

    testWidgets('the languages change from Me', (tester) async {
      await pump(tester);
      expect(
        _in(WidgetKeys.profilePair, find.text('Français → 한국어')),
        findsOne,
      );
      await tap(tester, _key(WidgetKeys.profilePair));
      await tap(tester, _key(WidgetKeys.homePair('ko', 'fr')));
      expect(container(tester).read(defaultPairProvider), ('ko', 'fr'));
      expect(
        _in(WidgetKeys.profilePair, find.text('한국어 → Français')),
        findsOne,
      );
    });

    testWidgets('the size of a stack is chosen and kept', (tester) async {
      await pump(tester);
      expect(
        _in(WidgetKeys.profileStackSize, find.text('20 cartes')),
        findsOne,
      );
      await tap(tester, _key(WidgetKeys.profileStackSize));
      await tap(tester, _key(WidgetKeys.stackSize(50)));
      expect(
        _in(WidgetKeys.profileStackSize, find.text('50 cartes')),
        findsOne,
      );
      expect(container(tester).read(stackSizeProvider), 50);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('settings_stack_size'), 50);
    });
  });

  group('display', () {
    testWidgets('each theme applies', (tester) async {
      await pump(tester);
      for (final (label, mode) in [
        ('Sombre', ThemeMode.dark),
        ('Clair', ThemeMode.light),
        ('Auto', ThemeMode.system),
      ]) {
        await tap(tester, find.text(label));
        expect(container(tester).read(themeModeProvider), mode);
      }
    });

    testWidgets('the ripples turn off, and stay off', (tester) async {
      await pump(tester);
      expect(container(tester).read(ripplesProvider), isTrue);
      await tap(tester, _key(WidgetKeys.profileRipples));
      expect(container(tester).read(ripplesProvider), isFalse);
      await unmountScreen(tester);
      await pump(tester);
      expect(container(tester).read(ripplesProvider), isFalse);
    });
  });

  group('accounts', () {
    testWidgets('with accounts, Me shows the name and the sign-out', (
      tester,
    ) async {
      await pump(tester, accounts: true);
      expect(find.text('Sora'), findsOneWidget);
      expect(find.text('@sora'), findsOneWidget);
      expect(_key(WidgetKeys.profileSignOut), findsOneWidget);
    });

    // OFF-12, SETG-11 (V1-06), even if an old account row is still readable.
    testWidgets('V1 has no name, subscription or sign-out', (tester) async {
      await pump(tester);
      expect(find.text('me.title'.tr()), findsOneWidget);
      expect(find.text('Sora'), findsNothing);
      expect(find.textContaining('@'), findsNothing);
      expect(find.textContaining('Premium'), findsNothing);
      expect(_key(WidgetKeys.profileSignOut), findsNothing);
    });

    for (final confirmed in [false, true]) {
      testWidgets(
        'sign-out ${confirmed ? 'confirmed signs out' : 'cancelled keeps all'}',
        (tester) async {
          await pump(tester, accounts: true);
          await tap(tester, _key(WidgetKeys.profileSignOut));
          expect(find.text('profile.signout_dialog_title'.tr()), findsOne);
          await tap(
            tester,
            confirmed
                ? _key(WidgetKeys.signOutConfirm)
                : find.text('common.cancel'.tr()),
          );
          expect(auth.signedOut, confirmed);
          expect(opened, confirmed ? '/welcome' : null);
        },
      );
    }

    testWidgets('shows the STT laboratory only with diagnostics opt-in', (
      tester,
    ) async {
      const optedIn = bool.fromEnvironment('STT_DIAGNOSTICS');
      await pump(tester);
      expect(
        find.text('Laboratoire STT'),
        optedIn ? findsOneWidget : findsNothing,
      );
    });
  });
}
