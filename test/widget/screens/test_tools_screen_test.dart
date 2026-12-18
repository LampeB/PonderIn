import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ponderin/app.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/domain/entities/app_user.dart';
import 'package:ponderin/domain/entities/vocabulary_list.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import 'package:ponderin/presentation/providers/profile/local_profile_provider.dart';
import 'package:ponderin/presentation/providers/settings/dev_grammar_unlock_provider.dart';
import 'package:ponderin/presentation/providers/test_tools/test_tools_providers.dart';
import 'package:ponderin/presentation/screens/test_tools/test_tools_screen.dart';
import 'package:ponderin/services/test_tools/mark_list_known.dart';
import 'package:ponderin/services/test_tools/reset_progress.dart';
import '../../helpers/local_owner.dart';

/// The hidden admin screen of the test builds (docs/test-tools.md). Flutter
/// tests run in debug mode, where test tools are on; the product-mode denial
/// is checked by test/helpers/check_release_test_tools.dart.
class _FakeMarkKnown implements MarkListKnown {
  final marked = <String>[];
  Object? failure;
  Completer<void>? hold;

  @override
  Future<int> call(VocabularyList list) async {
    await hold?.future;
    if (failure != null) throw failure!;
    marked.add(list.id);
    return 12;
  }
}

VocabularyList _list(String id, String name) => VocabularyList(
  id: id,
  ownerId: 'user-1',
  name: name,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<ProviderContainer> pumpApp(
    WidgetTester tester, {
    bool signedIn = true,
    List<VocabularyList> lists = const [],
    MarkListKnown? markKnown,
    ResetProgress? reset,
    String start = testToolsEntryPath,
  }) async {
    final router = GoRouter(
      initialLocation: start,
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('home')),
        ),
        GoRoute(
          path: testToolsEntryPath,
          builder: (_, _) => const Scaffold(body: Text('settings')),
        ),
        ...testToolsRoutes,
      ],
    );
    addTearDown(router.dispose);
    final container = ProviderContainer(
      overrides: [
        ...signedInAs(
          AppUser(
            id: 'user-1',
            email: 'qa@example.com',
            username: 'qa',
            createdAt: DateTime(2026),
          ),
        ),
        localProfileProvider.overrideWith(
          (ref) async => LocalProfileTableData(
            id: 'user-1',
            createdAt: DateTime(2026),
            source: 'taken_over',
          ),
        ),
        myListsProvider.overrideWith((ref) => Stream.value(lists)),
        if (markKnown != null)
          markListKnownProvider.overrideWithValue(markKnown),
        if (reset != null) resetProgressProvider.overrideWithValue(reset),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          routerConfig: router,
          builder: (_, child) =>
              withTestToolsGesture(router, child!, isSignedIn: () => signedIn),
        ),
      ),
    );
    return container;
  }

  Future<void> holdTwoFingers(WidgetTester tester) async {
    final a = await tester.startGesture(const Offset(100, 300), pointer: 11);
    final b = await tester.startGesture(const Offset(200, 300), pointer: 12);
    await tester.pump(const Duration(milliseconds: 1600));
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
  }

  testWidgets('on Settings, a two-finger long press opens the screen once', (
    tester,
  ) async {
    await pumpApp(tester);
    expect(find.byType(TestToolsScreen), findsNothing);

    await holdTwoFingers(tester);
    expect(find.byType(TestToolsScreen), findsOneWidget);
    expect(find.text('user-1 (taken_over)'), findsOneWidget);

    // Already open: the gesture does not stack a second copy.
    await holdTwoFingers(tester);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('settings'), findsOneWidget);
  });

  testWidgets('elsewhere than Settings, the gesture does nothing', (
    tester,
  ) async {
    // A quiz or a lesson is never open under the screen (Thomas, 9 December).
    await pumpApp(tester, start: '/');
    await holdTwoFingers(tester);
    expect(find.byType(TestToolsScreen), findsNothing);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('the grammar unlock switch moved here and is persisted', (
    tester,
  ) async {
    final container = await pumpApp(tester);
    await holdTwoFingers(tester);
    expect(container.read(devGrammarUnlockProvider), isFalse);

    await tester.tap(find.byKey(const ValueKey('test-tools-grammar-unlock')));
    await tester.pumpAndSettle();
    expect(container.read(devGrammarUnlockProvider), isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('dev_grammar_unlock'), isTrue);
  });

  testWidgets('signed out, the gesture does nothing', (tester) async {
    await pumpApp(tester, signedIn: false);
    await holdTwoFingers(tester);
    expect(find.byType(TestToolsScreen), findsNothing);
    expect(find.text('settings'), findsOneWidget);
  });

  testWidgets('« Marquer connue » marks that list and reports it', (
    tester,
  ) async {
    final fake = _FakeMarkKnown();
    await pumpApp(
      tester,
      lists: [_list('l1', 'Salutations'), _list('l2', 'Nourriture')],
      markKnown: fake,
    );
    await holdTwoFingers(tester);
    final row = find.byKey(const ValueKey('test-tools-list-l2'));
    await tester.scrollUntilVisible(
      row,
      200,
      scrollable: find
          .descendant(
            of: find.byType(TestToolsScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(
      find.descendant(of: row, matching: find.text('Marquer connue')),
    );
    await tester.pumpAndSettle();
    expect(fake.marked, ['l2']);
    expect(
      find.text('Nourriture : 12 cartes marquées connues'),
      findsOneWidget,
    );
  });

  testWidgets('a failure is shown, not thrown', (tester) async {
    final fake = _FakeMarkKnown()..failure = StateError('boom');
    await pumpApp(tester, lists: [_list('l1', 'Salutations')], markKnown: fake);
    await holdTwoFingers(tester);
    final row = find.byKey(const ValueKey('test-tools-list-l1'));
    await tester.scrollUntilVisible(
      row,
      200,
      scrollable: find
          .descendant(
            of: find.byType(TestToolsScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(
      find.descendant(of: row, matching: find.text('Marquer connue')),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Échec pour Salutations'), findsOneWidget);
    expect(find.text('Marquer connue'), findsOneWidget);
  });

  Future<void> tapReset(WidgetTester tester) async {
    final button = find.byKey(const ValueKey('test-tools-reset-progress'));
    await tester.scrollUntilVisible(
      button,
      200,
      scrollable: find
          .descendant(
            of: find.byType(TestToolsScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  testWidgets('« Remettre à zéro » asks first; cancel erases nothing', (
    tester,
  ) async {
    var calls = 0;
    await pumpApp(
      tester,
      reset: ResetProgress(
        deleteRemote: () async => calls++,
        deleteLocal: () async => 0,
      ),
    );
    await holdTwoFingers(tester);
    await tapReset(tester);
    expect(find.text('Remettre la progression à zéro ?'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('test-tools-reset-cancel')));
    await tester.pumpAndSettle();
    expect(calls, 0);
    expect(find.textContaining('Progression remise à zéro'), findsNothing);
  });

  testWidgets('confirming resets and reports the count', (tester) async {
    final steps = <String>[];
    await pumpApp(
      tester,
      reset: ResetProgress(
        deleteRemote: () async => steps.add('remote'),
        deleteLocal: () async {
          steps.add('local');
          return steps.length == 2 ? 42 : 0;
        },
      ),
    );
    await holdTwoFingers(tester);
    await tapReset(tester);
    await tester.tap(find.byKey(const ValueKey('test-tools-reset-confirm')));
    await tester.pumpAndSettle();
    // Two passes; the count is the first local one.
    expect(steps, ['remote', 'local', 'remote', 'local']);
    expect(
      find.text(
        'Progression remise à zéro (42 cartes effacées sur ce téléphone)',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a failed reset is shown, not thrown', (tester) async {
    await pumpApp(
      tester,
      reset: ResetProgress(
        deleteRemote: () async => throw StateError('offline'),
        deleteLocal: () async => fail('local must stay untouched'),
      ),
    );
    await holdTwoFingers(tester);
    await tapReset(tester);
    await tester.tap(find.byKey(const ValueKey('test-tools-reset-confirm')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Échec de la remise à zéro'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('test-tools-reset-progress')),
      findsOneWidget,
    );
  });

  TextButton buttonOf(WidgetTester tester, Finder finder) =>
      tester.widget<TextButton>(
        find.ancestor(of: finder, matching: find.byType(TextButton)).first,
      );

  testWidgets('one progress write at a time: marking blocks the reset', (
    tester,
  ) async {
    final mark = _FakeMarkKnown()..hold = Completer<void>();
    var resets = 0;
    await pumpApp(
      tester,
      lists: [_list('l1', 'Salutations')],
      markKnown: mark,
      reset: ResetProgress(
        deleteRemote: () async => resets++,
        deleteLocal: () async => 0,
      ),
    );
    await holdTwoFingers(tester);
    await tester.tap(find.text('Marquer connue'));
    await tester.pump();

    // While « Marquer connue » writes its cards, the reset cannot start.
    final reset = find.byKey(const ValueKey('test-tools-reset-progress'));
    await tester.scrollUntilVisible(
      reset,
      200,
      scrollable: find
          .descendant(
            of: find.byType(TestToolsScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(tester.widget<TextButton>(reset).onPressed, isNull);

    mark.hold!.complete();
    await tester.pumpAndSettle();
    expect(tester.widget<TextButton>(reset).onPressed, isNotNull);
    expect(resets, 0);
  });

  testWidgets('one progress write at a time: the reset blocks marking', (
    tester,
  ) async {
    final hold = Completer<void>();
    final mark = _FakeMarkKnown();
    await pumpApp(
      tester,
      lists: [_list('l1', 'Salutations')],
      markKnown: mark,
      reset: ResetProgress(
        deleteRemote: () => hold.future,
        deleteLocal: () async => 0,
      ),
    );
    await holdTwoFingers(tester);
    await tapReset(tester);
    await tester.tap(find.byKey(const ValueKey('test-tools-reset-confirm')));
    // The reset spinner runs: settle the dialog only.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final markButton = find.text('Marquer connue');
    await tester.scrollUntilVisible(
      markButton,
      -200,
      scrollable: find
          .descendant(
            of: find.byType(TestToolsScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(buttonOf(tester, markButton).onPressed, isNull);

    hold.complete();
    await tester.pumpAndSettle();
    expect(buttonOf(tester, markButton).onPressed, isNotNull);
    expect(mark.marked, isEmpty);
  });

  testWidgets('the screen cannot be left while a reset runs', (tester) async {
    final hold = Completer<void>();
    await pumpApp(
      tester,
      reset: ResetProgress(
        deleteRemote: () => hold.future,
        deleteLocal: () async => 0,
      ),
    );
    await holdTwoFingers(tester);
    await tapReset(tester);
    await tester.tap(find.byKey(const ValueKey('test-tools-reset-confirm')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // Back does nothing: no quiz can be started meanwhile.
    await tester.pageBack();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(TestToolsScreen), findsOneWidget);

    hold.complete();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(TestToolsScreen), findsNothing);
    expect(find.text('settings'), findsOneWidget);
  });
}
