// ignore_for_file: invalid_use_of_internal_member
import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_router/go_router.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:vocab_kr/core/widget_keys.dart';
import 'package:vocab_kr/core/languages.dart';
import 'package:vocab_kr/core/errors/failure.dart';
import 'package:vocab_kr/data/seed/starter_seeder.dart';
import 'package:vocab_kr/domain/entities/app_user.dart';
import 'package:vocab_kr/domain/entities/vocabulary_list.dart';
import 'package:vocab_kr/presentation/providers/auth/auth_provider.dart';
import 'package:vocab_kr/presentation/providers/settings/default_pair_provider.dart';
import 'package:vocab_kr/presentation/providers/settings/create_list_pair_provider.dart';
import 'package:vocab_kr/data/datasources/local/app_database.dart';
import 'package:vocab_kr/data/repositories/vocabulary_repository_impl.dart';
import 'package:vocab_kr/presentation/providers/lists/vocabulary_provider.dart';
import 'package:vocab_kr/presentation/providers/purchases/purchase_provider.dart';
import 'package:vocab_kr/presentation/screens/lists/lists_screen.dart';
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

  @override
  Future<Result<VocabularyList>> createList({
    required String name,
    String? description,
    String langA = 'fr',
    String langB = 'ko',
  }) async {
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
  }) async {
    pushedRoute = null;
    late _PendingListRepository other;
    await tester.runAsync(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      repo = _PendingListRepository(db, 'u');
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
        vocabularyRepositoryProvider.overrideWith(
          (ref) => ref.watch(activeOwner) == 'u' ? repo : other,
        ),
        isPremiumProvider.overrideWithValue(premium),
        starterSeederProvider.overrideWithValue(_NoopSeeder()),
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

  // The list tile's menu icon is size 20; the app bar's is the default 24.
  Finder tileMenu() => find.byWidgetPredicate(
    (w) => w is Icon && w.icon == Icons.more_vert && w.size == 20,
  );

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

  testWidgets('renaming a list through the tile menu updates the tile', (
    tester,
  ) async {
    await pump(tester, seedLists: ['Animaux']);

    await tester.tap(tileMenu()); // tile menu (appbar has its own more_vert)
    await tester.pumpAndSettle();
    await tester.tap(find.text('lists.menu_rename'.tr()));
    await tester.pumpAndSettle();
    await tester.enterText(byKey(WidgetKeys.listNameField), 'Bêtes');
    await tester.tap(byKey(WidgetKeys.listNameConfirm));
    await tester.pumpAndSettle();

    expect(find.text('Bêtes'), findsOneWidget);
    expect(find.text('Animaux'), findsNothing);
    await unmountScreen(tester);
  });

  testWidgets('deleting a list confirms first, then removes the tile', (
    tester,
  ) async {
    await pump(tester, seedLists: ['Cuisine']);

    await tester.tap(tileMenu());
    await tester.pumpAndSettle();
    await tester.tap(find.text('lists.menu_delete'.tr()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('lists.delete_confirm'.tr()));
    await tester.pumpAndSettle();

    expect(find.text('Cuisine'), findsNothing);
    await unmountScreen(tester);
  });

  testWidgets(
    'free plan at the list quota: creating another routes to /paywall',
    (tester) async {
      await pump(
        tester,
        seedLists: ['A', 'B', 'C'],
        premium: false,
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
}
