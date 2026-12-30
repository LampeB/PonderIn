import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/presentation/providers/grammar/grammar_provider.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import 'package:ponderin/presentation/screens/home/today_screen.dart';
import 'package:ponderin/presentation/screens/quiz/prepare_session_screen.dart';
import 'package:ponderin/presentation/widgets/pond_card.dart';

import '../../helpers/local_owner.dart';
import '../../helpers/pump_screen.dart';

/// Today, Prepare a session and their sheets (language pair, what to study):
/// every choice has a name, a 48 dp target and readable text (UI-05 to UI-07,
/// V1-11). The accessibility flow walks the tabs and the screens they open;
/// these sheets are measured here.
void main() {
  setUpAll(initTestLocalization);

  Future<void> pumpHome(
    WidgetTester tester, {
    required Widget screen,
    required ThemeMode mode,
  }) async {
    SharedPreferences.setMockInitialValues({});
    await pumpScreen(
      tester,
      themeMode: mode,
      screen: MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: screen,
      ),
      overrides: [
        ...signedInAs(null),
        myListsProvider.overrideWith((ref) => Stream.value([])),
        dueCountForPairProvider.overrideWith((ref, pair) => Stream.value(3)),
        grammarRulesProvider.overrideWith((_, _) async => const []),
        grammarProgressProvider.overrideWith((_) => Stream.value(const {})),
      ],
      routes: [
        GoRoute(path: '/quiz', builder: (_, _) => const Scaffold()),
        GoRoute(path: '/lists', builder: (_, _) => const Scaffold()),
        GoRoute(path: '/grammar', builder: (_, _) => const Scaffold()),
      ],
    );
  }

  Future<void> expectAccessible(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
  }

  Future<void> open(WidgetTester tester, String key) async {
    final opener = find.byKey(ValueKey(key));
    await tester.ensureVisible(opener);
    await tester.pumpAndSettle();
    await tester.tap(opener);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
  }

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('Today, Prepare a session and their sheets give every choice a '
        'name, a 48 dp target and readable text (${mode.name} theme)', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      for (final (screen, key) in [
        (const TodayScreen(), WidgetKeys.homePairPicker),
        (const PrepareSessionScreen(), WidgetKeys.startSource),
      ]) {
        await pumpHome(tester, screen: screen, mode: mode);
        await expectAccessible(tester);
        await open(tester, key);
        await expectAccessible(tester);
        // Flutter's size guideline skips a node it cannot see whole; the
        // choices are measured one by one too.
        final choices = find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(PondChoice),
        );
        expect(choices, findsWidgets);
        for (final choice in choices.evaluate()) {
          expect(
            choice.size!.height,
            greaterThanOrEqualTo(48),
            reason: '${choice.widget}',
          );
        }
        await unmountScreen(tester);
      }
      semantics.dispose();
    });
  }
}
