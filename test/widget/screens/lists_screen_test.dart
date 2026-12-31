// ignore_for_file: invalid_use_of_internal_member
import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
// ignore: implementation_imports — hold font downloads while host file I/O runs.
import 'package:google_fonts/src/google_fonts_base.dart' as google_fonts;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_router/go_router.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/core/languages.dart';
import 'package:ponderin/core/errors/app_exception.dart';
import 'package:ponderin/core/errors/failure.dart';
import 'package:ponderin/data/seed/starter_seeder.dart';
import 'package:ponderin/domain/entities/app_user.dart';
import 'package:ponderin/domain/entities/vocabulary_list.dart';
import 'package:ponderin/presentation/providers/auth/auth_provider.dart';
import 'package:ponderin/presentation/providers/profile/local_profile_provider.dart';
import 'package:ponderin/presentation/providers/settings/default_pair_provider.dart';
import 'package:ponderin/presentation/providers/settings/create_list_pair_provider.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/data/repositories/vocabulary_repository_impl.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import 'package:ponderin/presentation/providers/purchases/purchase_provider.dart';
import 'package:ponderin/presentation/screens/lists/lists_screen.dart';
import '../../helpers/fake_remote.dart';
import '../../helpers/pump_screen.dart';

/// Lists screen against a REAL repository on in-memory drift: tiles render
/// from the live stream, the FAB dialog creates and persists a list, tiles
/// navigate to detail, and the free-plan quota path routes to /paywall.
class _NoopSeeder implements StarterSeeder {
  @override
  Future<void> ensureSeededForPair(String source, String target) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PendingListRepository extends VocabularyRepositoryImpl {
  _PendingListRepository(AppDatabase db, String ownerId)
    : super(db.vocabularyListDao, db.conceptDao, FakeRemote(), ownerId, db);

  Completer<void>? finishCreate;
  bool committed = false;
  AppException? createError;
  AppException? importError;
  Object? readError;

  @override
  Future<Result<VocabularyList>> importFromJson(
    Map<String, dynamic> json, {
    String origin = 'user',
  }) async {
    if (importError case final error?) return Failure(error);
    return super.importFromJson(json, origin: origin);
  }

  @override
  Stream<List<VocabularyList>> watchMyLists() =>
      readError == null ? super.watchMyLists() : Stream.error(readError!);

  @override
  Future<Result<VocabularyList>> createList({
    required String name,
    String? description,
    String langA = 'fr',
    String langB = 'ko',
  }) async {
    if (createError case final error?) return Failure(error);
    final result = await super.createList(
      name: name,
      description: description,
      langA: langA,
      langB: langB,
    );
    committed = result.isSuccess;
    await finishCreate?.future;
    return result;
  }
}

/// Picker that cancels, fails like a picker already open, or returns [path].
class _ImportPicker extends FilePicker {
  _ImportPicker({this.path, this.error});
  final String? path;
  final Object? error;
  int calls = 0;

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
    calls++;
    if (error case final error?) throw error;
    final path = this.path;
    if (path == null) return null;
    return FilePickerResult([
      PlatformFile(path: path, name: path.split('/').last, size: 0),
    ]);
  }
}

void main() {
  setUpAll(initTestLocalization);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  late AppDatabase db;
  late _PendingListRepository repo;
  String? pushedRoute;
  final activeOwner = StateProvider((_) => 'u');
  const coveringRoute = Key('covering-route');

  Future<void> pump(
    WidgetTester tester, {
    List<String> seedLists = const [],
    bool premium = true,
    Object? readError,
    // The share link and the subscription offer exist only with accounts
    // (V2); V1, the default, has neither (OFF-12).
    bool accounts = false,
    bool subscriptions = false,
  }) async {
    pushedRoute = null;
    late _PendingListRepository other;
    await tester.runAsync(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      repo = _PendingListRepository(db, 'u')..readError = readError;
      other = _PendingListRepository(db, 'v');
      for (final name in seedLists) {
        await repo.createList(name: name);
      }
    });
    await pumpScreen(
      tester,
      screen: const ListsScreen(),
      overrides: [
        currentUserProvider.overrideWith((ref) {
          final id = ref.watch(activeOwner);
          return AppUser(
            id: id,
            email: '',
            username: id,
            createdAt: DateTime(2026),
          );
        }),
        localOwnerIdProvider.overrideWith((ref) => ref.watch(activeOwner)),
        vocabularyRepositoryProvider.overrideWith(
          (ref) => ref.watch(activeOwner) == 'u' ? repo : other,
        ),
        isPremiumProvider.overrideWithValue(premium),
        accountsEnabledProvider.overrideWithValue(accounts),
        subscriptionsEnabledProvider.overrideWithValue(subscriptions),
        starterSeederProvider.overrideWithValue(_NoopSeeder()),
        appDatabaseProvider.overrideWithValue(db),
        vocabularyRemoteProvider.overrideWithValue(FakeRemote()),
      ],
      routes: [
        GoRoute(
          path: '/import',
          builder: (_, _) => const Scaffold(key: coveringRoute),
        ),
        for (final r in ['/lists/:id', '/paywall'])
          GoRoute(
            path: r,
            pageBuilder: (_, state) {
              pushedRoute = state.uri.toString();
              return const MaterialPage<void>(
                child: Scaffold(body: SizedBox()),
              );
            },
          ),
      ],
    );
  }

  Finder byKey(String key) => find.byKey(ValueKey(key));

  testWidgets('renders seeded lists', (tester) async {
    await pump(tester, seedLists: ['Animaux', 'Cuisine']);

    expect(byKey(WidgetKeys.screenLists), findsOneWidget);
    expect(find.text('Animaux'), findsOneWidget);
    expect(find.text('Cuisine'), findsOneWidget);
    await unmountScreen(tester);
  });

  testWidgets('FAB dialog creates a list, shows its tile and persists it', (
    tester,
  ) async {
    await pump(tester);

    await tester.tap(byKey(WidgetKeys.listsFab));
    await tester.pumpAndSettle();
    await tester.enterText(byKey(WidgetKeys.listNameField), 'Voyage');
    await tester.tap(byKey(WidgetKeys.listNameConfirm));
    await tester.pumpAndSettle();

    expect(find.text('Voyage'), findsOneWidget);
    final rows = await tester.runAsync(
      () => db.vocabularyListDao.getUnsyncedLists(),
    ); // freshly created lists are unsynced
    expect(rows!.map((r) => r.name), contains('Voyage'));
    await unmountScreen(tester);
  });

  Future<void> createNamed(WidgetTester tester, String name) async {
    await tester.tap(byKey(WidgetKeys.listsFab));
    await tester.pumpAndSettle();
    await tester.enterText(byKey(WidgetKeys.listNameField), name);
    await tester.tap(byKey(WidgetKeys.listNameConfirm));
    await tester.pumpAndSettle();
  }

  Future<List<String>> storedNames(WidgetTester tester) async =>
      (await tester.runAsync(
        () => repo.watchMyLists().first,
      ))!.map((list) => list.name).toList();

  testWidgets('an empty or blank name creates nothing', (tester) async {
    await pump(tester);
    await tester.tap(byKey(WidgetKeys.listsFab));
    await tester.pumpAndSettle();
    for (final name in ['', '   ']) {
      await tester.enterText(byKey(WidgetKeys.listNameField), name);
      await tester.tap(byKey(WidgetKeys.listNameConfirm));
      await tester.pumpAndSettle();
      // The dialog stays open: nothing was submitted.
      expect(byKey(WidgetKeys.listNameField), findsOneWidget);
    }
    expect(await storedNames(tester), isEmpty);
    await unmountScreen(tester);
  });

  testWidgets('a name with emoji, accents and Hangul is shown and stored '
      'as typed', (tester) async {
    await pump(tester);
    const name = 'Été 🌞 한국어 — l’île';
    await createNamed(tester, name);
    expect(find.text(name), findsOneWidget);
    expect(await storedNames(tester), [name]);
    await unmountScreen(tester);
  });

  testWidgets('a name already used creates a second, distinct list', (
    tester,
  ) async {
    await pump(tester, seedLists: ['Animaux']);
    await createNamed(tester, 'Animaux');
    expect(find.text('Animaux'), findsNWidgets(2));
    final lists = (await tester.runAsync(() => repo.watchMyLists().first))!;
    expect(lists.map((list) => list.name), ['Animaux', 'Animaux']);
    expect(lists.map((list) => list.id).toSet(), hasLength(2));
    await unmountScreen(tester);
  });

  testWidgets('no list shows the empty state and its button opens the '
      'creation', (tester) async {
    await pump(tester);
    expect(find.text('lists.empty_title'.tr()), findsOneWidget);
    await tester.tap(find.text('lists.empty_button'.tr()));
    await tester.pumpAndSettle();
    expect(byKey(WidgetKeys.listNameField), findsOneWidget);
    await unmountScreen(tester);
  });

  // UI-08 (V1-11): the empty library's button is a real button, 48 dp high,
  // that Tab reaches and Enter activates.
  testWidgets('no list: Tab then Enter on the empty state button opens the '
      'creation', (tester) async {
    await pump(tester);
    final button = find.ancestor(
      of: find.text('lists.empty_button'.tr()),
      matching: find.byType(FilledButton),
    );
    expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
    for (var tabs = 0; tabs < 20; tabs++) {
      final focused = FocusManager.instance.primaryFocus?.context;
      if (focused != null &&
          find
              .descendant(of: button, matching: find.byWidget(focused.widget))
              .evaluate()
              .isNotEmpty) {
        break;
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
    }
    expect(
      tester.getSemantics(button),
      matchesSemantics(
        label: 'lists.empty_button'.tr(),
        isButton: true,
        hasTapAction: true,
        hasFocusAction: true,
        isFocusable: true,
        isFocused: true,
        hasEnabledState: true,
        isEnabled: true,
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(byKey(WidgetKeys.listNameField), findsOneWidget);
    await unmountScreen(tester);
  }, semanticsEnabled: true);

  testWidgets('a failed creation keeps the dialog open and explains why', (
    tester,
  ) async {
    await pump(tester);
    repo.createError = const StorageException('Espace de stockage plein');

    await tester.tap(byKey(WidgetKeys.listsFab));
    await tester.pumpAndSettle();
    await tester.enterText(byKey(WidgetKeys.listNameField), 'Voyage');
    await tester.tap(byKey(WidgetKeys.listNameConfirm));
    await tester.pumpAndSettle();

    // The message is translated, never the error's own text (UI-02).
    expect(
      find.descendant(
        of: find.byType(SnackBar),
        matching: find.text('lists.create_error_fallback'.tr()),
      ),
      findsOneWidget,
    );
    expect(find.text('Espace de stockage plein'), findsNothing);
    // The dialog is usable again for a retry.
    expect(byKey(WidgetKeys.listNameField), findsOneWidget);
    final confirm = tester.widget<ButtonStyleButton>(
      byKey(WidgetKeys.listNameConfirm),
    );
    expect(confirm.onPressed, isNotNull);
    final rows = await tester.runAsync(
      () => db.vocabularyListDao.getUnsyncedLists(),
    );
    expect(rows!.map((r) => r.name), isNot(contains('Voyage')));
    await unmountScreen(tester);
  });

  for (final accountChanges in [false, true]) {
    testWidgets(
      'creation result belongs to its route and session ($accountChanges)',
      (tester) async {
        await pump(tester);
        final context = tester.element(find.byType(ListsScreen));
        final router = GoRouter.of(context);
        final container = ProviderScope.containerOf(context);
        final finish = repo.finishCreate = Completer<void>();
        await tester.tap(byKey(WidgetKeys.listsFab));
        await tester.pumpAndSettle();
        await tester.enterText(byKey(WidgetKeys.listNameField), 'En attente');
        await tester.tap(byKey(WidgetKeys.listNameConfirm));
        await tester.pumpAndSettle();
        expect(repo.committed, isTrue);

        unawaited(router.push('/import'));
        await tester.pumpAndSettle();
        if (accountChanges) container.read(activeOwner.notifier).state = 'v';
        finish.complete();
        await tester.pumpAndSettle();
        expect(find.byKey(coveringRoute), findsOneWidget);
        expect(container.read(createListPairProvider), isNull);
        final rows = await tester.runAsync(
          () => db.vocabularyListDao.getUnsyncedLists(),
        );
        expect(rows!.single.ownerId, 'u');
        expect(rows.single.name, 'En attente');

        router.pop();
        await tester.pumpAndSettle();
        expect(byKey(WidgetKeys.listNameConfirm), findsNothing);
        expect(
          container.read(createListPairProvider),
          accountChanges ? isNull : ('fr', 'ko'),
        );
        await unmountScreen(tester);
      },
    );
  }

  testWidgets('tapping a list tile navigates to its detail route', (
    tester,
  ) async {
    await pump(tester, seedLists: ['Animaux']);

    await tester.tap(find.text('Animaux'));
    await tester.pumpAndSettle();

    expect(pushedRoute, startsWith('/lists/'));
    await unmountScreen(tester);
  });

  // UI-08 (V1-11): with the keyboard alone, Tab reaches a list and Enter
  // opens it.
  for (final (name, key) in [
    ('Enter', LogicalKeyboardKey.enter),
    ('Space', LogicalKeyboardKey.space),
  ]) {
    testWidgets('Tab then $name opens a list', (tester) async {
      await pump(tester, seedLists: ['Cuisine', 'Animaux']);
      // The other list is on the large card.
      final onCard = find.descendant(
        of: byKey(WidgetKeys.listsCurrent),
        matching: find.text('Animaux'),
      );
      final other = onCard.evaluate().isEmpty ? 'Animaux' : 'Cuisine';
      final row = find.ancestor(
        of: find.text(other),
        matching: find.byType(InkWell),
      );
      bool focused() {
        final element = tester.element(row);
        var inside = false;
        FocusManager.instance.primaryFocus?.context?.visitAncestorElements((
          ancestor,
        ) {
          inside = ancestor == element;
          return !inside;
        });
        return inside;
      }

      for (var tabs = 0; tabs < 20 && !focused(); tabs++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
      }
      expect(focused(), isTrue);
      expect(tester.getSize(row).height, greaterThanOrEqualTo(48));
      expect(
        tester.getSemantics(row),
        matchesSemantics(
          label: '$other\n0 mots · FR → KO',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
          hasFocusAction: true,
          isFocusable: true,
          isFocused: true,
        ),
      );
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();

      expect(pushedRoute, startsWith('/lists/'));
      await unmountScreen(tester);
    }, semanticsEnabled: true);
  }

  testWidgets(
    'free-list pair is remembered without changing the plateau pair',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'settings_default_lang_a': 'en',
        'settings_default_lang_b': 'ko',
      });
      await pump(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ListsScreen)),
      );
      container.read(defaultPairProvider);
      await tester.pumpAndSettle();
      expect(container.read(defaultPairProvider), ('en', 'ko'));
      await tester.tap(byKey(WidgetKeys.listsFab));
      await tester.pumpAndSettle();
      await tester.enterText(byKey(WidgetKeys.listNameField), 'Espagnol libre');
      await tester.tap(find.byType(DropdownButton<String>).at(0));
      await tester.pumpAndSettle();
      await tester.tap(find.text(Languages.autonym('fr')).last);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButton<String>).at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text(Languages.autonym('es')).last);
      await tester.pumpAndSettle();
      await tester.tap(byKey(WidgetKeys.listNameConfirm));
      await tester.pumpAndSettle();
      expect(container.read(defaultPairProvider), ('en', 'ko'));
      expect(container.read(createListPairProvider), ('fr', 'es'));
      final lists = await tester.runAsync(() => repo.watchMyLists().first);
      final created = lists!.singleWhere(
        (list) => list.name == 'Espagnol libre',
      );
      expect((created.langA, created.langB), ('fr', 'es'));
      await tester.tap(byKey(WidgetKeys.listsFab));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<DropdownButton<String>>(
              find.byType(DropdownButton<String>).at(0),
            )
            .value,
        'fr',
      );
      expect(
        tester
            .widget<DropdownButton<String>>(
              find.byType(DropdownButton<String>).at(1),
            )
            .value,
        'es',
      );
      await tester.tap(find.text('common.cancel'.tr()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Espagnol libre'));
      await tester.pumpAndSettle();
      expect(pushedRoute, '/lists/${created.id}');
      await unmountScreen(tester);
    },
  );

  testWidgets(
    'free plan at the list quota: creating another routes to /paywall',
    (tester) async {
      await pump(
        tester,
        seedLists: ['A', 'B', 'C'],
        premium: false,
        accounts: true,
        subscriptions: true,
      ); // quota = 3

      await tester.tap(byKey(WidgetKeys.listsFab));
      await tester.pumpAndSettle();
      await tester.enterText(byKey(WidgetKeys.listNameField), 'Une de trop');
      await tester.tap(byKey(WidgetKeys.listNameConfirm));
      await tester.pumpAndSettle();

      expect(pushedRoute, '/paywall');
      expect(find.text('Une de trop'), findsNothing); // not created
      await unmountScreen(tester);
    },
  );

  group('import', () {
    Future<_ImportPicker> importWith(
      WidgetTester tester,
      _ImportPicker picker, {
      bool expectMessage = true,
    }) async {
      // No default picker in tests; each test sets its own.
      FilePicker.platform = picker;
      await tester.tap(byKey(WidgetKeys.listsImport));
      // The size check and the read are real file I/O: wait for the message,
      // or a fixed time when none is expected.
      for (var i = 0; i < (expectMessage ? 100 : 10); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        // Not until all is still: the rings of the water last longer than
        // the message.
        await tester.pump(const Duration(milliseconds: 20));
        if (expectMessage && find.byType(SnackBar).evaluate().isNotEmpty) {
          break;
        }
      }
      return picker;
    }

    // Real-time waits would let font downloads run and fail offline: hold
    // them, as the export test does. Call before pump.
    void holdFonts() {
      final original = google_fonts.httpClient;
      google_fonts.httpClient = MockClient(
        (_) => Completer<http.Response>().future,
      );
      addTearDown(() => google_fonts.httpClient = original);
    }

    Future<int> listCount(WidgetTester tester) async =>
        (await tester.runAsync(() => repo.watchMyLists().first))!.length;

    testWidgets('a cancelled picker does nothing and shows no message', (
      tester,
    ) async {
      holdFonts();
      await pump(tester, seedLists: ['Animaux']);
      final picker = await importWith(
        tester,
        _ImportPicker(),
        expectMessage: false,
      );
      expect(picker.calls, 1);
      expect(find.byType(SnackBar), findsNothing);
      expect(await listCount(tester), 1);
      await unmountScreen(tester);
    });

    testWidgets('a picker that cannot open shows a translated message', (
      tester,
    ) async {
      holdFonts();
      await pump(tester, seedLists: ['Animaux']);
      await importWith(
        tester,
        _ImportPicker(error: PlatformException(code: 'already_active')),
      );
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.text('lists.import_error_picker'.tr()),
        ),
        findsOneWidget,
      );
      expect(await listCount(tester), 1);
      await unmountScreen(tester);
    });

    testWidgets('a file over 5 MB is refused with a translated message', (
      tester,
    ) async {
      holdFonts();
      await pump(tester, seedLists: ['Animaux']);
      final folder = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('lists-import-'),
      ))!;
      addTearDown(() => folder.deleteSync(recursive: true));
      final big = File('${folder.path}/big_ponderin.json');
      await tester.runAsync(
        () => big.writeAsBytes(
          List.filled(ListActionsNotifier.maxImportFileBytes + 1, 32),
        ),
      );
      await importWith(tester, _ImportPicker(path: big.path));
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.text('lists.import_error_too_large'.tr()),
        ),
        findsOneWidget,
      );
      expect(await listCount(tester), 1);
      await unmountScreen(tester);
    });

    testWidgets('a failed save shows a translated message, not the raw '
        'error (IO-12)', (tester) async {
      holdFonts();
      await pump(tester, seedLists: ['Animaux']);
      repo.importError = const StorageException(
        'SqliteException(13): database or disk is full',
      );
      final folder = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('lists-import-'),
      ))!;
      addTearDown(() => folder.deleteSync(recursive: true));
      final file = File('${folder.path}/list_ponderin.json');
      await tester.runAsync(
        () => file.writeAsString(
          '{"version":1,"list":{"name":"Audio","concepts":[]}}',
        ),
      );
      await importWith(tester, _ImportPicker(path: file.path));
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.text('lists.import_error_save'.tr()),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('SqliteException'), findsNothing);
      expect(await listCount(tester), 1);
      await unmountScreen(tester);
    });
    testWidgets('a file the repository refuses as not an export shows its '
        'translated message', (tester) async {
      holdFonts();
      await pump(tester, seedLists: ['Animaux']);
      repo.importError = const ValidationException('Invalid export format');
      final folder = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('lists-import-'),
      ))!;
      addTearDown(() => folder.deleteSync(recursive: true));
      final file = File('${folder.path}/list_ponderin.json');
      await tester.runAsync(
        () => file.writeAsString(
          '{"version":1,"list":{"name":"Audio","concepts":[]}}',
        ),
      );
      await importWith(tester, _ImportPicker(path: file.path));
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.text('lists.import_error_not_export'.tr()),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Invalid'), findsNothing);
      expect(await listCount(tester), 1);
      await unmountScreen(tester);
    });
  });

  testWidgets('a failed read shows a translated message, not the raw error', (
    tester,
  ) async {
    await pump(
      tester,
      readError: StateError('SqliteException(11): disk image malformed'),
    );
    expect(find.text('lists.error_loading'.tr()), findsOneWidget);
    expect(find.textContaining('SqliteException'), findsNothing);
    expect(find.textContaining('{error}'), findsNothing);
    await unmountScreen(tester);
  });

  testWidgets('lists of several pairs are all shown, each with its pair', (
    tester,
  ) async {
    await pump(tester, seedLists: ['Animaux']);
    await tester.runAsync(
      () => repo.createList(name: 'Japonais', langA: 'en', langB: 'ja'),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('FR → KO'), findsOneWidget);
    expect(find.textContaining('EN → JA'), findsOneWidget);
    expect(find.text('Animaux'), findsOneWidget);
    expect(find.text('Japonais'), findsOneWidget);
    await unmountScreen(tester);
  });
}
