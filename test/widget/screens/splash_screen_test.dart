import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ponderin/core/theme/app_theme.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/presentation/navigation/auth_redirect.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ponderin/domain/entities/app_user.dart';
import 'package:ponderin/domain/entities/subscription_type.dart';
import 'package:ponderin/domain/repositories/auth_repository.dart';
import 'package:ponderin/presentation/providers/auth/auth_provider.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import 'package:ponderin/presentation/providers/profile/local_profile_provider.dart';
import 'package:ponderin/presentation/screens/onboarding/splash_screen.dart';

import '../../helpers/local_owner.dart';
import '../../helpers/pump_screen.dart';

class _DelayedAuthNotifier extends AuthNotifier {
  _DelayedAuthNotifier(this._result);

  final Future<AppUser?> _result;

  @override
  Future<AppUser?> build() => _result;
}

class _LocalSessionRepository implements AuthRepository {
  _LocalSessionRepository(this.currentUser);
  @override
  final AppUser? currentUser;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _profile = LocalProfileTableData(
  id: 'user',
  createdAt: DateTime(2026),
  source: 'new',
);

void main() {
  setUpAll(initTestLocalization);

  testWidgets('splash fits a 568x320 landscape viewport', (tester) async {
    final auth = Completer<AppUser?>();
    await pumpScreen(
      tester,
      screen: const SplashScreen(),
      settle: false,
      overrides: [
        authStateProvider.overrideWith(() => _DelayedAuthNotifier(auth.future)),
      ],
    );
    tester.view.physicalSize = const Size(1704, 960);
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
    expect(find.text('PonderIn'), findsOneWidget);
    await unmountScreen(tester);
    auth.complete(null);
    await tester.pump();
  });

  testWidgets('waits for the local profile and starter content before '
      'opening home', (tester) async {
    final profile = Completer<LocalProfileTableData>();
    final starterContent = Completer<void>();

    await pumpScreen(
      tester,
      screen: const SplashScreen(),
      settle: false,
      overrides: [
        alreadyStarted,
        localProfileProvider.overrideWith((ref) => profile.future),
        seedStarterListsProvider.overrideWith((ref) => starterContent.future),
      ],
      routes: [
        GoRoute(
          path: '/home',
          builder: (_, _) => const Scaffold(body: Text('Home ready')),
        ),
        GoRoute(
          path: '/welcome',
          builder: (_, _) => const Scaffold(body: Text('Welcome ready')),
        ),
      ],
    );

    expect(find.text('Home ready'), findsNothing);
    profile.complete(_profile);
    await tester.pump();
    expect(find.text('Home ready'), findsNothing);
    // OFF-08: while it prepares, the splash says what it is doing, and still
    // does five seconds later.
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('v3.preparing'.tr()), findsOneWidget);
    expect(find.text('Home ready'), findsNothing);

    starterContent.complete();
    await tester.pump();
    await tester.pump();
    expect(find.text('Home ready'), findsOneWidget);
  });

  // OFF-09, after « Commencer » too: the retry still opens the alphabet.
  testWidgets('a preparation that fails after the first launch offers a retry, '
      'then opens the alphabet', (tester) async {
    SharedPreferences.setMockInitialValues({});
    var seedTries = 0;
    await pumpScreen(
      tester,
      screen: const SplashScreen(starting: true),
      settle: false,
      overrides: [
        alreadyStarted,
        localProfileProvider.overrideWith((ref) async => _profile),
        seedStarterListsProvider.overrideWith((ref) async {
          if (seedTries++ == 0) throw StateError('seed failed');
        }),
      ],
      routes: [
        GoRoute(
          path: '/path',
          builder: (_, state) => Text('Path ${state.uri.query}'),
        ),
      ],
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.splashRetry)));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(seedTries, 2);
    expect(find.text('Path start=alphabet'), findsOneWidget);
  });

  // OFF-09 (V1-24): a failed preparation stays on the splash with a message
  // and « Réessayer »; home does not open on its own.
  testWidgets('a failed preparation shows a message and a retry', (
    tester,
  ) async {
    var seedTries = 0;
    await pumpScreen(
      tester,
      screen: const SplashScreen(),
      settle: false,
      overrides: [
        alreadyStarted,
        localProfileProvider.overrideWith((ref) async => _profile),
        seedStarterListsProvider.overrideWith((ref) {
          seedTries++;
          return Future<void>.error(StateError('seed failed'));
        }),
      ],
      routes: [
        GoRoute(
          path: '/home',
          builder: (_, _) => const Scaffold(body: Text('Home ready')),
        ),
      ],
    );
    await tester.pump();
    await tester.pump();
    expect(seedTries, 1);
    expect(find.text('Home ready'), findsNothing);
    expect(find.text('v3.preparing_failed'.tr()), findsOneWidget);
    expect(find.text('v3.preparing'.tr()), findsNothing);
    final retry = find.byKey(const ValueKey(WidgetKeys.splashRetry));
    expect(
      find.descendant(of: retry, matching: find.text('common.retry'.tr())),
      findsOneWidget,
    );
    expect(tester.getSize(retry).height, greaterThanOrEqualTo(48));

    // A retry that fails again keeps the message, with nothing opened.
    await tester.tap(retry);
    await tester.pump();
    await tester.pump();
    expect(seedTries, 2);
    expect(find.text('v3.preparing_failed'.tr()), findsOneWidget);
    expect(find.text('Home ready'), findsNothing);
  });

  testWidgets('« Réessayer » runs the preparation again and opens home', (
    tester,
  ) async {
    var seedTries = 0;
    final secondTry = Completer<void>();
    await pumpScreen(
      tester,
      screen: const SplashScreen(),
      settle: false,
      overrides: [
        alreadyStarted,
        localProfileProvider.overrideWith((ref) async => _profile),
        seedStarterListsProvider.overrideWith((ref) {
          seedTries++;
          return seedTries == 1
              ? Future<void>.error(StateError('seed failed'))
              : secondTry.future;
        }),
      ],
      routes: [
        GoRoute(
          path: '/home',
          builder: (_, _) => const Scaffold(body: Text('Home ready')),
        ),
      ],
    );
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.splashRetry)));
    await tester.pump();
    // The retry shows the preparation again while it runs.
    expect(seedTries, 2);
    expect(find.text('v3.preparing'.tr()), findsOneWidget);
    expect(find.text('v3.preparing_failed'.tr()), findsNothing);
    expect(find.text('Home ready'), findsNothing);
    secondTry.complete();
    await tester.pump();
    await tester.pump();
    expect(find.text('Home ready'), findsOneWidget);
  });

  testWidgets('two quick taps on « Réessayer » start one preparation', (
    tester,
  ) async {
    var seedTries = 0;
    var homeVisits = 0;
    final secondTry = Completer<void>();
    await pumpScreen(
      tester,
      screen: const SplashScreen(),
      settle: false,
      overrides: [
        alreadyStarted,
        localProfileProvider.overrideWith((ref) async => _profile),
        seedStarterListsProvider.overrideWith((ref) {
          seedTries++;
          return seedTries == 1
              ? Future<void>.error(StateError('seed failed'))
              : secondTry.future;
        }),
      ],
      routes: [
        GoRoute(
          path: '/home',
          // Runs on every navigation to home.
          redirect: (_, _) {
            homeVisits++;
            return null;
          },
          builder: (_, _) => const Scaffold(body: Text('Home ready')),
        ),
      ],
    );
    await tester.pump();
    await tester.pump();
    // Both taps land before the rebuild removes the button.
    final retry = tester.widget<FilledButton>(
      find.descendant(
        of: find.byKey(const ValueKey(WidgetKeys.splashRetry)),
        matching: find.byType(FilledButton),
      ),
    );
    retry.onPressed!();
    retry.onPressed!();
    secondTry.complete();
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(seedTries, 2);
    expect(find.text('Home ready'), findsOneWidget);
    expect(homeVisits, 1);
  });

  testWidgets('a local profile that cannot be read also offers a retry', (
    tester,
  ) async {
    var profileTries = 0;
    await pumpScreen(
      tester,
      screen: const SplashScreen(),
      settle: false,
      overrides: [
        alreadyStarted,
        localProfileProvider.overrideWith((ref) async {
          profileTries++;
          if (profileTries == 1) throw StateError('database locked');
          return _profile;
        }),
        seedStarterListsProvider.overrideWith((ref) async {}),
      ],
      routes: [
        GoRoute(
          path: '/home',
          builder: (_, _) => const Scaffold(body: Text('Home ready')),
        ),
      ],
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('v3.preparing_failed'.tr()), findsOneWidget);
    expect(find.text('Home ready'), findsNothing);
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.splashRetry)));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(profileTries, 2);
    expect(find.text('Home ready'), findsOneWidget);
  });

  testWidgets('with accounts, a failed preparation also offers a retry', (
    tester,
  ) async {
    var seedTries = 0;
    await pumpScreen(
      tester,
      screen: const SplashScreen(authTimeout: Duration(seconds: 1)),
      settle: false,
      overrides: [
        accountsEnabledProvider.overrideWithValue(true),
        localProfileProvider.overrideWith((ref) async => _profile),
        authStateProvider.overrideWith(
          () => _DelayedAuthNotifier(
            Future.value(
              AppUser(
                id: 'user',
                email: 'u@test.example',
                username: 'learner',
                subscriptionType: SubscriptionType.free,
                createdAt: DateTime(2026),
              ),
            ),
          ),
        ),
        seedStarterListsProvider.overrideWith((ref) {
          seedTries++;
          return seedTries == 1
              ? Future<void>.error(StateError('seed failed'))
              : Future<void>.value();
        }),
      ],
      routes: [
        GoRoute(
          path: '/home',
          builder: (_, _) => const Scaffold(body: Text('Home ready')),
        ),
        GoRoute(
          path: '/welcome',
          builder: (_, _) => const Scaffold(body: Text('Welcome ready')),
        ),
      ],
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('v3.preparing_failed'.tr()), findsOneWidget);
    expect(find.text('Home ready'), findsNothing);
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.splashRetry)));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(seedTries, 2);
    expect(find.text('Home ready'), findsOneWidget);
    // Let the auth timeout timers of both runs expire.
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('with accounts, a local profile that cannot be read offers a '
      'retry', (tester) async {
    var profileTries = 0;
    var seedTries = 0;
    await pumpScreen(
      tester,
      screen: const SplashScreen(authTimeout: Duration(seconds: 1)),
      settle: false,
      overrides: [
        accountsEnabledProvider.overrideWithValue(true),
        authStateProvider.overrideWith(
          () => _DelayedAuthNotifier(
            Future.value(
              AppUser(
                id: 'user',
                email: 'u@test.example',
                username: 'learner',
                subscriptionType: SubscriptionType.free,
                createdAt: DateTime(2026),
              ),
            ),
          ),
        ),
        localProfileProvider.overrideWith((ref) async {
          profileTries++;
          if (profileTries == 1) throw StateError('database locked');
          return _profile;
        }),
        seedStarterListsProvider.overrideWith((ref) async => seedTries++),
      ],
      routes: [
        GoRoute(
          path: '/home',
          builder: (_, _) => const Scaffold(body: Text('Home ready')),
        ),
      ],
    );
    await tester.pump();
    await tester.pump();
    // Seeding before the profile is read would succeed with nothing to seed.
    expect(seedTries, 0);
    expect(find.text('v3.preparing_failed'.tr()), findsOneWidget);
    expect(find.text('Home ready'), findsNothing);
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.splashRetry)));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(profileTries, 2);
    expect(seedTries, 1);
    expect(find.text('Home ready'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  // OFF-08: a preparation that never ends does not hold the learner on the
  // splash: the local lists open after 20 seconds.
  testWidgets('a preparation that never ends still opens home', (tester) async {
    await pumpScreen(
      tester,
      screen: const SplashScreen(),
      settle: false,
      overrides: [
        alreadyStarted,
        localProfileProvider.overrideWith((ref) async => _profile),
        seedStarterListsProvider.overrideWith(
          (ref) => Completer<void>().future,
        ),
      ],
      routes: [
        GoRoute(
          path: '/home',
          builder: (_, _) => const Scaffold(body: Text('Home ready')),
        ),
      ],
    );
    await tester.pump(const Duration(seconds: 19));
    expect(find.text('v3.preparing'.tr()), findsOneWidget);
    expect(find.text('Home ready'), findsNothing);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(find.text('Home ready'), findsOneWidget);
  });

  testWidgets(
    'early Supabase session redirects through bootstrap while profile is pending',
    (tester) async {
      final session = ValueNotifier(false);
      addTearDown(session.dispose);
      final profile = Completer<AppUser?>();
      final seed = Completer<void>();
      final router = GoRouter(
        initialLocation: '/auth',
        refreshListenable: session,
        redirect: (_, state) => authRedirect(
          isSignedIn: session.value,
          location: state.matchedLocation,
        ),
        routes: [
          GoRoute(
            path: '/auth',
            builder: (_, _) => const Text('Authentication'),
          ),
          GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
          GoRoute(
            path: '/home',
            builder: (_, _) => const Text('Prepared home'),
          ),
          GoRoute(path: '/welcome', builder: (_, _) => const Text('Welcome')),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            accountsEnabledProvider.overrideWithValue(true),
            localProfileProvider.overrideWith((ref) async => _profile),
            authStateProvider.overrideWith(
              () => _DelayedAuthNotifier(profile.future),
            ),
            seedStarterListsProvider.overrideWith((ref) => seed.future),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: router,
          ),
        ),
      );
      session.value = true;
      await tester.pump();
      await tester.pump();
      expect(find.text('Prepared home'), findsNothing);
      profile.complete(
        AppUser(
          id: 'user',
          email: 'u@test.example',
          username: 'learner',
          subscriptionType: SubscriptionType.free,
          createdAt: DateTime(2026),
        ),
      );
      await tester.pump();
      expect(find.text('Prepared home'), findsNothing);
      seed.complete();
      await tester.pump();
      await tester.pump();
      expect(find.text('Prepared home'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('opens welcome only after anonymous auth state resolves', (
    tester,
  ) async {
    final auth = Completer<AppUser?>();

    await pumpScreen(
      tester,
      screen: const SplashScreen(),
      settle: false,
      overrides: [
        accountsEnabledProvider.overrideWithValue(true),
        localProfileProvider.overrideWith((ref) async => _profile),
        authStateProvider.overrideWith(() => _DelayedAuthNotifier(auth.future)),
        authRepositoryProvider.overrideWithValue(_LocalSessionRepository(null)),
      ],
      routes: [
        GoRoute(
          path: '/home',
          builder: (_, _) => const Scaffold(body: Text('Home ready')),
        ),
        GoRoute(
          path: '/welcome',
          builder: (_, _) => const Scaffold(body: Text('Welcome ready')),
        ),
      ],
    );

    expect(find.text('Welcome ready'), findsNothing);
    auth.complete(null);
    await tester.pump();
    await tester.pump();
    expect(find.text('Welcome ready'), findsOneWidget);
  });

  testWidgets('falls back to welcome when auth restoration times out', (
    tester,
  ) async {
    final pendingAuth = Completer<AppUser?>();

    await pumpScreen(
      tester,
      screen: const SplashScreen(authTimeout: Duration(milliseconds: 10)),
      settle: false,
      overrides: [
        accountsEnabledProvider.overrideWithValue(true),
        localProfileProvider.overrideWith((ref) async => _profile),
        authStateProvider.overrideWith(
          () => _DelayedAuthNotifier(pendingAuth.future),
        ),
        authRepositoryProvider.overrideWithValue(_LocalSessionRepository(null)),
      ],
      routes: [
        GoRoute(
          path: '/home',
          builder: (_, _) => const Scaffold(body: Text('Home ready')),
        ),
        GoRoute(
          path: '/welcome',
          builder: (_, _) => const Scaffold(body: Text('Welcome ready')),
        ),
      ],
    );

    await tester.pump(const Duration(milliseconds: 11));
    await tester.pump();

    expect(find.text('Welcome ready'), findsOneWidget);
  });

  for (final profilePending in [true, false]) {
    testWidgets(
      'local session survives production redirect (pending: $profilePending)',
      (tester) async {
        final pendingProfile = Completer<AppUser?>();
        final user = AppUser(
          id: 'restored-user',
          email: 'u@test.example',
          username: 'learner',
          subscriptionType: SubscriptionType.free,
          createdAt: DateTime(2026),
        );
        var seeds = 0;
        final router = GoRouter(
          initialLocation: '/splash',
          redirect: (_, state) =>
              authRedirect(isSignedIn: true, location: state.matchedLocation),
          routes: [
            GoRoute(
              path: '/splash',
              builder: (_, _) =>
                  const SplashScreen(authTimeout: Duration(milliseconds: 10)),
            ),
            GoRoute(
              path: '/home',
              builder: (_, _) => const Text('Offline home'),
            ),
            GoRoute(path: '/welcome', builder: (_, _) => const Text('Welcome')),
          ],
        );
        addTearDown(router.dispose);
        final container = ProviderContainer(
          overrides: [
            accountsEnabledProvider.overrideWithValue(true),
            localProfileProvider.overrideWith((ref) async => _profile),
            authRepositoryProvider.overrideWithValue(
              _LocalSessionRepository(user),
            ),
            authStateProvider.overrideWith(
              () => _DelayedAuthNotifier(
                profilePending ? pendingProfile.future : Future.value(null),
              ),
            ),
            seedStarterListsProvider.overrideWith((ref) async {
              expect(ref.read(currentUserProvider)?.id, user.id);
              seeds++;
            }),
          ],
        );
        addTearDown(container.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp.router(
              theme: AppTheme.light,
              routerConfig: router,
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 11));
        await tester.pump();
        await tester.pump();
        expect(find.text('Offline home'), findsOneWidget);
        expect(seeds, 1);
        if (profilePending) {
          pendingProfile.complete(
            user.copyWith(displayName: 'Restored profile'),
          );
          await tester.pump();
          await tester.pump();
          expect(
            container.read(currentUserProvider)?.displayName,
            'Restored profile',
          );
        }
        expect(find.text('Offline home'), findsOneWidget);
        expect(seeds, 1);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
