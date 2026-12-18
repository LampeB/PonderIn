import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import 'package:ponderin/app.dart';
import 'package:ponderin/core/errors/failure.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/domain/entities/app_user.dart';
import 'package:ponderin/domain/entities/subscription_type.dart';
import 'package:ponderin/presentation/providers/auth/auth_provider.dart';
import 'package:ponderin/presentation/providers/profile/local_profile_provider.dart';
import 'package:ponderin/presentation/providers/grammar/grammar_provider.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import 'package:ponderin/presentation/providers/notifications/notification_provider.dart';
import 'package:ponderin/presentation/providers/purchases/purchase_provider.dart';
import 'package:ponderin/presentation/screens/home/v3_home_screen.dart';
import 'package:ponderin/presentation/screens/onboarding/auth_screen.dart';
import 'package:ponderin/presentation/screens/onboarding/welcome_screen.dart';
import 'package:ponderin/presentation/widgets/app_shell.dart';
import 'package:ponderin/services/notifications/notification_service.dart';

import '../../helpers/pump_screen.dart';
import '../../helpers/fake_remote.dart';
import '../../helpers/rendered_text_contrast.dart';

class _BundledTranslations extends AssetLoader {
  const _BundledTranslations(this.translations);

  final Map<String, Map<String, dynamic>> translations;

  @override
  Future<Map<String, dynamic>?> load(String path, Locale locale) async =>
      translations[locale.languageCode];
}

class _Profile extends AuthNotifier {
  final ready = Completer<AppUser>();

  @override
  Future<AppUser?> build() => ready.future;
}

class _Reminders implements NotificationService {
  final daily = <(int, int, String?)>[];
  final warnings = <(int, String?)>[];
  int cancelledWarnings = 0;

  @override
  Future<void> scheduleDailyReminder({
    int hour = 9,
    int minute = 0,
    Locale? locale,
  }) async {
    daily.add((hour, minute, locale?.languageCode));
  }

  @override
  Future<void> scheduleStreakWarning(int streakDays, {Locale? locale}) async {
    warnings.add((streakDays, locale?.languageCode));
  }

  @override
  Future<void> cancelStreakWarning() async => cancelledWarnings++;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> _session(String accessToken) => {
  'access_token': accessToken,
  'refresh_token': 'local-refresh-token',
  'token_type': 'bearer',
  'user': {'id': 'learner', 'created_at': '2026-01-01T00:00:00Z'},
};

Future<void> _pumpApp(
  WidgetTester tester, {
  required _Reminders reminders,
  _Profile? profile,
  http.Client? httpClient,
  FakeRemote? vocabularyRemote,
  bool? premium,
  bool restoreSession = true,
  String? initialLink,
  String? pkceVerifier,
  DateTime? reminderToday,
  List<String> learnerStudyDays = const [],
}) async {
  useFallbackFontsForContrast();
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = const Size(1080, 2340);
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    'notif_daily_enabled': true,
    'notif_hour': 17,
    'notif_minute': 35,
    'notif_streak_enabled': true,
    'supabase.auth.token-code-verifier': ?pkceVerifier,
  });

  final messenger = tester.binding.defaultBinaryMessenger;
  for (final name in [
    'com.llfbandit.app_links/messages',
    'com.llfbandit.app_links/events',
  ]) {
    final channel = MethodChannel(name);
    messenger.setMockMethodCallHandler(channel, (call) async {
      return call.method == 'getInitialLink' ? initialLink : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }
  final translations = <String, Map<String, dynamic>>{};
  await tester.runAsync(() async {
    await EasyLocalization.ensureInitialized();
    for (final code in ['fr', 'ko']) {
      translations[code] =
          jsonDecode(
                await rootBundle.loadString('assets/translations/$code.json'),
              )
              as Map<String, dynamic>;
    }
    await sb.Supabase.initialize(
      url: 'https://invalid.example.test',
      publishableKey: 'widget-test',
      httpClient: httpClient,
      authOptions: appAuthClientOptions.copyWith(
        autoRefreshToken: false,
        localStorage: const sb.EmptyLocalStorage(),
      ),
    );
    if (restoreSession) {
      await sb.Supabase.instance.client.auth.setInitialSession(
        jsonEncode(_session('local-test-session')),
      );
    }
  });
  addTearDown(sb.Supabase.instance.dispose);
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  addTearDown(db.close);
  // The study days kept on the device: since V1-04 the streak to protect
  // comes from them only, not from the server profile.
  await tester.runAsync(() async {
    for (final day in learnerStudyDays) {
      await db
          .into(db.quizStudyDaysTable)
          .insert(
            QuizStudyDaysTableCompanion.insert(
              userId: 'learner',
              studyDate: day,
            ),
          );
    }
  });
  await tester.pumpWidget(
    EasyLocalization(
      supportedLocales: const [Locale('fr'), Locale('ko')],
      fallbackLocale: const Locale('fr'),
      startLocale: const Locale('fr'),
      path: 'assets/translations',
      assetLoader: _BundledTranslations(translations),
      saveLocale: false,
      child: ProviderScope(
        overrides: [
          // These tests cover the account code (V2): accounts on.
          accountsEnabledProvider.overrideWithValue(true),
          // The local owner follows the account, as for an adopted profile.
          localOwnerIdProvider.overrideWith(
            (ref) => ref.watch(currentUserProvider)?.id,
          ),
          appDatabaseProvider.overrideWithValue(db),
          if (vocabularyRemote != null)
            vocabularyRemoteProvider.overrideWithValue(vocabularyRemote),
          if (premium != null) isPremiumProvider.overrideWithValue(premium),
          if (profile != null) authStateProvider.overrideWith(() => profile),
          notificationServiceProvider.overrideWithValue(reminders),
          if (reminderToday != null)
            notificationClockProvider.overrideWithValue(() => reminderToday),
          seedStarterListsProvider.overrideWith((ref) async {}),
          myListsProvider.overrideWith((ref) => Stream.value([])),
          dueCountForPairProvider.overrideWith((ref, pair) => Stream.value(0)),
          grammarRulesProvider.overrideWith((_, _) async => const []),
          grammarProgressProvider.overrideWith((_) => Stream.value(const {})),
          pushOnReconnectProvider.overrideWith((ref) {}),
          connectivityStreamProvider.overrideWith(
            (ref) => Stream.value([ConnectivityResult.wifi]),
          ),
        ],
        child: const PonderInApp(),
      ),
    ),
  );
  await tester.pump();
}

Future<void> _pumpUntil(WidgetTester tester, bool Function() ready) async {
  for (var i = 0; i < 20 && !ready(); i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _unmountApp(WidgetTester tester) async {
  await unmountScreen(tester);
  // AppLinks resets its singleton stream only after its native cancel and
  // broadcast-controller close complete across the test's two async zones.
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pump();
}

Future<Finder> _expectHome(WidgetTester tester) async {
  final home = find.byType(V3HomeScreen);
  await _pumpUntil(tester, () => home.evaluate().isNotEmpty);
  expect(home, findsOneWidget);
  expect(GoRouterState.of(tester.element(home)).uri.path, '/home');
  return home;
}

Future<void> _deliverLink(WidgetTester tester, String uri) =>
    tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'com.llfbandit.app_links/events',
      const StandardMethodCodec().encodeSuccessEnvelope(uri),
      (_) {},
    );

http.Response _json(http.Request request, Object data, [int status = 200]) =>
    http.Response(
      jsonEncode(data),
      status,
      request: request,
      headers: {
        'content-type': 'application/json',
        'x-supabase-api-version': '2024-01-01',
      },
    );

class _SharedLink extends FakeRemote {
  @override
  Future<Result<Map<String, dynamic>?>> fetchPublicListByToken(
    String token,
  ) async => Success({
    'id': '80000000-0000-4000-8000-000000000001',
    'owner_id': 'publisher',
    'share_token': token,
    'visibility': 'public',
    'name': 'Shared link',
    'lang_a': 'fr',
    'lang_b': 'ko',
    'concepts': <Map<String, dynamic>>[],
  });
}

void main() {
  testWidgets('a cold PKCE callback and its native replay exchange once', (
    tester,
  ) async {
    const link = 'ponderin://auth/callback?code=cold-code';
    final reply = Completer<void>();
    final exchanges = <Object?>[];
    await _pumpApp(
      tester,
      reminders: _Reminders(),
      restoreSession: false,
      initialLink: link,
      pkceVerifier: 'persisted-test-verifier',
      httpClient: MockClient((request) async {
        switch (request.url.path) {
          case '/auth/v1/token':
            expectSync(request.url.queryParameters['grant_type'], 'pkce');
            expectSync(request.method, 'POST');
            exchanges.add(jsonDecode(request.body));
            await reply.future;
            return _json(request, _session('callback-test-session'));
          case '/rest/v1/profiles':
            return _json(request, [
              {'id': 'learner', 'username': 'Learner'},
            ]);
          default:
            fail('Unexpected request ${request.url.path}');
        }
      }),
    );
    await _pumpUntil(tester, () => exchanges.isNotEmpty);
    expect(exchanges, [
      {'auth_code': 'cold-code', 'code_verifier': 'persisted-test-verifier'},
    ]);
    expect(sb.Supabase.instance.client.auth.currentUser, isNull);
    await _deliverLink(tester, link);
    await tester.pump();
    reply.complete();
    await _expectHome(tester);
    expect(exchanges, hasLength(1));
    expect(tester.takeException(), isNull);
    await _unmountApp(tester);
  });

  testWidgets(
    'a warm confirmation stays recoverable after a rejected PKCE callback',
    (tester) async {
      final exchanges = <Object?>[];
      await _pumpApp(
        tester,
        reminders: _Reminders(),
        restoreSession: false,
        httpClient: MockClient((request) async {
          switch (request.url.path) {
            case '/auth/v1/signup':
              return _json(request, (_session('unused')['user'])!);
            case '/auth/v1/token':
              expectSync(request.url.queryParameters['grant_type'], 'pkce');
              final payload = jsonDecode(request.body) as Map<String, dynamic>;
              expectSync(payload['code_verifier'], isA<String>());
              final code = payload['auth_code'];
              exchanges.add(code);
              return code == 'rejected'
                  ? _json(request, {
                      'code': 'bad_code_verifier',
                      'msg': 'Rejected',
                    }, 400)
                  : _json(request, _session('callback-test-session'));
            case '/rest/v1/profiles':
              if (request.url.queryParameters.containsKey('username')) {
                return _json(request, []);
              }
              return _json(request, [
                {'id': 'learner', 'username': 'Learner'},
              ]);
            default:
              fail('Unexpected request ${request.url.path}');
          }
        }),
      );
      final welcome = find.byType(WelcomeScreen);
      await _pumpUntil(tester, () => welcome.evaluate().isNotEmpty);
      expect(welcome, findsOneWidget);
      GoRouter.of(tester.element(welcome)).go('/auth?mode=signup');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(AuthScreen), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('username_field')),
        'learner',
      );
      await tester.enterText(
        find.byKey(const Key('email_field')),
        'learner@example.test',
      );
      await tester.enterText(
        find.byKey(const Key('password_field')),
        'secret123',
      );
      final submit = find.byKey(const Key('auth_submit_button'));
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pump();
      final pending = find.byKey(
        const ValueKey(WidgetKeys.authSignupConfirmation),
      );
      await _pumpUntil(tester, () => pending.evaluate().isNotEmpty);
      expect(pending, findsOneWidget);
      expect(sb.Supabase.instance.client.auth.currentUser, isNull);

      await _deliverLink(tester, 'ponderin://auth/callback?code=rejected');
      await _pumpUntil(tester, () => exchanges.isNotEmpty);
      await tester.pump();
      expect(exchanges, ['rejected']);
      expect(pending, findsOneWidget);
      expect(tester.takeException(), isNull);

      await _deliverLink(tester, 'ponderin://auth/callback?code=confirmed');
      await _expectHome(tester);
      expect(exchanges, ['rejected', 'confirmed']);
      expect(tester.takeException(), isNull);
      await _unmountApp(tester);
    },
  );

  testWidgets('native app_links delivery opens detail and returns to home', (
    tester,
  ) async {
    final profile = _Profile();
    await _pumpApp(
      tester,
      reminders: _Reminders(),
      profile: profile,
      vocabularyRemote: _SharedLink(),
      premium: true,
    );
    profile.ready.complete(
      AppUser(
        id: 'learner',
        email: 'learner@example.test',
        username: 'Learner',
        createdAt: DateTime(2026),
      ),
    );
    await _expectHome(tester);
    // The native artifact gate verifies that the embedding is disabled;
    // app_links is the single platform delivery path under that configuration.
    await _deliverLink(
      tester,
      'ponderin://import?token=4d279315af664fb8ad9247fe81bee698',
    );
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(
      find.byKey(const ValueKey(WidgetKeys.screenListDetail)),
      findsOneWidget,
    );
    expect(find.textContaining('Page not found'), findsNothing);
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.listDetailBack)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await _expectHome(tester);
    expect(tester.takeException(), isNull);
    await _unmountApp(tester);
  });

  testWidgets(
    'signed-in /home restores the daily reminder and streak warning',
    (tester) async {
      final profile = _Profile();
      final reminders = _Reminders();
      final today = DateTime(2026, 11, 28, 10);
      await _pumpApp(
        tester,
        reminders: reminders,
        profile: profile,
        reminderToday: today,
        learnerStudyDays: [for (var day = 22; day <= 27; day++) '2026-11-$day'],
      );
      expect(reminders.daily, isEmpty);
      expect(reminders.warnings, isEmpty);
      profile.ready.complete(
        AppUser(
          id: 'learner',
          email: 'learner@example.test',
          username: 'Learner',
          currentStreak: 6,
          lastStudyDate: DateTime(2026, 11, 27),
          createdAt: DateTime(2026),
        ),
      );

      await _expectHome(tester);
      await _pumpUntil(tester, () => reminders.warnings.isNotEmpty);
      expect(reminders.daily, [(17, 35, 'fr')]);
      expect(reminders.warnings, [(6, 'fr')]);

      final app = tester.element(find.byType(PonderInApp));
      final changing = app.setLocale(const Locale('ko'));
      await _pumpUntil(tester, () => reminders.warnings.length == 2);
      expect(reminders.daily, [(17, 35, 'fr'), (17, 35, 'ko')]);
      expect(reminders.warnings, [(6, 'fr'), (6, 'ko')]);
      await changing;

      final cancelledBeforeStudy = reminders.cancelledWarnings;
      // A session recorded today (the quiz marks the local study day).
      ProviderScope.containerOf(
        app,
      ).read(localStudyDayProvider('learner').notifier).state = today;
      await _pumpUntil(
        tester,
        () => reminders.cancelledWarnings > cancelledBeforeStudy,
      );
      expect(reminders.warnings, [(6, 'fr'), (6, 'ko')]);
      expect(reminders.cancelledWarnings, cancelledBeforeStudy + 1);
      await _unmountApp(tester);
    },
  );

  testWidgets(
    'a failed token refresh keeps the enriched profile and home route',
    (tester) async {
      var refreshStatus = 503;
      var streak = 6;
      var profileReads = 0;
      final httpClient = MockClient((request) async {
        if (request.url.path == '/rest/v1/profiles') {
          profileReads++;
          expectSync(request.method, 'GET');
          return http.Response(
            jsonEncode([
              {
                'id': 'learner',
                'username': 'chosen',
                'display_name': 'Chosen display name',
                'current_streak': streak,
                'subscription_type': 'premium',
              },
            ]),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }
        expectSync(request.url.path, '/auth/v1/token');
        expectSync(request.url.queryParameters['grant_type'], 'refresh_token');
        final body = switch (refreshStatus) {
          200 => _session('refreshed-test-session'),
          400 => {'code': 'refresh_token_not_found', 'msg': 'Token revoked'},
          _ => {'msg': 'Temporarily unavailable'},
        };
        return http.Response(
          jsonEncode(body),
          refreshStatus,
          request: request,
          headers: {
            'content-type': 'application/json',
            'x-supabase-api-version': '2024-01-01',
          },
        );
      });
      await _pumpApp(tester, reminders: _Reminders(), httpClient: httpClient);
      final home = await _expectHome(tester);
      final container = ProviderScope.containerOf(tester.element(home));
      final original = container.read(currentUserProvider)!;
      final auth = sb.Supabase.instance.client.auth;
      final sessionIdentity = container.read(authSessionIdentityProvider);
      final sessionBeforeRefresh = sessionIdentity.token;
      final readsBeforeFailure = profileReads;
      expect(original.displayName, 'Chosen display name');
      expect(original.currentStreak, 6);
      expect(original.subscriptionType, SubscriptionType.premium);

      final failedRefresh = expectLater(
        auth.refreshSession(),
        throwsA(
          isA<sb.AuthRetryableFetchException>().having(
            (error) => error.statusCode,
            'HTTP status',
            '503',
          ),
        ),
      );
      // The SDK retries transient refresh errors before emitting a stream error.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(seconds: 10));
      }
      await failedRefresh;
      expect(tester.takeException(), isNull);
      expect(auth.currentUser?.id, 'learner');
      expect(home, findsOneWidget);
      expect(container.read(authStateProvider).hasError, isFalse);
      expect(container.read(currentUserProvider), original);
      expect(profileReads, readsBeforeFailure);

      refreshStatus = 200;
      streak = 7;
      await auth.refreshSession();
      await tester.pump();
      expect(container.read(currentUserProvider)?.currentStreak, 7);
      expect(profileReads, readsBeforeFailure + 1);
      expect(sessionIdentity.token, same(sessionBeforeRefresh));

      refreshStatus = 400;
      await expectLater(
        auth.refreshSession(),
        throwsA(isA<sb.AuthException>()),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(auth.currentUser, isNull);
      expect(container.read(currentUserProvider), isNull);
      expect(find.byType(WelcomeScreen), findsOneWidget);
      await _unmountApp(tester);
    },
  );
}
