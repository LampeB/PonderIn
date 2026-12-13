// Shared launcher for the Flow layer (test/flows/): the real PonderInApp on
// the host, with an in-memory Drift database (or a database file, when a test
// relaunches the app with relaunchFlowApp) and no network. Supabase is
// initialised against a local fake HTTP client and a restored local session,
// because the current app still routes on a signed-in account (V1-03/V1-04
// will replace that with a local identity).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audioplayers_platform_interface/audioplayers_platform_interface.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/drift.dart'
    show
        ApplyInterceptor,
        BatchedStatements,
        QueryExecutor,
        QueryInterceptor,
        TransactionExecutor;
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: implementation_imports
import 'package:google_fonts/src/google_fonts_base.dart' as google_fonts;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import 'package:ponderin/app.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/presentation/providers/audio/audio_provider.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import 'package:ponderin/presentation/providers/notifications/notification_provider.dart';
import 'package:ponderin/presentation/widgets/app_shell.dart';
import 'package:ponderin/services/audio/audio_player_service.dart';
import 'package:ponderin/services/notifications/notification_service.dart';

import 'fake_remote.dart';
import 'pump_screen.dart';

/// The learner restored by every flow.
const flowUserId = 'flow-learner';

/// The interface languages of the app, as `PonderInLocalization` lists them.
const flowAppLanguages = ['fr', 'en', 'es', 'de', 'it', 'ja', 'ko'];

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

  /// The interface language of each daily reminder scheduled, in order.
  final dailyLanguages = <String?>[];
  int cancelledDaily = 0;
  int permissionRequests = 0;

  @override
  Future<void> scheduleDailyReminder({
    int hour = 9,
    int minute = 0,
    Locale? locale,
  }) async {
    daily.add((hour, minute));
    dailyLanguages.add(locale?.languageCode);
  }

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

/// The device voice, silenced: records what the quiz asks it to say, and in
/// which language.
class FlowAudio implements AudioPlayerService {
  final spoken = <(String, String)>[];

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
  }) async {
    spoken.add((text, langCode));
  }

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

/// Answers the few Supabase reads made at start-up with a fresh profile
/// (plus [profile]'s fields) and empty tables; any other request gets an
/// empty answer. Without [network], every request fails as on a phone with
/// no connection. Nothing leaves the host.
http.Client _offlineSupabase(
  Map<String, Object?> profile,
  bool network, [
  FlowServer? server,
]) => MockClient((request) async {
  flowRequests.add(request.url);
  if (!network || server?.reachable == false) {
    throw http.ClientException('no network', request.url);
  }
  if (request.url.path == '/rest/v1/profiles') {
    return _json(request, [
      {
        'id': flowUserId,
        'username': 'Learner',
        ...profile,
        ...?server?.profile,
      },
    ]);
  }
  if (server != null && request.url.path == '/rest/v1/rpc/record_study_day') {
    final params = jsonDecode(request.body) as Map<String, dynamic>;
    server.recordStudyDay(params['p_study_date'] as String);
    return http.Response('', 204, request: request);
  }
  return _json(request, []);
});

/// The requests the app tried to send since the launch through Dart HTTP
/// clients: to the account's server, for a font (each launch forgets the
/// fonts google_fonts already loaded), or through a `dart:io` HTTP client,
/// recorded once as `dart-io:http-client` when the client is created, so a
/// client created by an earlier launch and kept is not seen again. Native
/// SDKs (platform channels) are not seen. Nothing leaves the host.
final flowRequests = <Uri>[];

class _RecordingHttpOverrides extends HttpOverrides {
  _RecordingHttpOverrides(this._inner);

  final HttpOverrides? _inner;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    flowRequests.add(Uri.parse('dart-io:http-client'));
    return _inner?.createHttpClient(context) ?? super.createHttpClient(context);
  }
}

/// The account's server, for flows that follow what it records: its profile
/// (the streak fields), whether the phone can reach it, and the study days
/// replayed to it. `record_study_day` updates the profile as the server's
/// function does for days in order (`supabase/migrations/022_study_days.sql`).
class FlowServer {
  FlowServer({int currentStreak = 0, String? lastStudyDate})
    : profile = {
        'current_streak': currentStreak,
        'last_study_date': lastStudyDate,
      };

  final Map<String, Object?> profile;
  bool reachable = true;
  final studyDays = <String>[];

  int get currentStreak => profile['current_streak']! as int;

  void recordStudyDay(String day) {
    studyDays.add(day);
    final last = profile['last_study_date'] as String?;
    if (last == day) return;
    if (last != null && day.compareTo(last) < 0) {
      throw UnsupportedError('FlowServer models study days in order only');
    }
    final yesterday = DateTime.parse(
      '${day}T00:00:00Z',
    ).subtract(const Duration(days: 1)).toIso8601String().substring(0, 10);
    profile['current_streak'] = last == yesterday ? currentStreak + 1 : 1;
    profile['last_study_date'] = day;
  }
}

/// Whether the current launch's Supabase is still up: a relaunch disposes it
/// early, and disposing twice throws.
bool _supabaseLive = false;

Future<void> _disposeSupabase() async {
  if (!_supabaseLive) return;
  _supabaseLive = false;
  await sb.Supabase.instance.dispose();
}

/// A launched app: its database and the reminder recorder.
class FlowApp {
  FlowApp(this.db, this.reminders, this.audio, {this.databaseFile});

  final AppDatabase db;
  final FlowReminders reminders;
  final FlowAudio audio;

  /// The file behind [db], when the flow relaunches the app on it.
  final File? databaseFile;
}

/// Serves [replaced] (asset key → file content) in place of the bundled
/// assets, as a new release of the app would ship them; every other asset is
/// served as `flutter test` serves it. [added] (asset key → file) are served
/// too and listed in the asset manifest, as assets the app does not bundle
/// (the golden layer's fonts). Set it before [launchFlowApp] or
/// [relaunchFlowApp], which start with an empty asset cache. The test's end
/// restores the bundled assets.
void serveFlowAssets(
  Map<String, String> replaced, {
  Map<String, File> added = const {},
}) {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  void serve(Map<String, String> replaced, Map<String, File> added) {
    final folder = Platform.environment['UNIT_TEST_ASSETS']!;
    final prefix = 'packages/${Platform.environment['APP_NAME']!}/';
    messenger.setMockMessageHandler('flutter/assets', (message) {
      var key = utf8.decode(message!.buffer.asUint8List());
      final Uint8List bytes;
      if (replaced[key] case final content?) {
        bytes = utf8.encode(content);
      } else if (added[key] case final file?) {
        bytes = file.readAsBytesSync();
      } else if (key == 'AssetManifest.bin' && added.isNotEmpty) {
        final bundled = File('$folder/$key').readAsBytesSync();
        final manifest = Map<Object?, Object?>.of(
          const StandardMessageCodec().decodeMessage(
                bundled.buffer.asByteData(),
              )
              as Map<Object?, Object?>,
        );
        for (final asset in added.keys) {
          manifest[asset] = [
            {'asset': asset},
          ];
        }
        final encoded = const StandardMessageCodec().encodeMessage(manifest)!;
        return SynchronousFuture(encoded);
      } else {
        var asset = File('$folder/$key');
        if (!asset.existsSync() && key.startsWith(prefix)) {
          key = key.replaceFirst(prefix, '');
          asset = File('$folder/$key');
        }
        if (!asset.existsSync()) return null;
        bytes = asset.readAsBytesSync();
      }
      return SynchronousFuture(bytes.buffer.asByteData());
    });
  }

  serve(replaced, added);
  addTearDown(() => serve(const {}, const {}));
}

/// A database file that outlives one launch, removed after the test.
File flowDatabaseFile() {
  final dir = Directory.systemTemp.createTempSync('flow_db_');
  addTearDown(() => dir.deleteSync(recursive: true));
  return File('${dir.path}/app.sqlite');
}

/// What the database file held on disk at one moment of a flow: the files a
/// phone keeps when the OS kills the app right then.
typedef FlowSnapshot = ({
  /// The copy of the database file, beside a copy of its journal.
  File file,

  /// Whether a write transaction was still open: the app was killed in the
  /// middle of it.
  bool inTransaction,
});

/// Takes a [FlowSnapshot] of the database file after every write while
/// [recording], as if the OS killed the app right after that write. Pass it
/// to [launchFlowApp] with a `databaseFile`.
///
/// The database runs on the test's isolate, so a copy taken between two
/// statements is exactly what SQLite left on disk: the file and its rollback
/// journal. Not counted as a transaction: `exclusively` blocks, which the
/// app does not use. For the small transactions of the flows, SQLite keeps an open
/// transaction's pages in its cache until the commit, so the file holds
/// none of it yet; a transaction large enough to spill pages would leave
/// them in the file with a journal, which SQLite rolls back when the copy
/// is opened (not exercised by these flows).
class FlowCrashRecorder extends QueryInterceptor {
  FlowCrashRecorder(this.databaseFile);

  final File databaseFile;
  final snapshots = <FlowSnapshot>[];
  bool recording = false;
  int _depth = 0;

  /// Kills the app now: returns what the database file holds on disk at
  /// this moment, whether [recording] or not.
  FlowSnapshot killNow() {
    _snapshot(always: true);
    return snapshots.last;
  }

  void _snapshot({bool always = false}) {
    if (!recording && !always) return;
    final folder = Directory(
      '${databaseFile.parent.path}/kill-${snapshots.length}',
    )..createSync();
    final name = databaseFile.uri.pathSegments.last;
    for (final suffix in ['', '-journal', '-wal', '-shm']) {
      final source = File('${databaseFile.path}$suffix');
      if (source.existsSync()) source.copySync('${folder.path}/$name$suffix');
    }
    snapshots.add((
      file: File('${folder.path}/$name'),
      inTransaction: _depth > 0,
    ));
  }

  Future<T> _write<T>(Future<T> write) async {
    final result = await write;
    _snapshot();
    return result;
  }

  @override
  TransactionExecutor beginTransaction(QueryExecutor parent) {
    _depth++;
    return super.beginTransaction(parent);
  }

  @override
  Future<void> commitTransaction(TransactionExecutor inner) async {
    await super.commitTransaction(inner);
    _depth--;
    _snapshot();
  }

  @override
  Future<void> rollbackTransaction(TransactionExecutor inner) async {
    await super.rollbackTransaction(inner);
    _depth--;
    _snapshot();
  }

  /// Drift runs `insertReturning` and its kin as a select: a write too.
  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    final rows = super.runSelect(executor, statement, args);
    return statement.toUpperCase().contains('RETURNING') ? _write(rows) : rows;
  }

  @override
  Future<void> runBatched(
    QueryExecutor executor,
    BatchedStatements statements,
  ) => _write(super.runBatched(executor, statements));

  @override
  Future<void> runCustom(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) => _write(super.runCustom(executor, statement, args));

  @override
  Future<int> runInsert(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) => _write(super.runInsert(executor, statement, args));

  @override
  Future<int> runUpdate(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) => _write(super.runUpdate(executor, statement, args));

  @override
  Future<int> runDelete(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) => _write(super.runDelete(executor, statement, args));
}

/// Numbers the throwaway copies of [readFlowSnapshot].
var _reads = 0;

/// Opens a throwaway copy of [snapshot] outside the app, as the app would
/// after the kill, and returns what [read] finds in it. The snapshot itself
/// stays as the kill left it, journal included, for [relaunchFlowApp].
Future<T> readFlowSnapshot<T>(
  WidgetTester tester,
  FlowSnapshot snapshot,
  Future<T> Function(AppDatabase db) read,
) async =>
    (await tester.runAsync(() async {
          final folder = Directory(
            '${snapshot.file.parent.path}/read-${_reads++}',
          )..createSync();
          final copy = File(
            '${folder.path}/${snapshot.file.uri.pathSegments.last}',
          );
          for (final suffix in ['', '-journal', '-wal', '-shm']) {
            final source = File('${snapshot.file.path}$suffix');
            if (source.existsSync()) source.copySync('${copy.path}$suffix');
          }
          final db = AppDatabase.forTesting(NativeDatabase(copy));
          try {
            return await read(db);
          } finally {
            await db.close();
          }
        }))
        as T;

/// Launches the whole app on a phone-sized view, in French, signed in as
/// [flowUserId] unless [signedIn] is false. [preferences] seeds
/// SharedPreferences (e.g. saved reminder settings). [databaseFile] keeps
/// the database on disk instead of in memory, so [relaunchFlowApp] can
/// reopen it. [profile] adds fields to the server profile; without
/// [network], the server cannot be reached. A [server] follows the streak
/// and can be cut off and reached again during the flow. A [clock] replaces
/// the one the app reads for the study day and the streak (not the one of
/// review dates, which is the system's).
Future<FlowApp> launchFlowApp(
  WidgetTester tester, {
  Map<String, Object> preferences = const {},
  bool signedIn = true,
  File? databaseFile,
  Map<String, Object?> profile = const {},
  bool network = true,
  FlowServer? server,
  FlowCrashRecorder? crashRecorder,
  DateTime Function()? clock,
}) async {
  flowRequests.clear();
  // google_fonts keeps, for the whole process, every font it started to
  // load: forget them, so each launch records its own font requests.
  google_fonts.clearCache();
  google_fonts.pendingFontFutures.clear();
  google_fonts.assetManifest = null;
  // A font download is recorded, and never answered: the fallback font
  // stays, as the contrast measures need.
  final fontClient = google_fonts.httpClient;
  google_fonts.httpClient = MockClient((request) {
    flowRequests.add(request.url);
    return Completer<http.Response>().future;
  });
  addTearDown(() => google_fonts.httpClient = fontClient);
  final httpOverrides = HttpOverrides.current;
  // A relaunch finds the previous launch's recorder: wrap what it wraps.
  HttpOverrides.global = _RecordingHttpOverrides(
    httpOverrides is _RecordingHttpOverrides
        ? httpOverrides._inner
        : httpOverrides,
  );
  addTearDown(() => HttpOverrides.global = httpOverrides);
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
    for (final code in flowAppLanguages) {
      translations[code] =
          jsonDecode(
                await rootBundle.loadString('assets/translations/$code.json'),
              )
              as Map<String, dynamic>;
    }
    await sb.Supabase.initialize(
      url: 'https://offline.example.test',
      publishableKey: 'flow-test',
      httpClient: _offlineSupabase(profile, network, server),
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
  _supabaseLive = true;
  addTearDown(_disposeSupabase);

  final executor = databaseFile == null
      ? NativeDatabase.memory()
      : NativeDatabase(databaseFile);
  final db = AppDatabase.forTesting(
    crashRecorder == null ? executor : executor.interceptWith(crashRecorder),
  );
  addTearDown(db.close);
  final reminders = FlowReminders();
  final audio = FlowAudio();
  await tester.pumpWidget(
    EasyLocalization(
      // As in the app (PonderInLocalization): every interface language,
      // French for a missing key.
      supportedLocales: [for (final code in flowAppLanguages) Locale(code)],
      fallbackLocale: const Locale('fr'),
      useFallbackTranslations: true,
      startLocale: const Locale('fr'),
      path: 'assets/translations',
      assetLoader: _BundledTranslations(translations),
      // As in the app: the chosen language is saved and restored at launch.
      saveLocale: true,
      child: ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          if (clock != null) notificationClockProvider.overrideWithValue(clock),
          vocabularyRemoteProvider.overrideWithValue(FakeRemote()),
          notificationServiceProvider.overrideWithValue(reminders),
          audioPlayerServiceProvider.overrideWith((ref) => audio),
          pushOnReconnectProvider.overrideWith((ref) {}),
          connectivityStreamProvider.overrideWith(
            (ref) => Stream.value([ConnectivityResult.none]),
          ),
        ],
        child: const PonderInApp(),
      ),
    ),
  );
  await tester.pump();
  return FlowApp(db, reminders, audio, databaseFile: databaseFile);
}

/// Closes [app] cleanly (widgets unmounted, database closed), then launches
/// the app again on the same database file and the same saved preferences.
/// It does not simulate a kill by the OS, which runs no dispose and no close:
/// a write made while closing would survive here and be lost on a phone.
/// For a kill, pass a [killedAt] snapshot of a [FlowCrashRecorder]: the new
/// launch opens that copy of the database instead, so nothing written after
/// it, closing included, survives. (Saved preferences are still read at
/// closing time.) [profile] and [network] apply to the new launch.
Future<FlowApp> relaunchFlowApp(
  WidgetTester tester,
  FlowApp app, {
  Map<String, Object?> profile = const {},
  bool network = true,
  FlowSnapshot? killedAt,
}) async {
  final file = killedAt?.file ?? app.databaseFile;
  if (file == null) {
    throw StateError('launch with databaseFile to relaunch the app');
  }
  await closeFlowApp(tester);
  final saved = await tester.runAsync(() async {
    final prefs = await SharedPreferences.getInstance();
    final values = {for (final key in prefs.getKeys()) key: prefs.get(key)!};
    await app.db.close();
    await _disposeSupabase();
    return values;
  });
  return launchFlowApp(
    tester,
    preferences: saved!,
    databaseFile: file,
    profile: profile,
    network: network,
  );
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

/// Creates a list from the lists tab and opens it.
Future<void> openNewFlowList(WidgetTester tester, String name) async {
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
  await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenLists));
  await tapFlow(tester, byFlowKey(WidgetKeys.listsFab));
  await tester.enterText(byFlowKey(WidgetKeys.listNameField), name);
  await tapFlow(tester, byFlowKey(WidgetKeys.listNameConfirm));
  // The dialog's field holds the name too: wait for it to close.
  for (var i = 0; i < 50; i++) {
    if (byFlowKey(WidgetKeys.listNameField).evaluate().isEmpty) break;
    await settleFlow(tester);
  }
  expect(byFlowKey(WidgetKeys.listNameField), findsNothing);
  await pumpUntilFound(tester, find.text(name));
  await tapUncovered(tester, find.text(name));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
}

/// Taps the first point of [target] that is not under another widget, as a
/// finger would. Lists sort by last change and seeded lists can tie, so the
/// new list can land last, where the "new list" button covers its middle.
Future<void> tapUncovered(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await settleFlow(tester);
  final box = tester.renderObject(target);
  final rect = tester.getRect(target);
  for (var y = rect.top + 1; y < rect.bottom; y += 2) {
    for (var x = rect.left + 1; x < rect.right; x += 4) {
      final hits = tester.hitTestOnBinding(Offset(x, y));
      if (hits.path.any((entry) => identical(entry.target, box))) {
        await tester.tapAt(Offset(x, y));
        await settleFlow(tester);
        return;
      }
    }
  }
  fail('every point of $target is covered');
}

/// Adds a word pair to the open list through the add dialog.
Future<void> addFlowWord(
  WidgetTester tester,
  String french,
  String korean,
) async {
  await tapFlow(tester, byFlowKey(WidgetKeys.listDetailAddWord));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.addWordFr));
  await tester.enterText(byFlowKey(WidgetKeys.addWordFr), french);
  await tester.enterText(byFlowKey(WidgetKeys.addWordKo), korean);
  await tapFlow(tester, byFlowKey(WidgetKeys.addWordConfirm));
  // On a small screen with large text, the new word can sit below the fold.
  await pumpUntilFound(tester, find.text(korean, skipOffstage: false));
}

/// Answers the native file picker with the next queued path.
class FlowFilePicker extends FilePicker {
  final paths = <String>[];

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    int compressionQuality = 30,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    if (paths.isEmpty) return null;
    final path = paths.removeAt(0);
    return FilePickerResult([
      PlatformFile(path: path, name: path.split('/').last, size: 0),
    ]);
  }
}

/// Unmounts the app so Drift streams and AppLinks close before teardown.
Future<void> closeFlowApp(WidgetTester tester) async {
  await unmountScreen(tester);
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pump();
}

/// The "Rappel d'étude" switch of the notifications screen (French UI).
Finder flowDailyReminderSwitch() => find.descendant(
  of: find.ancestor(
    of: find.text("Rappel d'étude"),
    matching: find.byWidgetPredicate(
      (widget) => widget.runtimeType.toString() == '_SwitchTile',
    ),
  ),
  matching: find.byType(Switch),
);
