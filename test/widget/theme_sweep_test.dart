// ignore_for_file: invalid_use_of_internal_member
import 'package:audioplayers/audioplayers.dart' show PlayerState;
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ponderin/core/errors/failure.dart';
import 'package:ponderin/core/stt_simulator.dart';
import 'package:ponderin/core/theme/pond_palette.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/data/datasources/remote/social_remote_datasource.dart';
import 'package:ponderin/data/repositories/vocabulary_repository_impl.dart';
import 'package:ponderin/domain/entities/app_user.dart';
import 'package:ponderin/domain/entities/friendship.dart';
import 'package:ponderin/domain/entities/leaderboard_entry.dart';
import 'package:ponderin/domain/entities/subscription_type.dart';
import 'package:ponderin/domain/entities/variant_progress.dart';
import 'package:ponderin/domain/repositories/auth_repository.dart';
import 'package:ponderin/domain/repositories/progress_repository.dart';
import 'package:ponderin/domain/repositories/social_repository.dart';
import 'package:ponderin/domain/usecases/quiz/get_due_cards_usecase.dart';
import 'package:ponderin/presentation/providers/audio/audio_provider.dart';
import 'package:ponderin/presentation/providers/auth/auth_provider.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import 'package:ponderin/presentation/providers/notifications/notification_provider.dart';
import 'package:ponderin/presentation/providers/purchases/purchase_provider.dart';
import 'package:ponderin/presentation/providers/quiz/quiz_history_provider.dart';
import 'package:ponderin/presentation/providers/quiz/quiz_provider.dart';
import 'package:ponderin/presentation/providers/social/social_provider.dart';
import 'package:ponderin/presentation/screens/lists/list_detail_screen.dart';
import 'package:ponderin/presentation/screens/lists/lists_screen.dart';
import 'package:ponderin/presentation/screens/notifications/notification_settings_screen.dart';
import 'package:ponderin/presentation/screens/onboarding/auth_screen.dart';
import 'package:ponderin/presentation/screens/onboarding/welcome_screen.dart';
import 'package:ponderin/presentation/screens/profile/profile_screen.dart';
import 'package:ponderin/presentation/screens/quiz/quiz_screen.dart';
import 'package:ponderin/presentation/screens/settings/voice_settings_screen.dart';
import 'package:ponderin/presentation/screens/social/social_screen.dart';
import 'package:ponderin/presentation/screens/sessions/sessions_screen.dart';
import 'package:ponderin/presentation/widgets/app_shell.dart';
import 'package:ponderin/presentation/widgets/pond_water.dart';
import 'package:ponderin/services/audio/audio_player_service.dart';
import 'package:ponderin/services/notifications/notification_service.dart';
import '../helpers/fake_remote.dart';
import '../helpers/pump_screen.dart';

/// Theme sweep — the app-wide theming task's acceptance check, automated:
/// every screen is pumped in BOTH light and dark mode. A screen fails if it
/// throws (per-theme layout errors) or if its effective scaffold background
/// doesn't follow the theme (hardcoded light-on-dark or vice versa).

final _now = DateTime(2026, 7, 4);

AppUser _user() => AppUser(
  id: 'u',
  email: 't@t.fr',
  username: 'thomas',
  currentStreak: 3,
  subscriptionType: SubscriptionType.free,
  createdAt: _now,
);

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

class _FakeAuthNotifier extends AuthNotifier {
  @override
  Future<AppUser?> build() async => null;
  @override
  Future<void> reloadProfile() async {}
}

class _FakeNotifSettings extends NotificationSettingsNotifier {
  @override
  StudyNotifSettings build() => const StudyNotifSettings();
  @override
  Future<void> maybeScheduleStreakWarning(int streakDays) async {}
}

class _FakeNotifService implements NotificationService {
  // The approximate-reminders notice is part of the screen swept.
  @override
  Future<bool> exactAlarmsAllowed() async => false;
  @override
  Future<void> cancelStreakWarning() async {}
  @override
  Future<void> scheduleDailyReminder({
    int hour = 9,
    int minute = 0,
    Locale? locale,
  }) async {}
  @override
  Future<void> cancelDailyReminder() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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

class _FakeSocialRepo implements SocialRepository {
  @override
  Stream<List<Friendship>> watchFriends() => Stream.value(const []);
  @override
  Stream<List<FriendRequest>> watchPendingRequests() => Stream.value(const []);
  @override
  Future<Result<List<LeaderboardEntry>>> getLeaderboard({
    required LeaderboardPeriod period,
    int limit = 100,
    bool friendsOnly = false,
  }) async => const Success([]);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSocialRemote implements SocialRemoteDataSource {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _EmptyProgressRepo implements ProgressRepository {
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
  }) async => const Success([]);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// One entry per screen: how to build it and whether pumpAndSettle is safe
/// (screens with perpetual animations need fixed pumps).
class _ScreenSpec {
  const _ScreenSpec(this.name, this.build, {this.settle = true});
  final String name;
  final Widget Function() build;
  final bool settle;
}

void main() {
  setUpAll(initTestLocalization);

  late AppDatabase db;
  late VocabularyRepositoryImpl vocabRepo;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SttSimulator.mode = SttSimulator.correct;
    db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    vocabRepo = VocabularyRepositoryImpl(
      db.vocabularyListDao,
      db.conceptDao,
      FakeRemote(),
      'u',
      db,
    );
  });
  tearDown(() => SttSimulator.mode = '');

  List<Override> overrides() => [
    currentUserProvider.overrideWithValue(_user()),
    authStateProvider.overrideWith(_FakeAuthNotifier.new),
    authRepositoryProvider.overrideWithValue(_FakeAuthRepo()),
    isPremiumProvider.overrideWithValue(false),
    vocabularyRepositoryProvider.overrideWithValue(vocabRepo),
    appDatabaseProvider.overrideWithValue(db),
    vocabularyRemoteProvider.overrideWithValue(FakeRemote()),
    progressRepositoryProvider.overrideWithValue(_EmptyProgressRepo()),
    getDueCardsUseCaseProvider.overrideWithValue(
      GetDueCardsUseCase(_EmptyProgressRepo()),
    ),
    audioPlayerServiceProvider.overrideWithValue(_NoopAudio()),
    notificationSettingsProvider.overrideWith(_FakeNotifSettings.new),
    notificationServiceProvider.overrideWithValue(_FakeNotifService()),
    socialRepositoryProvider.overrideWithValue(_FakeSocialRepo()),
    socialRemoteDataSourceProvider.overrideWithValue(_FakeSocialRemote()),
    syncOnLoginProvider.overrideWith((ref) async {}),
    myListsProvider.overrideWith((ref) => Stream.value(const [])),
    dueCountProvider.overrideWith((ref) => Stream.value(0)),
    quizHistoryProvider.overrideWith((ref) async => const []),
    masteredOverTimeProvider.overrideWith((ref) async => const []),
    masteredWordsProvider.overrideWith((ref) => Stream.value(0)),
    statsTotalsProvider.overrideWith(
      (ref) async => (sessions: 0, cards: 0, correct: 0),
    ),
    connectivityStreamProvider.overrideWith(
      (ref) => Stream.value([ConnectivityResult.wifi]),
    ),
  ];

  final specs = <_ScreenSpec>[
    _ScreenSpec('ListsScreen', () => const ListsScreen()),
    _ScreenSpec(
      'ListDetailScreen',
      () => const ListDetailScreen(listId: 'missing'),
    ),
    _ScreenSpec('VoiceSettingsScreen', () => const VoiceSettingsScreen()),
    _ScreenSpec(
      'NotificationSettingsScreen',
      () => const NotificationSettingsScreen(),
    ),
    _ScreenSpec('ProfileScreen', () => const ProfileScreen()),
    _ScreenSpec('SessionsScreen', () => const SessionsScreen()),
    _ScreenSpec('SocialScreen', () => const SocialScreen()),
    _ScreenSpec('AuthScreen', () => const AuthScreen()),
    _ScreenSpec('WelcomeScreen', () => const WelcomeScreen(), settle: false),
    _ScreenSpec(
      'QuizScreen (summary state)',
      () => const QuizScreen(
        args: QuizArgs(
          listId: 'l',
          mode: QuizMode.flashcard,
          direction: QuizDirectionChoice.frToKo,
          cardLimit: 1,
        ),
      ),
      settle: false,
    ),
    _ScreenSpec(
      'AppShell',
      () => const AppShell(child: SizedBox()),
      settle: false,
    ),
  ];

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    final isDark = mode == ThemeMode.dark;
    group('${mode.name} mode', () {
      for (final spec in specs) {
        testWidgets('${spec.name} renders and follows the theme', (
          tester,
        ) async {
          await pumpScreen(
            tester,
            screen: spec.build(),
            overrides: overrides(),
            settle: spec.settle,
            themeMode: mode,
          );
          if (!spec.settle) {
            await tester.pump(const Duration(milliseconds: 300));
          }

          // Effective background of the first Scaffold must match the theme.
          final scaffoldFinder = find.byType(Scaffold).first;
          final scaffold = tester.widget<Scaffold>(scaffoldFinder);
          // On the pond, the Scaffold is transparent over the water.
          final onPond = find
              .ancestor(of: scaffoldFinder, matching: find.byType(PondWater))
              .evaluate()
              .isNotEmpty;
          final bg = onPond
              ? PondPalette.of(tester.element(scaffoldFinder)).water.first
              : scaffold.backgroundColor ??
                    Theme.of(
                      tester.element(scaffoldFinder),
                    ).scaffoldBackgroundColor;
          final luminance = bg.computeLuminance();
          expect(
            isDark ? luminance < 0.5 : luminance > 0.5,
            isTrue,
            reason:
                '${spec.name} in ${mode.name} mode has scaffold '
                'background $bg (luminance ${luminance.toStringAsFixed(2)}) — '
                'not following the theme',
          );
          await unmountScreen(tester);
        });
      }
    });
  }
}
