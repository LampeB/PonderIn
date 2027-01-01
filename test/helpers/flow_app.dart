// Shared launcher for the Flow layer (test/flows/): the real PonderInApp on
// the host, with an in-memory Drift database (or a database file, when a test
// relaunches the app with relaunchFlowApp) and no network. As in V1, there is
// no account: Supabase is never initialised, and the data belong to the local
// profile (V1-03, V1-04).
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
        TransactionExecutor,
        Value;
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
// ignore: implementation_imports
import 'package:google_fonts/src/google_fonts_base.dart' as google_fonts;
import 'package:http/http.dart' as http;
import 'package:ponderin/data/datasources/local/daos/local_profile_dao.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ponderin/app.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/presentation/widgets/hangul_text.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/presentation/providers/audio/audio_provider.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import 'package:ponderin/presentation/providers/notifications/notification_provider.dart';
import 'package:ponderin/presentation/providers/profile/first_launch_provider.dart';
import 'package:ponderin/presentation/widgets/app_shell.dart';
import 'package:ponderin/services/audio/audio_player_service.dart';
import 'package:ponderin/services/notifications/notification_service.dart';

import 'fake_remote.dart';
import 'pump_screen.dart';

/// The local profile of every flow's install, unless a flow launches a
/// first install (`profileId: null`), where the app creates its own.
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
  FlowReminders({this.exactAlarms = true});

  /// What Android answers about exact alarms.
  final bool exactAlarms;
  final daily = <(int, int)>[];

  /// The interface language of each daily reminder scheduled, in order.
  final dailyLanguages = <String?>[];
  int cancelledDaily = 0;

  /// A reminder touched by the learner, one value each.
  final taps = StreamController<int>.broadcast();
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
  Future<bool> exactAlarmsAllowed() async => exactAlarms;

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

/// The requests the app tried to send since the launch through Dart HTTP
/// clients: for a font (each launch forgets the fonts google_fonts already
/// loaded), or through a `dart:io` HTTP client,
/// recorded once as `dart-io:http-client` when the client is created, so a
/// client created by an earlier launch and kept is not seen again. Native
/// SDKs (platform channels) are not seen. Nothing leaves the host.
final flowRequests = <Uri>[];

/// Method calls the app made to the app_links plugin since the last launch.
/// V1 declares no link and must not even listen for one (V1-05).
final flowAppLinksCalls = <String>[];

class _RecordingHttpOverrides extends HttpOverrides {
  _RecordingHttpOverrides(this._inner);

  final HttpOverrides? _inner;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    flowRequests.add(Uri.parse('dart-io:http-client'));
    return _inner?.createHttpClient(context) ?? super.createHttpClient(context);
  }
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
/// served as `flutter test` serves it. Set it before [launchFlowApp] or
/// [relaunchFlowApp], which start with an empty asset cache. The test's end
/// restores the bundled assets.
void serveFlowAssets(Map<String, String> replaced) {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  void serve(Map<String, String> replaced) {
    final folder = Platform.environment['UNIT_TEST_ASSETS']!;
    final prefix = 'packages/${Platform.environment['APP_NAME']!}/';
    messenger.setMockMessageHandler('flutter/assets', (message) {
      var key = utf8.decode(message!.buffer.asUint8List());
      final Uint8List bytes;
      if (replaced[key] case final content?) {
        bytes = utf8.encode(content);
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

  serve(replaced);
  addTearDown(() => serve(const {}));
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

/// A phone whose storage runs out: while [full], SQLite refuses every write
/// of the app, as it does when the file cannot grow (SQLITE_FULL); reads
/// still work. Pass it to [launchFlowApp]. `integration/storage_full` proves
/// with SQLite's own refusal that such a write leaves nothing behind.
class FlowStorage extends QueryInterceptor {
  bool full = false;

  /// The storage runs out at the first write to this table.
  String? runsOutAt;

  /// How many writes were refused.
  int refused = 0;

  Future<T> _write<T>(String statement, Future<T> Function() write) async {
    if (runsOutAt case final table? when statement.contains(table)) full = true;
    if (!full) return write();
    refused++;
    throw SqliteException(13, 'database or disk is full');
  }

  /// Drift runs `insertReturning` and its kin as a select: a write too.
  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) => statement.toUpperCase().contains('RETURNING')
      ? _write(statement, () => super.runSelect(executor, statement, args))
      : super.runSelect(executor, statement, args);

  @override
  Future<void> runBatched(
    QueryExecutor executor,
    BatchedStatements statements,
  ) => _write(
    statements.statements.join(';'),
    () => super.runBatched(executor, statements),
  );

  @override
  Future<int> runInsert(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) => _write(statement, () => super.runInsert(executor, statement, args));

  @override
  Future<int> runUpdate(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) => _write(statement, () => super.runUpdate(executor, statement, args));

  @override
  Future<int> runDelete(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) => _write(statement, () => super.runDelete(executor, statement, args));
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

/// Launches the whole app on a phone-sized view, in French, with no account
/// and no network. The install's local profile is [profileId] when the
/// database has none yet; with `profileId: null`, the app creates its own, as
/// on a first install (or takes over the rows already in [databaseFile]).
/// A first install opens on the first launch screen ([startFirstLaunch]); an
/// install given a [profileId] is past it.
/// [preferences] seeds SharedPreferences (e.g. saved reminder settings).
/// [databaseFile] keeps the database on disk instead of in memory, so
/// [relaunchFlowApp] can reopen it. A [clock] replaces the one the app reads
/// for the study day and the streak (not the one of review dates, which is
/// the system's). [seed] writes rows in the database before the app starts.
/// [storage] can run out during the flow (not together with [crashRecorder]).
Future<FlowApp> launchFlowApp(
  WidgetTester tester, {
  Map<String, Object> preferences = const {},
  String? profileId = flowUserId,
  Future<void> Function(AppDatabase db)? seed,
  File? databaseFile,
  FlowCrashRecorder? crashRecorder,
  FlowStorage? storage,
  DateTime Function()? clock,
  bool testFont = false,
  bool exactAlarms = true,
}) async {
  flowRequests.clear();
  // google_fonts keeps, for the whole process, every font it started to
  // load: forget them, so each launch records its own font requests.
  google_fonts.clearCache();
  google_fonts.pendingFontFutures.clear();
  // [testFont]: google_fonts finds no font file and its download is held, so
  // the text keeps the test font of `flutter test` (solid glyphs) and
  // settleFlow does not wait for fonts. Only for a measure of colours that
  // the anti-aliasing of the real glyphs makes unstable (contrast).
  google_fonts.assetManifest = testFont ? const _NoFontManifest() : null;
  _fontsHeld = testFont;
  // A font download is recorded, and never answered. Since V1-07 every font
  // the app uses is found in its assets first (assets/google_fonts/), so a
  // V1 journey records none: a recorded request is a font missing there.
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
  SharedPreferences.setMockInitialValues({
    if (profileId != null) FirstLaunchNotifier.doneKey: true,
    ...preferences,
  });

  final messenger = tester.binding.defaultBinaryMessenger;
  flowAppLinksCalls.clear();
  for (final name in [
    'com.llfbandit.app_links/messages',
    'com.llfbandit.app_links/events',
  ]) {
    final channel = MethodChannel(name);
    messenger.setMockMethodCallHandler(channel, (call) async {
      flowAppLinksCalls.add('$name ${call.method}');
      return null;
    });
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
  });

  final executor = databaseFile == null
      ? NativeDatabase.memory()
      : NativeDatabase(databaseFile);
  final interceptor = crashRecorder ?? storage;
  final db = AppDatabase.forTesting(
    interceptor == null ? executor : executor.interceptWith(interceptor),
  );
  addTearDown(db.close);
  if (profileId != null) {
    await tester.runAsync(() async {
      if (await db.localProfileDao.current() != null) return;
      await db
          .into(db.localProfileTable)
          .insert(
            LocalProfileTableData(
              id: profileId,
              createdAt: DateTime(2026),
              source: LocalProfileSource.created.value,
            ),
          );
    });
  }
  if (seed != null) await tester.runAsync(() => seed(db));
  final reminders = FlowReminders(exactAlarms: exactAlarms);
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
          reminderTapsProvider.overrideWith((ref) => reminders.taps.stream),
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
/// closing time.) The new launch writes no profile: the app reads the one
/// the file holds, or creates it as a first V1 launch would. [clock] is the
/// one of [launchFlowApp]: without it, the new launch reads the system's.
Future<FlowApp> relaunchFlowApp(
  WidgetTester tester,
  FlowApp app, {
  FlowSnapshot? killedAt,
  DateTime Function()? clock,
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
    return values;
  });
  return launchFlowApp(
    tester,
    preferences: saved!,
    databaseFile: file,
    profileId: null,
    clock: clock,
  );
}

/// Lets Drift, asset loads and short animations finish: real async work
/// runs outside the fake clock, so alternate both for [rounds]. Then waits
/// for the fonts the screen started to load (the bundled ones, V1-07) and
/// lays the screen out again with them, so a measure does not depend on how
/// fast the machine loaded a font. A font still loading after 5 seconds (a
/// download the flow app holds: a font missing from assets/google_fonts/)
/// fails the test.
Future<void> settleFlow(WidgetTester tester, {int rounds = 6}) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 200));
  }
  if (_fontsHeld) return;
  await tester.runAsync(
    () => GoogleFonts.pendingFonts().timeout(
      const Duration(seconds: 5),
      onTimeout: () => fail(
        'a font still loads after 5 s: is a google_fonts weight missing '
        'from assets/google_fonts/? Requests: $flowRequests',
      ),
    ),
  );
  await tester.pump();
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

/// Presses « Commencer » on the first launch screen, with the languages shown.
Future<void> startFirstLaunch(WidgetTester tester) async {
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenFirstLaunch));
  await tapFlow(tester, byFlowKey(WidgetKeys.firstLaunchStart));
}

/// Opens the sessions studied, from Me.
Future<void> openFlowSessions(WidgetTester tester) async {
  await tapFlow(tester, byFlowKey(WidgetKeys.navTab('profile')));
  await tapFlow(tester, byFlowKey(WidgetKeys.profileTileSessions));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenSessions));
}

/// Opens the menu of [word] in the edit mode of a list, then taps [key] there.
Future<void> tapInWordMenu(
  WidgetTester tester,
  String word,
  String Function(String) key,
) async {
  await tapFlow(tester, byFlowKey(WidgetKeys.conceptMenu(word)));
  await tapFlow(tester, byFlowKey(key(word)));
}

/// Answers the hangul exercise on screen, right or wrong: the first choice, or
/// for a syllable to build its first letter.
Future<void> answerScriptExercise(WidgetTester tester) async {
  final choice = byFlowKey(WidgetKeys.scriptChoice(0));
  if (choice.evaluate().isNotEmpty) {
    await tapFlow(tester, choice);
  } else {
    await tapFlow(tester, byFlowKey(WidgetKeys.scriptChip(0)));
    await tapFlow(tester, byFlowKey(WidgetKeys.scriptCheck));
  }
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
  await createFlowList(tester, name);
  await tapUncovered(tester, find.text(name));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
}

/// Creates the list [name] from the home screen: the lists screen shows it.
Future<void> createFlowList(WidgetTester tester, String name) async {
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
  await scrollListsTo(tester, find.text(name));
}

/// Taps the first point of [target] that is not under another widget, as a
/// finger would.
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

/// Scrolls the lists screen from its top until [target] is built. The rows are
/// built lazily, and lists changed in the same second (the starter lists, and
/// one made at once) come in the order they were made: it may be the last.
Future<void> scrollListsTo(WidgetTester tester, Finder target) async {
  final list = find.descendant(
    of: byFlowKey(WidgetKeys.screenLists),
    matching: find.byType(CustomScrollView),
  );
  await pumpUntilFound(tester, list);
  await tester.drag(list, const Offset(0, 5000));
  await settleFlow(tester);
  for (var step = 0; step < 40 && target.evaluate().isEmpty; step++) {
    await tester.drag(list, const Offset(0, -200));
    await settleFlow(tester);
  }
  await pumpUntilFound(tester, target);
}

/// The name of the list [id] on the lists screen, on its row or on the large
/// card: both are keyed by the id. It opens the list.
Finder flowListName(String id) => find
    .descendant(of: find.byKey(ValueKey(id)), matching: find.byType(HangulText))
    .first;

/// Opens the list [id] from the lists screen and asks for its deletion: the
/// dialog waits for an answer.
Future<void> askToDeleteFlowList(WidgetTester tester, String id) async {
  await tapUncovered(tester, flowListName(id));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
  await tapFlow(tester, byFlowKey(WidgetKeys.listDetailEdit));
  await tapFlow(tester, byFlowKey(WidgetKeys.listDetailDelete));
  await pumpUntilFound(tester, find.text('Supprimer la liste ?'));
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

/// Creates "Au marché" with five words and opens it. Ten cards make one
/// practice, so each practice asks every card exactly once.
Future<void> openMarketList(WidgetTester tester) async {
  await openNewFlowList(tester, 'Au marché');
  for (final (french, korean) in [
    ('pomme', '사과'),
    ('poire', '배'),
    ('raisin', '포도'),
    ('fraise', '딸기'),
    ('pêche', '복숭아'),
  ]) {
    await addFlowWord(tester, french, korean);
  }
}

/// Moves the stored dates of the learner's progress, sessions and answers
/// back by [elapsed], as if that much time had passed for the review
/// schedule. Study days, the streak and list or word dates are not moved:
/// this stands in for a clock only on the paths of spaced review.
Future<void> passFlowTime(WidgetTester tester, FlowApp app, Duration elapsed) =>
    whileFlowSettles(
      tester,
      app.db.transaction(() async {
        DateTime? back(DateTime? date) => date?.subtract(elapsed);
        for (final row
            in await app.db.select(app.db.variantProgressTable).get()) {
          await app.db
              .update(app.db.variantProgressTable)
              .replace(
                row.copyWith(
                  lastReview: Value(back(row.lastReview)),
                  nextReview: Value(back(row.nextReview)),
                  createdAt: back(row.createdAt),
                  updatedAt: back(row.updatedAt),
                ),
              );
        }
        for (final row in await app.db.select(app.db.quizSessionsTable).get()) {
          await app.db
              .update(app.db.quizSessionsTable)
              .replace(row.copyWith(completedAt: back(row.completedAt)));
        }
        for (final row in await app.db.select(app.db.reviewEventsTable).get()) {
          await app.db
              .update(app.db.reviewEventsTable)
              .replace(row.copyWith(createdAt: back(row.createdAt)));
        }
      }),
    );

/// The [cards] rows of [rows], read in the time zone of the last grade: each
/// card was asked [reps] times, and its next review is a whole number
/// of days ahead, with a finite positive stability.
void expectSoundSchedule(
  List<VariantProgressTableData> rows, {
  required int cards,
  required int reps,
}) {
  final now = DateTime.now();
  expect(rows, hasLength(cards));
  for (final row in rows) {
    expect(row.reps, reps, reason: row.variantId);
    expect(row.elapsedDays, greaterThanOrEqualTo(0), reason: row.variantId);
    expect(row.scheduledDays, greaterThan(0), reason: row.variantId);
    expect(row.stability.isFinite, isTrue, reason: row.variantId);
    expect(row.stability, greaterThan(0), reason: row.variantId);
    expect(row.difficulty.isFinite, isTrue, reason: row.variantId);
    expect(row.nextReview!.isAfter(now), isTrue, reason: row.variantId);
    expect(row.lastReview!.isAfter(now), isFalse, reason: row.variantId);
    // Stored to the second, so allow the second the two dates may straddle.
    // Calendar days, not 24-hour ones: a clock change may be in between.
    // Computed here, not with the scheduler's own function.
    final last = row.lastReview!;
    final planned = DateTime(
      last.year,
      last.month,
      last.day + row.scheduledDays,
      last.hour,
      last.minute,
      last.second,
    );
    expect(
      row.nextReview!.difference(planned).inSeconds.abs(),
      lessThanOrEqualTo(1),
      reason: '${row.variantId}: ${row.nextReview} instead of $planned',
    );
  }
}

/// Unmounts the app so Drift streams and AppLinks close before teardown.
Future<void> closeFlowApp(WidgetTester tester) async {
  await unmountScreen(tester);
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pump();
}

/// The switch of the daily reminder.
Finder flowDailyReminderSwitch() => find.descendant(
  of: byFlowKey(WidgetKeys.reminderDaily),
  matching: find.byType(Switch),
);

/// Whether the running flow app keeps the test font (`launchFlowApp(testFont:
/// true)`): settleFlow then has no font to wait for.
var _fontsHeld = false;

/// An asset manifest that lists no file, so google_fonts finds no bundled
/// font (see `launchFlowApp(testFont:)`).
class _NoFontManifest implements AssetManifest {
  const _NoFontManifest();

  @override
  List<String> listAssets() => const [];

  @override
  List<AssetMetadata>? getAssetVariants(String key) => null;
}
