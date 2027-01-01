import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/theme/app_theme.dart';
import 'core/config/test_tools.dart';
import 'core/utils/stt_diagnostics.dart';
import 'presentation/screens/onboarding/splash_screen.dart';
import 'presentation/screens/onboarding/first_launch_screen.dart';
import 'presentation/screens/onboarding/welcome_screen.dart';
import 'presentation/screens/onboarding/auth_screen.dart';
import 'presentation/screens/home/today_screen.dart';
import 'presentation/screens/lists/lists_screen.dart';
import 'presentation/screens/lists/list_detail_screen.dart';
import 'presentation/screens/quiz/dive_screen.dart';
import 'presentation/screens/quiz/quiz_screen.dart';
import 'presentation/screens/quiz/prepare_session_screen.dart';
import 'presentation/screens/quiz/start_session_screen.dart';
import 'presentation/screens/grammar/path_screen.dart';
import 'presentation/screens/grammar/grammar_lesson_screen.dart';
import 'presentation/screens/social/social_screen.dart';
import 'presentation/screens/profile/profile_screen.dart';
import 'presentation/screens/notifications/notification_settings_screen.dart';
import 'presentation/screens/import/import_from_link_screen.dart';
import 'presentation/screens/navigation/not_found_screen.dart';
import 'presentation/screens/settings/voice_settings_screen.dart';
import 'presentation/screens/settings/near_miss_session_screen.dart';
import 'presentation/screens/settings/stt_lab_screen.dart';
import 'presentation/screens/pond/pond_screen.dart';
import 'presentation/screens/sessions/past_session_screen.dart';
import 'presentation/screens/sessions/sessions_screen.dart';
import 'presentation/screens/test_tools/test_tools_screen.dart';
import 'presentation/providers/auth/auth_provider.dart'
    show accountsEnabledProvider, authRemoteDataSourceProvider;
import 'presentation/providers/notifications/notification_provider.dart'
    show reminderTapsProvider;
import 'presentation/providers/profile/local_profile_provider.dart';
import 'presentation/providers/quiz/dive_provider.dart' show DiveArgs;
import 'presentation/providers/quiz/quiz_provider.dart' show QuizArgs;
import 'presentation/providers/settings/pond_settings_provider.dart';
import 'presentation/providers/settings/settings_provider.dart';
import 'presentation/navigation/dive_in_page.dart';
import 'presentation/navigation/auth_redirect.dart';
import 'presentation/navigation/shell_route_visibility.dart';
import 'presentation/widgets/app_shell.dart';
import 'presentation/widgets/pond_water.dart' show PondRipples;
import 'presentation/widgets/session_bootstrap.dart';
import 'presentation/widgets/two_finger_long_press.dart';
import 'services/incoming_link_dispatcher.dart';
import 'presentation/screens/script/script_practice_screen.dart';

// Set via --dart-define-from-file in integration tests to skip page-transition
// animations, which cause mid-layout semantics errors in the test framework.
const _kTestMode = bool.fromEnvironment('TEST_MODE');

// The incoming-link dispatcher owns the custom mobile scheme. The SDK still
// handles browser redirects, which use the web application's own URL.
const appAuthClientOptions = FlutterAuthClientOptions(
  detectSessionInUri: kIsWeb,
);

@visibleForTesting
List<GoRoute> get sttDiagnosticsRoutes => [
  if (sttDiagnosticsEnabled) ...[
    GoRoute(path: '/stt-lab', builder: (_, _) => const SttLabScreen()),
    GoRoute(
      path: '/stt-lab/near-miss',
      builder: (_, _) => const NearMissSessionScreen(),
    ),
  ],
];

/// The hidden admin screen of the test builds (docs/test-tools.md). Absent
/// from production: [testToolsCompiled] is constant, so the route is dropped.
@visibleForTesting
List<GoRoute> get testToolsRoutes => [
  if (testToolsCompiled && testToolsEnabled)
    GoRoute(
      path: TestToolsScreen.routePath,
      builder: (_, _) => const TestToolsScreen(),
    ),
];

/// The only page where the gesture opens the admin screen (Thomas, 9
/// December, on Me since the pond charter): it is a tab, so no quiz or lesson is open
/// underneath while the screen's tools write progress.
const testToolsEntryPath = '/profile';

/// Wraps every screen with the gesture that opens the admin screen, and
/// returns [child] unchanged when test tools are off. The gesture works only
/// on [testToolsEntryPath], and does nothing without an owner (the local
/// profile in V1, the account in V2): its tools act on that owner.
@visibleForTesting
Widget withTestToolsGesture(
  GoRouter router,
  Widget child, {
  required bool Function() isSignedIn,
}) {
  if (!testToolsCompiled || !testToolsEnabled) return child;
  return TwoFingerLongPress(
    onTriggered: () {
      if (isSignedIn() && router.state.matchedLocation == testToolsEntryPath) {
        router.push(TestToolsScreen.routePath);
      }
    },
    child: child,
  );
}

class _NoAnimationPageTransitionsBuilder extends PageTransitionsBuilder {
  const _NoAnimationPageTransitionsBuilder();
  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => child;
}

class PonderInApp extends ConsumerStatefulWidget {
  const PonderInApp({super.key});

  @override
  ConsumerState<PonderInApp> createState() => _PonderInAppState();
}

class _PonderInAppState extends ConsumerState<PonderInApp> {
  late final GoRouter _router;
  _AuthChangeNotifier? _authNotifier;
  late final bool _accountsEnabled;
  IncomingLinkDispatcher? _linkDispatcher;

  @override
  void initState() {
    super.initState();
    _accountsEnabled = ref.read(accountsEnabledProvider);
    // V1 has no account: nothing to listen to, and Supabase is never touched.
    if (_accountsEnabled) {
      _authNotifier = _AuthChangeNotifier(
        ref.read(authRemoteDataSourceProvider).authStateChanges,
      );
    }
    _router = _buildRouter();
    // V1 declares no ponderin:// link (V1-05): both links need the account
    // server, so the app does not even listen for them.
    if (_accountsEnabled) _initDeepLinks();
  }

  void _initDeepLinks() {
    final appLinks = AppLinks();
    _linkDispatcher = IncomingLinkDispatcher(
      getInitialLink: appLinks.getInitialLink,
      links: appLinks.uriLinkStream,
      onLink: (uri, coldStart) => _handleLink(uri, coldStart: coldStart),
    );
  }

  void _handleLink(Uri? uri, {bool coldStart = false}) {
    if (!mounted || uri == null) return;
    // Supabase auth callback: ponderin://auth/callback?...
    if (!kIsWeb && uri.scheme == 'ponderin' && uri.host == 'auth') {
      unawaited(_completeAuthLink(uri));
      return;
    }
    // Shared list import: ponderin://import?token=...
    if (uri.scheme == 'ponderin' && uri.host == 'import') {
      final token = uri.queryParameters['token'];
      if (token != null && token.isNotEmpty) {
        final location = Uri(
          path: '/import',
          queryParameters: {'token': token},
        ).toString();
        // Replacing splash cancels its pending navigation when a cold link
        // arrives before the profile. Warm links retain the previous surface.
        if (coldStart) {
          _router.go(location);
        } else {
          _router.push(location);
        }
      }
    }
  }

  Future<void> _completeAuthLink(Uri uri) async {
    try {
      await Supabase.instance.client.auth.getSessionFromUrl(uri);
    } on AuthException {
      debugPrint('The authentication link was rejected.');
    } catch (_) {
      debugPrint('The authentication link could not be processed.');
    }
  }

  /// A reminder touched while the app is open, wherever it was left. A session,
  /// a dive, a hangul exercise or a lesson is not lost for it, nor is the hidden
  /// test screen left while it writes; the start of the app goes on by itself.
  /// An open dialog stays too, with what the learner is typing in it.
  void _openToday() {
    const kept = [
      '/quiz',
      '/dive',
      '/script/',
      '/grammar/',
      '/start-session-grammar',
      '/splash',
      '/first-launch',
      '/welcome',
      '/auth',
      '/stt-lab',
      TestToolsScreen.routePath,
    ];
    if (kept.any(_router.state.matchedLocation.startsWith)) return;
    final dialogs = _router.routerDelegate.navigatorKey.currentState;
    if (dialogs?.canPop() ?? false) return;
    _router.go('/home');
  }

  @override
  void dispose() {
    if (_linkDispatcher case final dispatcher?) unawaited(dispatcher.dispose());
    _authNotifier?.dispose();
    _router.dispose();
    super.dispose();
  }

  GoRouter _buildRouter() => GoRouter(
    initialLocation: '/splash',
    refreshListenable: _authNotifier,
    redirect: (context, state) => authRedirect(
      accountsEnabled: _accountsEnabled,
      isSignedIn:
          _accountsEnabled && Supabase.instance.client.auth.currentUser != null,
      location: state.matchedLocation,
    ),
    errorBuilder: (_, _) => const NotFoundScreen(),
    routes: [
      GoRoute(
        path: '/splash',
        builder: (_, state) => SplashScreen(
          starting: state.uri.queryParameters['start'] == 'true',
        ),
      ),
      GoRoute(
        path: '/first-launch',
        builder: (_, _) => const FirstLaunchScreen(),
      ),
      GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),
      ...testToolsRoutes,
      GoRoute(
        path: '/auth',
        builder: (_, state) {
          final mode = state.uri.queryParameters['mode'] ?? 'signin';
          return AuthScreen(initialMode: mode);
        },
      ),
      ShellRoute(
        builder: (_, _, child) =>
            ShellRouteVisibility(child: AppShell(child: child)),
        routes: [
          // Today: one card starts a session. Lists and lessons keep their tabs.
          GoRoute(path: '/home', builder: (_, _) => const TodayScreen()),
          GoRoute(path: '/lists', builder: (_, _) => const ListsScreen()),
          GoRoute(
            path: '/lists/:listId',
            builder: (_, state) =>
                ListDetailScreen(listId: state.pathParameters['listId']!),
          ),
          GoRoute(
            path: '/quiz',
            builder: (_, state) => QuizScreen(args: state.extra as QuizArgs),
          ),
          GoRoute(
            path: '/dive',
            builder: (_, state) => DiveScreen(args: state.extra! as DiveArgs),
          ),
          vocabularySessionRoute(),
          // Grammar is a separate flow, never mixed into vocab setup.
          GoRoute(
            path: '/start-session-grammar',
            builder: (_, state) => StartSessionScreen(
              initialRuleId: state.uri.queryParameters['rule'],
              initialLangA: state.uri.queryParameters['langA'],
              initialLangB: state.uri.queryParameters['langB'],
            ),
          ),
          // Every lesson, and the groups of Level 0.
          GoRoute(
            path: '/path',
            builder: (_, state) => PathScreen(
              fromAlphabet: state.uri.queryParameters['start'] == 'alphabet',
            ),
          ),
          GoRoute(
            path: '/grammar/:ruleId',
            pageBuilder: (_, state) => DiveInPage<void>(
              key: state.pageKey,
              origin: Alignment.center,
              disableAnimation: _kTestMode,
              child: GrammarLessonScreen(
                ruleId: state.pathParameters['ruleId']!,
              ),
            ),
          ),
          // Niveau 0: learning to read a new script (hangul in V1).
          GoRoute(
            path: '/script/:lang/:clusterId',
            builder: (_, state) => ScriptPracticeScreen(
              lang: state.pathParameters['lang']!,
              clusterId: state.pathParameters['clusterId']!,
            ),
          ),
          GoRoute(path: '/profile', builder: (_, _) => const ProfileScreen()),
          // Social needs an account: V1 has no route to it, so an old address
          // shows the not-found page (V1-06, docs/design/map/navigation.md).
          // The subscription offer (/paywall) left the code with the store
          // SDK (V1-05): subscriptions come back together with V3. Until
          // then no screen pushes it (AppConfig.subscriptionsEnabled).
          if (_accountsEnabled)
            GoRoute(path: '/social', builder: (_, _) => const SocialScreen()),
          GoRoute(
            path: '/notifications',
            builder: (_, _) => const NotificationSettingsScreen(),
          ),
          GoRoute(
            path: '/voice',
            builder: (_, _) => const VoiceSettingsScreen(),
          ),
          ...sttDiagnosticsRoutes,
          GoRoute(path: '/pond', builder: (_, _) => const PondScreen()),
          // Opened from Me.
          GoRoute(path: '/sessions', builder: (_, _) => const SessionsScreen()),
          GoRoute(
            path: '/sessions/:sessionId',
            builder: (_, state) => PastSessionScreen(
              sessionId: state.pathParameters['sessionId']!,
            ),
          ),
        ],
      ),
      // The import of a shared link reads the account server (V1-06).
      if (_accountsEnabled)
        GoRoute(
          path: '/import',
          builder: (_, state) {
            final token = state.uri.queryParameters['token'] ?? '';
            return ImportFromLinkScreen(token: token);
          },
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    const noTransitions = PageTransitionsTheme(
      builders: {
        TargetPlatform.android: _NoAnimationPageTransitionsBuilder(),
        TargetPlatform.iOS: _NoAnimationPageTransitionsBuilder(),
      },
    );
    ref.listen(reminderTapsProvider, (_, tap) {
      if (tap.hasValue) _openToday();
    });
    final ripples = ref.watch(ripplesProvider);
    return SessionBootstrap(
      child: MaterialApp.router(
        title: 'PonderIn',
        theme: _kTestMode
            ? AppTheme.light.copyWith(pageTransitionsTheme: noTransitions)
            : AppTheme.light,
        darkTheme: _kTestMode
            ? AppTheme.dark.copyWith(pageTransitionsTheme: noTransitions)
            : AppTheme.dark,
        themeMode: themeMode,
        routerConfig: _router,
        builder: (_, child) => withTestToolsGesture(
          _router,
          PondRipples(enabled: ripples, child: child ?? const SizedBox()),
          // The admin screen needs an owner: the local profile in V1.
          isSignedIn: () => _accountsEnabled
              ? Supabase.instance.client.auth.currentUser != null
              : ref.read(localOwnerIdProvider) != null,
        ),
        debugShowCheckedModeBanner: false,
        localizationsDelegates: context.localizationDelegates,
        supportedLocales: context.supportedLocales,
        locale: context.locale,
      ),
    );
  }
}

class _AuthChangeNotifier extends ChangeNotifier {
  _AuthChangeNotifier(Stream<AuthState> authChanges) {
    _sub = authChanges.listen((_) => notifyListeners());
  }

  late final StreamSubscription<AuthState> _sub;

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
