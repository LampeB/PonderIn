// Shared launcher for the Flow layer (test/flows/): the real PonderinApp on
// the host, with an in-memory Drift database and no network. Supabase is
// initialised against a local fake HTTP client and a restored local session,
// because the current app still routes on a signed-in account (V1-03/V1-04
// will replace that with a local identity).
import 'dart:async';
import 'dart:convert';

import 'package:audioplayers_platform_interface/audioplayers_platform_interface.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import 'package:vocab_kr/app.dart';
import 'package:vocab_kr/core/widget_keys.dart';
import 'package:vocab_kr/data/datasources/local/app_database.dart';
import 'package:vocab_kr/presentation/providers/audio/audio_provider.dart';
import 'package:vocab_kr/presentation/providers/lists/vocabulary_provider.dart';
import 'package:vocab_kr/presentation/providers/notifications/notification_provider.dart';
import 'package:vocab_kr/presentation/widgets/app_shell.dart';
import 'package:vocab_kr/services/audio/audio_player_service.dart';
import 'package:vocab_kr/services/notifications/notification_service.dart';

import 'fake_remote.dart';
import 'pump_screen.dart';
import 'rendered_text_contrast.dart';

/// The learner restored by every flow.
const flowUserId = 'flow-learner';

class _BundledTranslations extends AssetLoader {
  const _BundledTranslations(this.translations);

  final Map<String, Map<String, dynamic>> translations;

  @override
  Future<Map<String, dynamic>?> load(String path, Locale locale) async =>
      translations[locale.languageCode];
}

/// Records what the app asks of the OS notification layer.
class FlowReminders implements NotificationService {
  final daily = <(int, int)>[];
  int cancelledDaily = 0;
  int permissionRequests = 0;

  @override
  Future<void> scheduleDailyReminder({
    int hour = 9,
    int minute = 0,
    Locale? locale,
  }) async => daily.add((hour, minute));

  @override
  Future<void> cancelDailyReminder() async => cancelledDaily++;

  @override
  Future<void> scheduleStreakWarning(int streakDays, {Locale? locale}) async {}

  @override
  Future<void> cancelStreakWarning() async {}

  @override
  Future<bool> requestPermissions() async {
    permissionRequests++;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The device voice, silenced: records what the quiz asks it to say.
class FlowAudio implements AudioPlayerService {
  final spoken = <String>[];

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
  }) async => spoken.add(text);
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

class _SilentAudioGlobal extends GlobalAudioplayersPlatformInterface {
  @override
  Future<void> init() async {}

  @override
  Stream<GlobalAudioEvent> getGlobalEventStream() => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

http.Response _json(http.Request request, Object data) => http.Response(
  jsonEncode(data),
  200,
  request: request,
  headers: {
    'content-type': 'application/json',
    'x-supabase-api-version': '2024-01-01',
  },
);

/// Answers the few Supabase reads made at start-up with a fresh profile and
/// empty tables; any other request gets an empty answer. Nothing leaves the
/// host.
http.Client _offlineSupabase() => MockClient((request) async {
  if (request.url.path == '/rest/v1/profiles') {
    return _json(request, [
      {'id': flowUserId, 'username': 'Learner'},
    ]);
  }
  return _json(request, []);
});

/// A launched app: its database and the reminder recorder.
class FlowApp {
  FlowApp(this.db, this.reminders, this.audio);

  final AppDatabase db;
  final FlowReminders reminders;
  final FlowAudio audio;
}

/// Launches the whole app on a phone-sized view, in French, signed in as
/// [flowUserId] unless [signedIn] is false. [preferences] seeds
/// SharedPreferences (e.g. saved reminder settings).
Future<FlowApp> launchFlowApp(
  WidgetTester tester, {
  Map<String, Object> preferences = const {},
  bool signedIn = true,
}) async {
  // google_fonts would fetch over the network: keep the fallback font.
  useFallbackFontsForContrast();
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = const Size(1080, 2340);
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues(preferences);

  final messenger = tester.binding.defaultBinaryMessenger;
  for (final name in [
    'com.llfbandit.app_links/messages',
    'com.llfbandit.app_links/events',
  ]) {
    final channel = MethodChannel(name);
    messenger.setMockMethodCallHandler(channel, (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  // The asset cache keeps futures from an earlier test's fake-async zone,
  // whose callbacks would never run here: start every launch uncached.
  rootBundle.clear();
  addTearDown(rootBundle.clear);

  final audioGlobal = GlobalAudioplayersPlatformInterface.instance;
  GlobalAudioplayersPlatformInterface.instance = _SilentAudioGlobal();
  addTearDown(() => GlobalAudioplayersPlatformInterface.instance = audioGlobal);

  final translations = <String, Map<String, dynamic>>{};
  await tester.runAsync(() async {
    await EasyLocalization.ensureInitialized();
    for (final code in ['fr', 'en']) {
      translations[code] =
          jsonDecode(
                await rootBundle.loadString('assets/translations/$code.json'),
              )
              as Map<String, dynamic>;
    }
    await sb.Supabase.initialize(
      url: 'https://offline.example.test',
      publishableKey: 'flow-test',
      httpClient: _offlineSupabase(),
      authOptions: appAuthClientOptions.copyWith(
        autoRefreshToken: false,
        localStorage: const sb.EmptyLocalStorage(),
      ),
    );
    if (signedIn) {
      await sb.Supabase.instance.client.auth.setInitialSession(
        jsonEncode({
          'access_token': 'flow-session',
          'refresh_token': 'flow-refresh',
          'token_type': 'bearer',
          'user': {'id': flowUserId, 'created_at': '2026-01-01T00:00:00Z'},
        }),
      );
    }
  });
  addTearDown(sb.Supabase.instance.dispose);

  final db = AppDatabase.forTesting(NativeDatabase.memory());
  addTearDown(db.close);
  final reminders = FlowReminders();
  final audio = FlowAudio();
  await tester.pumpWidget(
    EasyLocalization(
      supportedLocales: const [Locale('fr'), Locale('en')],
      fallbackLocale: const Locale('fr'),
      startLocale: const Locale('fr'),
      path: 'assets/translations',
      assetLoader: _BundledTranslations(translations),
      saveLocale: false,
      child: ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          vocabularyRemoteProvider.overrideWithValue(FakeRemote()),
          notificationServiceProvider.overrideWithValue(reminders),
          audioPlayerServiceProvider.overrideWith((ref) => audio),
          pushOnReconnectProvider.overrideWith((ref) {}),
          connectivityStreamProvider.overrideWith(
            (ref) => Stream.value([ConnectivityResult.none]),
          ),
        ],
        child: const PonderinApp(),
      ),
    ),
  );
  await tester.pump();
  return FlowApp(db, reminders, audio);
}

/// Lets Drift, asset loads and short animations finish: real async work
/// runs outside the fake clock, so alternate both for [rounds].
Future<void> settleFlow(WidgetTester tester, {int rounds = 6}) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// Awaits app-side [work] (repository calls) while pumping, since Drift and
/// provider futures only progress when the test clock and real I/O advance.
Future<T> whileFlowSettles<T>(WidgetTester tester, Future<T> work) async {
  var done = false;
  late T result;
  Object? error;
  StackTrace? stack;
  work.then(
    (value) {
      result = value;
      done = true;
    },
    onError: (Object e, StackTrace s) {
      error = e;
      stack = s;
      done = true;
    },
  );
  for (var i = 0; i < 300 && !done; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
  if (error != null) Error.throwWithStackTrace(error!, stack!);
  expect(done, isTrue, reason: 'the app-side work never finished');
  return result;
}

/// Answers flashcards until the summary shows and returns how many were
/// shown. [miss] decides, by position, which cards get "Pas encore".
Future<int> answerFlashcards(
  WidgetTester tester, {
  bool Function(int shown)? miss,
  int max = 40,
}) async {
  var shown = 0;
  while (byFlowKey(WidgetKeys.cartesCard).evaluate().isNotEmpty) {
    expect(shown, lessThan(max), reason: 'the session never ended');
    await tester.tap(byFlowKey(WidgetKeys.cartesCard));
    await tester.pump(const Duration(milliseconds: 600));
    final again = miss?.call(shown) ?? false;
    await tester.tap(
      byFlowKey(again ? WidgetKeys.gradeAgain : WidgetKeys.gradeKnew),
    );
    await settleFlow(tester, rounds: 4);
    shown++;
  }
  return shown;
}

/// Scrolls [target] into view, taps it like a finger would and settles.
Future<void> tapFlow(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(target);
  await settleFlow(tester);
}

/// The finder for a production `WidgetKeys` value.
Finder byFlowKey(String key) => find.byKey(ValueKey(key));

/// Pumps real time in small steps until [found] appears (Drift and asset
/// loads complete outside the fake clock). Fails with [what] otherwise.
Future<void> pumpUntilFound(
  WidgetTester tester,
  Finder found, {
  String? what,
  int attempts = 150,
}) async {
  for (var i = 0; i < attempts && found.evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  if (found.evaluate().isEmpty) {
    // Say where the app actually is, which a missing finder alone does not.
    final visible = find
        .byType(Text)
        .evaluate()
        .map((element) => (element.widget as Text).data)
        .whereType<String>()
        .take(25)
        .join(' | ');
    fail('${what ?? 'Waiting for $found'} — visible text: $visible');
  }
}

/// Unmounts the app so Drift streams and AppLinks close before teardown.
Future<void> closeFlowApp(WidgetTester tester) async {
  await unmountScreen(tester);
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pump();
}
