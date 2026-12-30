import 'dart:convert';

// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ponderin/core/theme/app_theme.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/presentation/providers/grammar/grammar_provider.dart';
import 'package:ponderin/domain/entities/vocabulary_list.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import 'package:ponderin/presentation/providers/settings/default_pair_provider.dart';
import 'package:ponderin/presentation/screens/home/today_screen.dart';
import 'package:ponderin/presentation/screens/quiz/prepare_session_screen.dart';

import '../../helpers/pump_screen.dart';
import '../../helpers/local_owner.dart';

void main() {
  for (final locale in ['fr', 'en', 'ko']) {
    for (final pairSheet in [true, false]) {
      testWidgets(
        '${pairSheet ? 'pair' : 'source'} sheet announces overflow before a gesture in $locale',
        (tester) async {
          SharedPreferences.setMockInitialValues({});
          final copy =
              jsonDecode(
                    (await tester.runAsync(
                      () => rootBundle.loadString(
                        'assets/translations/$locale.json',
                      ),
                    ))!,
                  )
                  as Map<String, dynamic>;
          final translations = Translations(copy);
          Localization.load(
            Locale(locale),
            translations: translations,
            fallbackTranslations: translations,
          );
          addTearDown(initTestLocalization);
          tester.view.physicalSize = const Size(568, 320);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final router = GoRouter(
            routes: [
              GoRoute(
                path: '/',
                builder: (_, _) => pairSheet
                    ? const TodayScreen()
                    : const PrepareSessionScreen(),
              ),
            ],
          );
          addTearDown(router.dispose);
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                ...signedInAs(null),
                myListsProvider.overrideWith(
                  (ref) => Stream.value([
                    for (final name in ['Animaux', 'Cuisine', 'Voyage'])
                      VocabularyList(
                        id: name,
                        ownerId: 'u',
                        name: name,
                        createdAt: DateTime(2026),
                        updatedAt: DateTime(2026),
                      ),
                  ]),
                ),
                dueCountForPairProvider.overrideWith(
                  (ref, pair) => Stream.value(3),
                ),
                grammarRulesProvider.overrideWith((_, _) async => const []),
                grammarProgressProvider.overrideWith(
                  (_) => Stream.value(const {}),
                ),
              ],
              child: MaterialApp.router(
                theme: AppTheme.light,
                routerConfig: router,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: const TextScaler.linear(2),
                    disableAnimations: true,
                  ),
                  child: child!,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final opener = find.byKey(
            ValueKey(
              pairSheet ? WidgetKeys.homePairPicker : WidgetKeys.startSource,
            ),
          );
          await tester.ensureVisible(opener);
          await tester.tap(opener);
          await tester.pumpAndSettle();
          final cue = find.descendant(
            of: find.byType(BottomSheet),
            matching: find.text(copy['v3.scroll_hint'] as String),
          );
          expect(cue, findsOneWidget);
          final opacity = find
              .ancestor(of: cue, matching: find.byType(AnimatedOpacity))
              .first;
          expect(tester.widget<AnimatedOpacity>(opacity).opacity, 1);
          // Only after observing the cue, scroll to an initially hidden option.
          if (pairSheet) {
            for (final (base, target, label) in [
              ('fr', 'ko', 'Français → 한국어'),
              ('en', 'ko', 'English → 한국어'),
              ('ko', 'fr', '한국어 → Français'),
            ]) {
              expect(
                find.descendant(
                  of: find.byKey(ValueKey(WidgetKeys.homePair(base, target))),
                  matching: find.textContaining(label),
                ),
                findsOneWidget,
              );
            }
          }
          final option = pairSheet
              ? find.byKey(ValueKey(WidgetKeys.homePair('ko', 'fr')))
              : find.byKey(ValueKey(WidgetKeys.startSmart('inprogress')));
          await tester.ensureVisible(option);
          await tester.pumpAndSettle();
          await tester.tap(option);
          await tester.pumpAndSettle();
          if (pairSheet) {
            final container = ProviderScope.containerOf(
              tester.element(find.byType(TodayScreen)),
            );
            expect(container.read(defaultPairProvider), ('ko', 'fr'));
          } else {
            expect(
              find.descendant(
                of: opener,
                matching: find.text(
                  copy['start_session.smart_in_progress'] as String,
                ),
              ),
              findsOneWidget,
            );
          }
          expect(tester.takeException(), isNull);
          await unmountScreen(tester);
        },
      );
    }
  }
}
