import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vocab_kr/app.dart';
import 'package:vocab_kr/domain/entities/app_user.dart';
import 'package:vocab_kr/presentation/providers/auth/auth_provider.dart';
import 'package:vocab_kr/presentation/providers/settings/dev_grammar_unlock_provider.dart';
import 'package:vocab_kr/presentation/screens/test_tools/test_tools_screen.dart';

/// The hidden admin screen of the test builds (docs/test-tools.md). Flutter
/// tests run in debug mode, where test tools are on; the product-mode denial
/// is checked by test/helpers/check_release_test_tools.dart.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<ProviderContainer> pumpApp(WidgetTester tester) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('home')),
        ),
        ...testToolsRoutes,
      ],
    );
    addTearDown(router.dispose);
    final container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWithValue(
          AppUser(
            id: 'user-1',
            email: 'qa@example.com',
            username: 'qa',
            createdAt: DateTime(2026),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          routerConfig: router,
          builder: (_, child) => withTestToolsGesture(router, child!),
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

  testWidgets('a two-finger long press opens the screen once, from anywhere', (
    tester,
  ) async {
    await pumpApp(tester);
    expect(find.byType(TestToolsScreen), findsNothing);

    await holdTwoFingers(tester);
    expect(find.byType(TestToolsScreen), findsOneWidget);
    expect(find.text('qa@example.com\nuser-1'), findsOneWidget);

    // Already open: the gesture does not stack a second copy.
    await holdTwoFingers(tester);
    await tester.pageBack();
    await tester.pumpAndSettle();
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
}
