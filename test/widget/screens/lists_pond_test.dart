// ignore_for_file: invalid_use_of_internal_member
// The lists and the detail of a list on the pond (docs/design/charte-etang.md),
// against the real repository on an in-memory database: the list of the moment,
// the progress of each list, the words with their state, the button that
// studies them, and what the edit mode changes.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Tristate;

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
// ignore: implementation_imports — hold font downloads while host file I/O runs.
import 'package:google_fonts/src/google_fonts_base.dart' as google_fonts;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:ponderin/core/errors/app_exception.dart';
import 'package:ponderin/core/errors/failure.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/data/repositories/vocabulary_repository_impl.dart';
import 'package:ponderin/data/seed/starter_seeder.dart';
import 'package:ponderin/domain/entities/app_user.dart';
import 'package:ponderin/domain/entities/vocabulary_list.dart';
import 'package:ponderin/presentation/providers/auth/auth_provider.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import 'package:ponderin/presentation/providers/profile/local_profile_provider.dart';
import 'package:ponderin/presentation/providers/purchases/purchase_provider.dart';
import 'package:ponderin/presentation/providers/quiz/quiz_provider.dart';
import 'package:ponderin/presentation/providers/quiz/session_choices_provider.dart';
import 'package:ponderin/presentation/screens/lists/list_detail_screen.dart';
import 'package:ponderin/presentation/screens/lists/lists_screen.dart';
import 'package:ponderin/presentation/widgets/pond_words.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/cut_texts.dart';
import '../../helpers/fake_remote.dart';
import '../../helpers/pump_screen.dart';
import '../../helpers/rendered_text_contrast.dart';

class _NoopSeeder implements StarterSeeder {
  @override
  Future<void> ensureSeededForPair(String source, String target) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Refuses to write what [failing] says.
class _Repository extends VocabularyRepositoryImpl {
  _Repository(AppDatabase db, FakeRemote remote)
    : super(db.vocabularyListDao, db.conceptDao, remote, 'u', db);

  bool failing = false;

  /// Holds the answer about an order until it is completed.
  Completer<void>? answer;
  static const _full = Failure<Never>(StorageException('disk full'));

  @override
  Future<Result<void>> reorderWords(String listId, List<String> ids) async {
    await answer?.future;
    return failing ? _full : await super.reorderWords(listId, ids);
  }

  @override
  Future<Result<VocabularyList>> renameList(String id, String name) async =>
      failing ? _full : await super.renameList(id, name);

  @override
  Future<Result<void>> deleteList(String id) async =>
      failing ? _full : await super.deleteList(id);

  @override
  Future<Result<void>> deleteConcept(String id) async =>
      failing ? _full : await super.deleteConcept(id);
}

class _TempPath extends PathProviderPlatform {
  _TempPath(this.path);
  final String path;
  @override
  Future<String?> getTemporaryPath() async => path;
}

class _PendingShareRemote extends FakeRemote {
  final ready = Completer<void>();
  String? submittedId;
  @override
  Future<Result<Map<String, dynamic>>> upsertList(
    Map<String, dynamic> data, {
    bool insertOnly = false,
    Map<String, dynamic>? changes,
  }) async {
    submittedId = data['id'] as String;
    await ready.future;
    return Success(data);
  }
}

void main() {
  setUpAll(initTestLocalization);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  late AppDatabase db;
  late _Repository repo;
  late List<QuizArgs> quizzes;

  Finder byKey(String key) => find.byKey(ValueKey(key));

  /// A list and its words. The words named in [known] are known one way.
  Future<String> seed(
    String name,
    List<(String, String)> words, {
    Set<String> known = const {},
    Set<String> started = const {},
    String langA = 'fr',
    String langB = 'ko',
  }) async {
    final list = (await repo.createList(
      name: name,
      langA: langA,
      langB: langB,
    )).valueOrNull!;
    for (final (a, b) in words) {
      final concept = (await repo.addConceptWithVariants(
        listId: list.id,
        wordA: a,
        wordB: b,
        langA: langA,
        langB: langB,
      )).valueOrNull!;
      if (!known.contains(a) && !started.contains(a)) continue;
      final variants = await db.conceptDao.getVariantsByConcept(concept.id);
      await db.progressDao.upsert(
        VariantProgressTableCompanion.insert(
          id: concept.id,
          userId: 'u',
          variantId: variants.singleWhere((v) => v.langCode == langA).id,
          direction: '$langA>$langB',
          state: Value(known.contains(a) ? 'review' : 'learning'),
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        ),
      );
    }
    return list.id;
  }

  Future<void> studied(String listId, DateTime at) => db
      .into(db.quizSessionsTable)
      .insert(
        QuizSessionsTableCompanion.insert(
          id: '$listId $at',
          userId: 'u',
          listId: Value(listId),
          listName: 'name',
          mode: 'flashcard',
          direction: 'both',
          cardCount: 1,
          correctCount: 1,
          durationSeconds: 1,
          masteredWordCount: 0,
          completedAt: at,
        ),
      );

  /// Opens the lists, on what [fill] writes in the database.
  Future<void> openLists(
    WidgetTester tester,
    Future<void> Function() fill, {
    FakeRemote? remote,
    bool accounts = false,
    ThemeMode themeMode = ThemeMode.light,
    List<Override> overrides = const [],
  }) async {
    quizzes = [];
    await tester.runAsync(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      repo = _Repository(db, remote ?? FakeRemote());
      await fill();
    });
    await pumpScreen(
      tester,
      screen: const ListsScreen(),
      themeMode: themeMode,
      overrides: [
        currentUserProvider.overrideWithValue(
          AppUser(id: 'u', email: '', username: 'u', createdAt: DateTime(2026)),
        ),
        localOwnerIdProvider.overrideWithValue('u'),
        vocabularyRepositoryProvider.overrideWithValue(repo),
        isPremiumProvider.overrideWithValue(true),
        accountsEnabledProvider.overrideWithValue(accounts),
        subscriptionsEnabledProvider.overrideWithValue(false),
        starterSeederProvider.overrideWithValue(_NoopSeeder()),
        appDatabaseProvider.overrideWithValue(db),
        vocabularyRemoteProvider.overrideWithValue(remote ?? FakeRemote()),
        ...overrides,
      ],
      routes: [
        GoRoute(
          path: '/import',
          builder: (_, _) =>
              const Scaffold(key: ValueKey(WidgetKeys.screenImport)),
        ),
        GoRoute(
          path: '/lists/:id',
          builder: (_, state) =>
              ListDetailScreen(listId: state.pathParameters['id']!),
        ),
        GoRoute(
          path: '/quiz',
          builder: (_, state) {
            quizzes.add(state.extra! as QuizArgs);
            return const Scaffold(body: Text('quiz'));
          },
        ),
      ],
    );
  }

  const threeWords = [('chat', '고양이'), ('chien', '개'), ('oiseau', '새')];

  /// Opens the detail of the only list, "Animaux", on [words].
  Future<void> openDetail(
    WidgetTester tester, {
    List<(String, String)> words = threeWords,
    Set<String> known = const {},
    FakeRemote? remote,
    bool accounts = false,
    ThemeMode themeMode = ThemeMode.light,
    List<Override> overrides = const [],
  }) async {
    await openLists(
      tester,
      () => seed('Animaux', words, known: known),
      remote: remote,
      accounts: accounts,
      themeMode: themeMode,
      overrides: overrides,
    );
    await tester.tap(byKey(WidgetKeys.listsViewCurrent));
    await tester.pumpAndSettle();
    expect(byKey(WidgetKeys.screenListDetail), findsOneWidget);
  }

  Future<void> edit(WidgetTester tester) async {
    await tester.tap(byKey(WidgetKeys.listDetailEdit));
    await tester.pumpAndSettle();
  }

  List<String> shownWords(WidgetTester tester) => [
    for (final row in tester.widgetList<PondWordRow>(find.byType(PondWordRow)))
      row.base,
  ];

  Future<List<String>> savedWords(WidgetTester tester) async =>
      (await tester.runAsync(() async {
        final list = (await repo.watchMyLists().first).single;
        return [
          for (final word in await repo.watchListWords(list.id).first)
            word.variants.firstWhere((v) => v.langCode == 'fr').word,
        ];
      }))!;

  group('the lists', () {
    testWidgets('the list studied last in the pair is the large card, the '
        'others are rows with their progress, latest studied first', (
      tester,
    ) async {
      await openLists(tester, () async {
        final animals = await seed('Animaux', threeWords, known: {'chat'});
        await seed('Cuisine', threeWords);
        final city = await seed('Ville', threeWords, started: {'chat'});
        final english = await seed('City', [('cat', '고양이')], langA: 'en');
        await studied(city, DateTime(2026, 1, 1));
        await studied(animals, DateTime(2026, 1, 2));
        await studied(english, DateTime(2026, 1, 3));
      });

      final card = byKey(WidgetKeys.listsCurrent);
      for (final text in [
        'Animaux',
        '1 mot connu, 2 à étudier · FR → KO',
        'Étudier les 2 mots',
      ]) {
        expect(
          find.descendant(of: card, matching: find.text(text)),
          findsOneWidget,
          reason: text,
        );
      }
      final rows = [
        for (final (name, detail) in [
          ('City', '1 mot, pas commencée · EN → KO'),
          ('Ville', '0 connus sur 3 · FR → KO'),
          ('Cuisine', '3 mots, pas commencée · FR → KO'),
        ])
          (find.text(name), find.text(detail)),
      ];
      var top = tester.getRect(card).bottom;
      for (final (name, detail) in rows) {
        expect(tester.getTopLeft(name).dy, greaterThan(top));
        top = tester.getTopLeft(detail).dy;
        expect(top, greaterThan(tester.getTopLeft(name).dy));
      }
      // A bar for the lists begun only: the card and "Ville".
      expect(find.byType(PondShareBar), findsNWidgets(2));
      await unmountScreen(tester);
    });

    testWidgets('without a list in the pair, the latest one is on the card', (
      tester,
    ) async {
      await openLists(
        tester,
        () => seed('City', [('cat', '고양이')], langA: 'en'),
      );
      expect(
        find.descendant(
          of: byKey(WidgetKeys.listsCurrent),
          matching: find.text('City'),
        ),
        findsOneWidget,
      );
      await unmountScreen(tester);
    });

    testWidgets('the button of the card studies its list, and two quick taps '
        'open one session', (tester) async {
      await openLists(tester, () => seed('Animaux', threeWords));
      final study = byKey(WidgetKeys.listStudy);
      await tester.tap(study);
      await tester.tap(study);
      await tester.pumpAndSettle();
      expect(find.text('quiz'), findsOneWidget);
      expect(quizzes, hasLength(1));

      // Back on the lists, the button works again.
      GoRouter.of(tester.element(find.text('quiz'))).pop();
      await tester.pumpAndSettle();
      await tester.tap(study);
      await tester.pumpAndSettle();
      expect(find.text('quiz'), findsOneWidget);
      await unmountScreen(tester);
    });

    testWidgets('a current list without words offers to add some', (
      tester,
    ) async {
      await openLists(tester, () => seed('Animaux', []));
      expect(find.textContaining('connu'), findsNothing);
      await tester.tap(find.text('Ajouter des mots'));
      await tester.pumpAndSettle();
      expect(byKey(WidgetKeys.screenListDetail), findsOneWidget);
      expect(quizzes, isEmpty);
      await unmountScreen(tester);
    });

    testWidgets('a progress that cannot be read leaves the lists usable', (
      tester,
    ) async {
      await openLists(
        tester,
        () async {
          await seed('Animaux', threeWords);
          await seed('City', [('cat', '고양이')], langA: 'en');
        },
        overrides: [
          listProgressProvider.overrideWith(
            (ref) => Stream.error(StateError('SqliteException')),
          ),
        ],
      );
      expect(find.text('3 mots · FR → KO'), findsOneWidget);
      expect(find.text('1 mot · EN → KO'), findsOneWidget);
      expect(find.byType(PondShareBar), findsNothing);
      await tester.tap(find.text('Étudier les 3 mots'));
      await tester.pumpAndSettle();
      expect(quizzes.single.toStudyOnly, isFalse);
      await unmountScreen(tester);
    });

    testWidgets('lists that cannot be read are read again', (tester) async {
      var fails = true;
      await openLists(
        tester,
        () => seed('Animaux', threeWords),
        overrides: [
          myListsProvider.overrideWith(
            (ref) =>
                fails ? Stream.error(StateError('no')) : repo.watchMyLists(),
          ),
        ],
      );
      expect(find.text('lists.error_loading'.tr()), findsOneWidget);
      fails = false;
      await tester.tap(byKey(WidgetKeys.listsRetry));
      await tester.pumpAndSettle();
      expect(find.text('Animaux'), findsOneWidget);
      await unmountScreen(tester);
    });
  });

  group('the button that studies a list', () {
    testWidgets('asks the words to study both ways, in the last mode used', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        'session_choices':
            '{"mode":"typing","direction":"frToKo","count":5,"sources":{}}',
      });
      await openDetail(tester, known: {'chat'});
      expect(find.text('3 mots · 1 mot connu, 2 à étudier'), findsOneWidget);
      await tester.tap(find.text('Étudier les 2 mots'));
      await tester.pumpAndSettle();
      final args = quizzes.single;
      expect(args.source.name, 'list');
      expect((args.langA, args.langB), ('fr', 'ko'));
      expect(args.mode, QuizMode.typing);
      expect(args.direction, QuizDirectionChoice.both);
      expect(args.toStudyOnly, isTrue);
      expect(args.distinctCardsOnly, isTrue);
      // "Restart" reads the same request again, on the whole list once every
      // word is known: it never deals more than a session.
      expect(args.cardLimit, defaultSessionCount);
      await unmountScreen(tester);
    });

    testWidgets('names one word alone', (tester) async {
      await openDetail(tester, known: {'chat', 'chien'});
      expect(find.text('Étudier le mot'), findsOneWidget);
      await unmountScreen(tester);
    });

    testWidgets('reviews the whole list once it is known', (tester) async {
      await openDetail(tester, known: {'chat', 'chien', 'oiseau'});
      expect(find.text('3 mots · 3 mots connus, 0 à étudier'), findsOneWidget);
      await tester.tap(find.text('Revoir la liste'));
      await tester.pumpAndSettle();
      expect(quizzes.single.toStudyOnly, isFalse);
      await unmountScreen(tester);
    });

    testWidgets('follows the size of a stack set in Me', (tester) async {
      SharedPreferences.setMockInitialValues({'settings_stack_size': 10});
      await openDetail(
        tester,
        words: [for (var i = 0; i < 6; i++) ('mot $i', '단어 $i')],
      );
      await tester.tap(find.text('Étudier 10 cartes'));
      await tester.pumpAndSettle();
      expect(quizzes.single.cardLimit, 10);
      await unmountScreen(tester);
    });

    testWidgets('names the cards of the session when the words are more than '
        'it can hold', (tester) async {
      List<(String, String)> words(int count) => [
        for (var i = 0; i < count; i++) ('mot $i', '단어 $i'),
      ];
      await openDetail(tester, words: words(10));
      expect(find.text('Étudier les 10 mots'), findsOneWidget);
      await unmountScreen(tester);
      await openDetail(tester, words: words(11));
      await tester.tap(find.text('Étudier 20 cartes'));
      await tester.pumpAndSettle();
      expect(quizzes.single.cardLimit, 20);
      expect(quizzes.single.toStudyOnly, isTrue);
      await unmountScreen(tester);
      await openDetail(
        tester,
        words: words(11),
        known: {for (var i = 0; i < 11; i++) 'mot $i'},
      );
      expect(find.text('Étudier 20 cartes'), findsOneWidget);
      await unmountScreen(tester);
    });
  });

  testWidgets('each word shows and says its state', (tester) async {
    final semantics = tester.ensureSemantics();
    await openDetail(tester, known: {'chat'});
    Finder row(String word) =>
        find.ancestor(of: find.text(word), matching: find.byType(PondWordRow));
    Finder mark(String word, IconData icon) =>
        find.descendant(of: row(word), matching: find.byIcon(icon));
    expect(mark('chat', Icons.check_rounded), findsOneWidget);
    expect(mark('chien', Icons.circle), findsOneWidget);
    expect(tester.getSemantics(find.text('chat')).label, 'Connu\n고양이\nchat');
    expect(
      tester.getSemantics(find.text('chien')).label,
      'À étudier\n개\nchien',
    );
    semantics.dispose();
    await unmountScreen(tester);
  });

  testWidgets('states that cannot be read leave the words usable', (
    tester,
  ) async {
    await openDetail(
      tester,
      overrides: [
        knownConceptsProvider.overrideWith(
          (ref, _) => Stream.error(StateError('SqliteException')),
        ),
      ],
    );
    expect(find.text('3 mots'), findsOneWidget);
    expect(find.text('고양이'), findsOneWidget);
    expect(find.byIcon(Icons.circle), findsNothing);
    // Nothing says that every word is known.
    await tester.tap(find.text('Étudier les 3 mots'));
    await tester.pumpAndSettle();
    expect(quizzes.single.toStudyOnly, isFalse);
    await unmountScreen(tester);
  });

  testWidgets('a word is above its translation, in both modes', (tester) async {
    await openDetail(tester);
    void stacked() {
      final word = tester.getRect(find.text('고양이'));
      final base = tester.getRect(find.text('chat'));
      expect(base.top, greaterThanOrEqualTo(word.bottom));
      expect(base.left, word.left);
    }

    stacked();
    await edit(tester);
    stacked();
    await unmountScreen(tester);
  });

  testWidgets('both screens keep their place when the keyboard opens', (
    tester,
  ) async {
    await openLists(tester, () async {
      for (var i = 0; i < 20; i++) {
        await seed('Liste $i', [('mot', '말')]);
      }
      final long = await seed('Longue', [
        for (var i = 0; i < 40; i++) ('mot $i', '말 $i'),
      ]);
      await studied(long, DateTime(2026, 1, 2));
    });
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();

    Future<void> keepsPlace() async {
      double offset() => tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .pixels;
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -500));
      await tester.pumpAndSettle();
      final before = offset();
      expect(before, greaterThan(300));
      tester.view.viewInsets = const FakeViewPadding(bottom: 400);
      await tester.pumpAndSettle();
      expect(offset(), before);
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      expect(offset(), before);
    }

    await keepsPlace();
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
    await tester.pumpAndSettle();
    await tester.tap(byKey(WidgetKeys.listsViewCurrent));
    await tester.pumpAndSettle();
    await edit(tester);
    await keepsPlace();
    await unmountScreen(tester);
  });

  group('the order of the words', () {
    Future<void> move(WidgetTester tester, String word, String label) async {
      await tester.tap(byKey(WidgetKeys.conceptMenu(word)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    testWidgets('a word is dragged to its place, and stays there', (
      tester,
    ) async {
      await openDetail(tester);
      await edit(tester);
      final from = tester.getCenter(byKey(WidgetKeys.conceptMenu('oiseau')));
      final to = tester.getCenter(byKey(WidgetKeys.conceptMenu('chat')));
      final drag = await tester.startGesture(from.translate(-200, 0));
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      for (var step = 1; step <= 10; step++) {
        await drag.moveTo(
          Offset.lerp(from, to.translate(0, -8), step / 10)!.translate(-200, 0),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      await drag.up();
      await tester.pumpAndSettle();
      expect(shownWords(tester), ['oiseau', 'chat', 'chien']);
      expect(await savedWords(tester), ['oiseau', 'chat', 'chien']);

      await edit(tester);
      expect(shownWords(tester), ['oiseau', 'chat', 'chien']);
      await unmountScreen(tester);
    });

    testWidgets('the menu of a word also moves it, without a drag', (
      tester,
    ) async {
      await openDetail(tester);
      await edit(tester);
      await tester.tap(byKey(WidgetKeys.conceptMenu('chat')));
      await tester.pumpAndSettle();
      // The first word only goes down.
      expect(find.text('Move up'), findsNothing);
      expect(find.text('Move to the start'), findsNothing);
      await tester.tap(find.text('Move down'));
      await tester.pumpAndSettle();
      expect(shownWords(tester), ['chien', 'chat', 'oiseau']);
      await move(tester, 'chien', 'Move to the end');
      expect(shownWords(tester), ['chat', 'oiseau', 'chien']);
      await move(tester, 'oiseau', 'Move up');
      await move(tester, 'chien', 'Move to the start');
      expect(shownWords(tester), ['chien', 'oiseau', 'chat']);
      expect(await savedWords(tester), ['chien', 'oiseau', 'chat']);
      await unmountScreen(tester);
    });

    testWidgets('a word is moved with the keyboard, and keeps the focus', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await openDetail(tester);
      await edit(tester);
      final handle = byKey(WidgetKeys.conceptMenu('chat'));
      bool focused() =>
          tester.getSemantics(handle).flagsCollection.isFocused ==
          Tristate.isTrue;
      for (var tabs = 0; tabs < 20 && !focused(); tabs++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
      }
      expect(focused(), isTrue);
      expect(
        tester.getSemantics(handle).tooltip,
        'Options de « chat », place 1 sur 3',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      // Edit, delete, then move down.
      for (var down = 0; down < 3; down++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(shownWords(tester).first, isNot('chat'));
      expect(focused(), isTrue);
      expect(
        tester.getSemantics(handle).tooltip,
        isNot('Options de « chat », place 1 sur 3'),
      );
      semantics.dispose();
      await unmountScreen(tester);
    });

    testWidgets('an order that cannot be saved comes back, and says so', (
      tester,
    ) async {
      await openDetail(tester);
      await edit(tester);
      repo.failing = true;
      await move(tester, 'chat', 'Move to the end');
      expect(find.text('common.save_failed'.tr()), findsOneWidget);
      expect(shownWords(tester), ['chat', 'chien', 'oiseau']);
      await unmountScreen(tester);
    });

    testWidgets('an order refused after "Done" still says so', (tester) async {
      await openDetail(tester);
      await edit(tester);
      final answer = repo.answer = Completer<void>();
      repo.failing = true;
      await move(tester, 'chat', 'Move to the end');
      expect(find.text('common.save_failed'.tr()), findsNothing);
      await tester.tap(byKey(WidgetKeys.listDetailEdit));
      await tester.pump(const Duration(milliseconds: 20));
      answer.complete();
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump(const Duration(milliseconds: 20));
      expect(find.text('common.save_failed'.tr()), findsOneWidget);
      await unmountScreen(tester);
    });

    testWidgets('a word added after a move goes last', (tester) async {
      await openDetail(tester);
      await edit(tester);
      await move(tester, 'chat', 'Move to the end');
      await tester.tap(byKey(WidgetKeys.listDetailAddWord));
      await tester.pumpAndSettle();
      await tester.enterText(byKey(WidgetKeys.addWordFr), 'lapin');
      await tester.enterText(byKey(WidgetKeys.addWordKo), '토끼');
      await tester.tap(byKey(WidgetKeys.addWordConfirm));
      await tester.pumpAndSettle();
      const order = ['chien', 'oiseau', 'chat', 'lapin'];
      expect(shownWords(tester), order);
      expect(await savedWords(tester), order);
      await unmountScreen(tester);
    });

    testWidgets('one word alone has nowhere to go', (tester) async {
      await openDetail(tester, words: [('chat', '고양이')]);
      await edit(tester);
      await tester.tap(byKey(WidgetKeys.conceptMenu('chat')));
      await tester.pumpAndSettle();
      expect(byKey(WidgetKeys.conceptEditIcon('chat')), findsOneWidget);
      expect(byKey(WidgetKeys.conceptDeleteIcon('chat')), findsOneWidget);
      expect(find.textContaining('Move'), findsNothing);
      await unmountScreen(tester);
    });
  });

  group('the edit mode', () {
    Future<void> rename(WidgetTester tester, String name) async {
      await tester.tap(byKey(WidgetKeys.listDetailRename));
      await tester.pumpAndSettle();
      await tester.enterText(byKey(WidgetKeys.listNameField), name);
      await tester.tap(byKey(WidgetKeys.listNameConfirm));
      await tester.pumpAndSettle();
    }

    testWidgets('renames the list', (tester) async {
      await openDetail(tester);
      expect(byKey(WidgetKeys.listDetailRename), findsNothing);
      await edit(tester);
      await rename(tester, 'Bêtes');
      expect(byKey(WidgetKeys.listNameField), findsNothing);
      expect(find.text('Bêtes'), findsOneWidget);
      expect(find.text('Animaux'), findsNothing);
      await unmountScreen(tester);
    });

    testWidgets('a name that cannot be saved stays in the dialog, which says '
        'so and can try again', (tester) async {
      await openDetail(tester);
      await edit(tester);
      repo.failing = true;
      await rename(tester, 'Bêtes');
      expect(find.text('common.save_failed'.tr()), findsOneWidget);
      repo.failing = false;
      await tester.tap(byKey(WidgetKeys.listNameConfirm));
      await tester.pumpAndSettle();
      expect(byKey(WidgetKeys.listNameField), findsNothing);
      expect(find.text('Bêtes'), findsOneWidget);
      await unmountScreen(tester);
    });

    testWidgets('deletes the list once confirmed, and goes back to the lists', (
      tester,
    ) async {
      await openDetail(tester);
      await edit(tester);
      Future<void> ask() async {
        await tester.tap(byKey(WidgetKeys.listDetailDelete));
        await tester.pumpAndSettle();
      }

      await ask();
      await tester.tap(find.text('common.cancel'.tr()));
      await tester.pumpAndSettle();
      expect(byKey(WidgetKeys.screenListDetail), findsOneWidget);
      expect(await savedWords(tester), hasLength(3));

      repo.failing = true;
      await ask();
      await tester.tap(byKey(WidgetKeys.listDeleteConfirm));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('common.delete_failed'.tr()), findsOneWidget);
      expect(byKey(WidgetKeys.screenListDetail), findsOneWidget);
      // The message leaves the button.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      repo.failing = false;
      await ask();
      await tester.tap(byKey(WidgetKeys.listDeleteConfirm));
      await tester.pumpAndSettle();
      expect(byKey(WidgetKeys.screenListDetail), findsNothing);
      expect(byKey(WidgetKeys.screenLists), findsOneWidget);
      expect(find.text('lists.empty_title'.tr()), findsOneWidget);
      await unmountScreen(tester);
    });

    testWidgets('a word that cannot be deleted stays, and says so', (
      tester,
    ) async {
      await openDetail(tester);
      await edit(tester);
      repo.failing = true;
      await tester.tap(byKey(WidgetKeys.conceptMenu('chat')));
      await tester.pumpAndSettle();
      await tester.tap(byKey(WidgetKeys.conceptDeleteIcon('chat')));
      await tester.pumpAndSettle();
      await tester.tap(byKey(WidgetKeys.deleteWordConfirm));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('common.delete_failed'.tr()), findsOneWidget);
      expect(shownWords(tester), contains('chat'));
      await unmountScreen(tester);
    });
  });

  for (final theme in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('the texts of both screens are readable in $theme', (
      tester,
    ) async {
      useFallbackFontsForContrast();
      Future<void> readable(List<Finder> texts) async {
        for (final text in texts) {
          expect(
            await renderedTextContrast(tester, text),
            greaterThanOrEqualTo(4.5),
            reason: '$text',
          );
        }
      }

      await openLists(tester, () async {
        await seed('City', [('cat', '고양이')], langA: 'en');
        await seed('Animaux', threeWords, known: {'chat'});
      }, themeMode: theme);
      await tester.pumpAndSettle();
      await readable([
        find.text('tes listes'),
        find.text('Importer'),
        find.text('1 mot connu, 2 à étudier · FR → KO'),
        find.text('1 mot, pas commencée · EN → KO'),
        find.text('Nouvelle liste'),
      ]);
      await tester.tap(byKey(WidgetKeys.listsViewCurrent));
      await tester.pumpAndSettle();
      await readable([
        find.text('Modifier'),
        find.text('3 mots · 1 mot connu, 2 à étudier'),
        find.text('Ajouter un mot'),
        find.text('chat'),
      ]);
      await edit(tester);
      await readable([
        find.text('Terminer'),
        find.text('Renommer la liste'),
        find.text('Supprimer la liste'),
      ]);
      await unmountScreen(tester);
    });
  }

  // The smallest phone with doubled text (320 × 568): nothing overflows, no
  // word is cut, and every button is reached.
  for (final locale in ['fr', 'en', 'ko']) {
    testWidgets('both screens fit a small phone with doubled text in $locale', (
      tester,
    ) async {
      final raw = (await tester.runAsync(
        () => rootBundle.loadString('assets/translations/$locale.json'),
      ))!;
      final strings = Translations(jsonDecode(raw) as Map<String, dynamic>);
      Localization.load(
        Locale(locale),
        translations: strings,
        fallbackTranslations: strings,
      );
      addTearDown(initTestLocalization);
      await openLists(tester, () async {
        await seed('Vocabulaire des transports', threeWords, known: {'chat'});
        await seed(
          'Salutations et politesse',
          [('au revoir (à celui qui part)', '안녕히 가세요'), ('chat', '고양이')],
          known: {'chat'},
        );
      });
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();

      Future<void> reach(String screen, String key) async {
        await tester.scrollUntilVisible(
          byKey(key),
          120,
          scrollable: find
              .descendant(of: byKey(screen), matching: find.byType(Scrollable))
              .first,
        );
        await tester.ensureVisible(byKey(key));
        await tester.pumpAndSettle();
        expect(byKey(key).hitTestable(), findsOneWidget, reason: key);
        expect(tester.takeException(), isNull, reason: key);
        expect(cutTexts(find.byType(Overlay).first), isEmpty, reason: key);
      }

      await reach(WidgetKeys.screenLists, WidgetKeys.listStudy);
      await reach(WidgetKeys.screenLists, WidgetKeys.listsFab);
      await tester.tap(byKey(WidgetKeys.listsFab));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(cutTexts(find.byType(Overlay).first), isEmpty);
      await tester.tap(find.text('common.cancel'.tr()));
      await tester.pumpAndSettle();
      final view = byKey(WidgetKeys.listsViewCurrent);
      await tester.scrollUntilVisible(
        view,
        -120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(view);
      await tester.pumpAndSettle();
      await tester.tap(view);
      await tester.pumpAndSettle();

      const detail = WidgetKeys.screenListDetail;
      await reach(detail, WidgetKeys.listDetailAddWord);
      await reach(detail, WidgetKeys.listStudy);
      await tester.tap(byKey(WidgetKeys.listDetailMenu));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await edit(tester);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 3000));
      await tester.pumpAndSettle();
      await reach(detail, WidgetKeys.listDetailRename);
      await reach(detail, WidgetKeys.conceptMenu('chat'));
      await reach(detail, WidgetKeys.listDetailDelete);
      await unmountScreen(tester);
    });
  }

  Future<void> chooseShareMenu(WidgetTester tester, String key) async {
    await tester.tap(byKey(WidgetKeys.listDetailMenu));
    await tester.pumpAndSettle();
    await tester.tap(byKey(key));
  }

  // OFF-12 (V1-06): V1 has no account server, so the menu of a list offers no
  // share link; preparing a session, hands-free and export stay.
  testWidgets('V1: the menu of a list offers no share link', (tester) async {
    await openDetail(tester);
    await tester.tap(byKey(WidgetKeys.listDetailMenu));
    await tester.pumpAndSettle();
    for (final key in [
      WidgetKeys.listDetailConfigure,
      WidgetKeys.listDetailHandsFree,
      WidgetKeys.listDetailExport,
    ]) {
      expect(byKey(key), findsOneWidget, reason: key);
    }
    expect(byKey(WidgetKeys.listDetailShareLink), findsNothing);
    expect(byKey(WidgetKeys.listDetailAiSuggestItem), findsNothing);
    await unmountScreen(tester);
  });

  for (final isExport in [true, false]) {
    testWidgets(
      'native ${isExport ? 'export' : 'link'} anchors to the menu of the list',
      (tester) async {
        if (isExport) {
          final original = google_fonts.httpClient;
          final pendingFonts = Completer<http.Response>();
          google_fonts.httpClient = MockClient((_) => pendingFonts.future);
          addTearDown(() => google_fonts.httpClient = original);
        }
        await openDetail(tester, accounts: !isExport);
        tester.view.physicalSize = const Size(2048, 1536);
        tester.view.devicePixelRatio = 2;
        await tester.pumpAndSettle();
        final anchor = tester.getRect(byKey(WidgetKeys.listDetailMenu));
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        const platform = MethodChannel('dev.fluttercommunity.plus/share');
        final native = Completer<MethodCall>();
        messenger.setMockMethodCallHandler(platform, (call) async {
          native.complete(call);
          return '';
        });
        addTearDown(() => messenger.setMockMethodCallHandler(platform, null));
        if (isExport) {
          final temp = await tester.runAsync(
            () => Directory.systemTemp.createTemp('ponderin-share-origin'),
          );
          addTearDown(() => temp!.delete(recursive: true));
          final original = PathProviderPlatform.instance;
          PathProviderPlatform.instance = _TempPath(temp!.path);
          addTearDown(() => PathProviderPlatform.instance = original);
          await chooseShareMenu(tester, WidgetKeys.listDetailExport);
          // The popup future advances on the test clock, while writing the
          // actual attachment completes on the host filesystem.
          for (var i = 0; i < 100 && !native.isCompleted; i++) {
            await tester.pump(const Duration(milliseconds: 16));
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 5)),
            );
          }
        } else {
          await chooseShareMenu(tester, WidgetKeys.listDetailShareLink);
          await tester.pumpAndSettle();
        }
        expect(native.isCompleted, isTrue);
        final call = await native.future;
        expect(call.method, isExport ? 'shareFiles' : 'share');
        expect(call.arguments, containsPair('originX', anchor.left));
        expect(call.arguments, containsPair('originY', anchor.top));
        expect(call.arguments, containsPair('originWidth', anchor.width));
        expect(call.arguments, containsPair('originHeight', anchor.height));
        expect(tester.takeException(), isNull);
        await unmountScreen(tester);
      },
    );
  }

  testWidgets(
    'native share refusal is recoverable and a retry can open the menu',
    (tester) async {
      await openDetail(tester, accounts: true);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const platform = MethodChannel('dev.fluttercommunity.plus/share');
      var requests = 0;
      messenger.setMockMethodCallHandler(platform, (_) async {
        if (++requests == 1) throw PlatformException(code: 'ShareRefused');
        return '';
      });
      addTearDown(() => messenger.setMockMethodCallHandler(platform, null));
      await chooseShareMenu(tester, WidgetKeys.listDetailShareLink);
      await tester.pumpAndSettle();
      expect(find.text('lists.share_link_error_fallback'.tr()), findsOneWidget);
      expect(tester.takeException(), isNull);
      await chooseShareMenu(tester, WidgetKeys.listDetailShareLink);
      await tester.pumpAndSettle();
      expect(requests, 2);
      expect(tester.takeException(), isNull);
      await unmountScreen(tester);
    },
  );

  testWidgets('a link acknowledgement does not share from a covered menu', (
    tester,
  ) async {
    final remote = _PendingShareRemote();
    await openDetail(tester, remote: remote, accounts: true);
    final router = GoRouter.of(tester.element(find.byType(ListDetailScreen)));
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const platform = MethodChannel('dev.fluttercommunity.plus/share');
    var requests = 0;
    messenger.setMockMethodCallHandler(platform, (_) async {
      requests++;
      return '';
    });
    addTearDown(() => messenger.setMockMethodCallHandler(platform, null));
    await chooseShareMenu(tester, WidgetKeys.listDetailShareLink);
    await tester.pumpAndSettle();
    expect(remote.submittedId, isNotNull);
    unawaited(router.push('/import'));
    await tester.pumpAndSettle();
    remote.ready.complete();
    await tester.pumpAndSettle();
    expect(byKey(WidgetKeys.screenImport), findsOneWidget);
    final row = await tester.runAsync(
      () => db.vocabularyListDao.getById(remote.submittedId!),
    );
    expect(row!.shareToken, isNotEmpty);
    expect(row.isSynced, isTrue);
    expect(requests, 0);
    expect(find.byType(SnackBar), findsNothing);
    await unmountScreen(tester);
  });
}
