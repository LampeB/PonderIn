import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:easy_localization/easy_localization.dart';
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
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/core/theme/app_theme.dart';
import 'package:ponderin/domain/entities/grammar_rule.dart';
import 'package:ponderin/presentation/providers/grammar/grammar_provider.dart';
import 'package:ponderin/presentation/providers/settings/default_pair_provider.dart';
import 'package:ponderin/presentation/screens/grammar/grammar_lesson_screen.dart';
import 'package:ponderin/presentation/widgets/app_shell.dart';
import 'package:ponderin/presentation/widgets/scroll_affordance.dart';
import '../../helpers/pump_screen.dart';
import '../../helpers/rendered_text_contrast.dart';

class _KoreanToFrenchPair extends DefaultPairNotifier {
  @override
  (String, String) build() => ('ko', 'fr');
}

class _EnglishToKoreanPair extends DefaultPairNotifier {
  @override
  (String, String) build() => ('en', 'ko');
}

final _rule = GrammarRule(
  id: 'ko-topic',
  titles: const {'fr': 'La particule de thème'},
  descriptions: const {'fr': 'Choisis 은 ou 는.'},
  explanations: const {'fr': 'La particule de thème indique ce dont on parle.'},
  workedExamples: const [
    WorkedExample(
      target: '저는 학생이에요.',
      translations: {'fr': 'Je suis étudiant.'},
    ),
  ],
  prerequisiteLists: const [],
  appliesToCategories: const ['nom'],
  minKnownWords: const {'nom': 5},
  mechanics: const ParticleMechanics(
    variants: [
      ParticleVariant(key: 'default', afterConsonant: '은', afterVowel: '는'),
    ],
  ),
  testVectors: const [],
);

Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  late GrammarRule actualRule;
  late GrammarRule actualPlaceRule;
  late GrammarRule actualFrenchNegation;
  late Map<String, dynamic> english;
  setUpAll(() async {
    await initTestLocalization();
    english =
        jsonDecode(await rootBundle.loadString('assets/translations/en.json'))
            as Map<String, dynamic>;
    final catalog =
        jsonDecode(
              await rootBundle.loadString('assets/seed/grammar/ko/rules.json'),
            )
            as Map<String, dynamic>;
    actualRule = (catalog['rules'] as List)
        .map((entry) => GrammarRule.fromJson(entry as Map<String, dynamic>))
        .firstWhere(
          (rule) => rule.id == 'particules-sujet-objet-i-ga-eul-reul',
        );
    actualPlaceRule = (catalog['rules'] as List)
        .map((entry) => GrammarRule.fromJson(entry as Map<String, dynamic>))
        .firstWhere((rule) => rule.id == 'particules-lieu-e-eseo');
    final frenchCatalog =
        jsonDecode(
              await rootBundle.loadString('assets/seed/grammar/fr/rules.json'),
            )
            as Map<String, dynamic>;
    actualFrenchNegation = (frenchCatalog['rules'] as List)
        .map((entry) => GrammarRule.fromJson(entry as Map<String, dynamic>))
        .firstWhere((rule) => rule.id == 'fr-negation-ne-pas');
  });

  for (final paged in [false, true]) {
    testWidgets(
      'compact lesson in the real shell keeps reading and pagination, paged=$paged',
      (tester) async {
        final translations = Translations(english);
        Localization.load(
          const Locale('en'),
          translations: translations,
          fallbackTranslations: translations,
        );
        final previousLocale = Intl.defaultLocale;
        Intl.defaultLocale = 'en';
        addTearDown(() {
          Intl.defaultLocale = previousLocale;
        });
        addTearDown(initTestLocalization);
        // paged=false keeps the legacy one-page reader (no lesson_pages);
        // the shipped rule now has authored pages, so strip them here.
        final rule = GrammarRule(
          id: actualRule.id,
          titles: actualRule.titles,
          descriptions: actualRule.descriptions,
          explanations: actualRule.explanations,
          workedExamples: actualRule.workedExamples,
          prerequisiteLists: actualRule.prerequisiteLists,
          appliesToCategories: actualRule.appliesToCategories,
          minKnownWords: actualRule.minKnownWords,
          mechanics: actualRule.mechanics,
          testVectors: actualRule.testVectors,
          lessonPages: !paged
              ? const []
              : [
                  LessonPage(
                    type: 'explain',
                    texts: {'en': actualRule.explanation('en')},
                  ),
                  LessonPage(
                    type: 'explain',
                    texts: {'en': actualRule.workedExamples.first.target},
                  ),
                ],
        );
        var practiced = false;
        final router = GoRouter(
          initialLocation: '/grammar/lesson',
          routes: [
            ShellRoute(
              builder: (_, _, child) => AppShell(child: child),
              routes: [
                GoRoute(
                  path: '/grammar/lesson',
                  builder: (_, _) => GrammarLessonScreen(ruleId: rule.id),
                ),
              ],
            ),
            GoRoute(
              path: '/start-session-grammar',
              builder: (_, _) {
                practiced = true;
                return const Scaffold();
              },
            ),
          ],
        );
        addTearDown(router.dispose);
        tester.view.physicalSize = const Size(568, 320);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              grammarRulesProvider.overrideWith((ref, lang) async => [rule]),
              defaultPairProvider.overrideWith(_EnglishToKoreanPair.new),
              pushOnReconnectProvider.overrideWith((ref) {}),
              connectivityStreamProvider.overrideWith(
                (ref) => Stream.value([ConnectivityResult.wifi]),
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
        expect(find.text(rule.title('en')), findsOneWidget);
        final surface = find.byType(ScrollAffordance);
        final scroll = find.descendant(
          of: surface,
          matching: find.byType(Scrollable),
        );
        final position = tester.state<ScrollableState>(scroll).position;
        expect(position.viewportDimension, greaterThan(80));
        expect(position.maxScrollExtent, greaterThan(0));
        final cue = find.descendant(
          of: surface,
          matching: find.text('lesson.scroll_hint'.tr()),
        );
        expect(
          tester
              .widget<AnimatedOpacity>(
                find
                    .ancestor(of: cue, matching: find.byType(AnimatedOpacity))
                    .first,
              )
              .opacity,
          1,
        );
        if (paged) {
          // A horizontal gesture still turns the page inside the compact scroller.
          await tester.drag(find.byType(PageView), const Offset(-450, 0));
          await tester.pumpAndSettle();
          final previous = find.text('lesson.previous'.tr());
          await tester.ensureVisible(previous);
          await tester.pumpAndSettle();
          await tester.tap(previous);
          await tester.pumpAndSettle();
          final next = find.text('lesson.next'.tr());
          await tester.ensureVisible(next);
          await tester.pumpAndSettle();
          await tester.tap(next);
          await tester.pumpAndSettle();
        }
        final practice = find.byKey(
          const ValueKey(WidgetKeys.grammarLessonPractice),
        );
        await tester.ensureVisible(practice);
        await tester.pumpAndSettle();
        expect(practice.hitTestable(), findsOneWidget);
        await tester.tap(practice);
        await tester.pumpAndSettle();
        expect(practiced, isTrue);
        expect(tester.takeException(), isNull);
        await unmountScreen(tester);
      },
    );
  }

  for (final size in [const Size(568, 320), const Size(320, 568)]) {
    testWidgets(
      'actual KO to FR example popup scrolls its translation and close action at $size',
      (tester) async {
        await pumpScreen(
          tester,
          screen: AppShell(
            child: GrammarLessonScreen(ruleId: actualFrenchNegation.id),
          ),
          overrides: [
            defaultPairProvider.overrideWith(_KoreanToFrenchPair.new),
            grammarRulesProvider.overrideWith(
              (ref, lang) async => [actualFrenchNegation],
            ),
            pushOnReconnectProvider.overrideWith((ref) {}),
            connectivityStreamProvider.overrideWith(
              (ref) => Stream.value([ConnectivityResult.wifi]),
            ),
          ],
        );
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpAndSettle();
        final example = actualFrenchNegation.workedExamples.first;
        final opener = find.text(example.target);
        await tester.ensureVisible(opener);
        await tester.pumpAndSettle();
        final readerScroll = tester.state<ScrollableState>(
          find.descendant(
            of: find.byType(ScrollAffordance),
            matching: find.byType(Scrollable),
          ),
        );
        final savedOffset = readerScroll.position.pixels;
        final visibleTarget = tester
            .getRect(opener)
            .intersect(
              tester.getRect(
                find.descendant(
                  of: find.byType(ScrollAffordance),
                  matching: find.byType(Scrollable),
                ),
              ),
            );
        expect(visibleTarget.isEmpty, isFalse);
        await tester.tapAt(visibleTarget.center);
        await tester.pumpAndSettle();
        final dialog = find.byType(BottomSheet);
        final cue = find.descendant(
          of: dialog,
          matching: find.text('v3.scroll_hint'.tr()),
        );
        expect(cue, findsOneWidget);
        final scroll = find.descendant(
          of: dialog,
          matching: find.byType(Scrollable),
        );
        final position = tester.state<ScrollableState>(scroll).position;
        expect(position.maxScrollExtent, greaterThan(0));
        expect(
          tester
              .widget<AnimatedOpacity>(
                find
                    .ancestor(of: cue, matching: find.byType(AnimatedOpacity))
                    .first,
              )
              .opacity,
          1,
        );
        final translation = find.descendant(
          of: dialog,
          matching: find.text(example.translation('ko')),
        );
        await tester.ensureVisible(translation);
        await tester.pumpAndSettle();
        final viewport = tester.getRect(scroll);
        final translatedRect = tester.getRect(translation);
        expect(translatedRect.top, greaterThanOrEqualTo(viewport.top));
        expect(translatedRect.bottom, lessThanOrEqualTo(viewport.bottom));
        final close = find.descendant(
          of: dialog,
          matching: find.byTooltip('common.close'.tr()),
        );
        await tester.ensureVisible(close);
        await tester.pumpAndSettle();
        expect(close.hitTestable(), findsOneWidget);
        await tester.tap(close);
        await tester.pumpAndSettle();
        expect(dialog, findsNothing);
        expect(readerScroll.position.pixels, savedOffset);
        expect(tester.takeException(), isNull);
        await unmountScreen(tester);
      },
    );
  }

  for (final theme in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('example detail has readable contrast in ${theme.name}', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      useFallbackFontsForContrast();
      await pumpScreen(
        tester,
        screen: const GrammarLessonScreen(ruleId: 'ko-topic'),
        overrides: [
          grammarRulesProvider.overrideWith((ref, lang) async => [_rule]),
        ],
        themeMode: theme,
      );
      final contrast = await renderedTextContrast(
        tester,
        find.text('lesson.example_open'.tr()),
      );
      expect(contrast, inInclusiveRange(4.5, 21.0));
    });
  }

  for (final (label, Future<List<GrammarRule>> Function() load) in [
    ('a rule id missing from the catalog', () async => [_rule]),
    (
      'a catalog that fails to load',
      () => Future<List<GrammarRule>>.error(StateError('asset missing')),
    ),
  ]) {
    testWidgets('$label shows the unavailable-lesson message', (tester) async {
      await pumpScreen(
        tester,
        screen: const GrammarLessonScreen(ruleId: 'ko-unknown'),
        overrides: [grammarRulesProvider.overrideWith((ref, lang) => load())],
        settle: false,
      );
      await tester.pump();

      expect(find.text('lesson.not_found'.tr()), findsOneWidget);
      expect(find.text(_rule.explanation('fr')), findsNothing);
    });
  }

  testWidgets('opens contextual example details without leaving the lesson', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      screen: const GrammarLessonScreen(ruleId: 'ko-topic'),
      overrides: [
        grammarRulesProvider.overrideWith((ref, lang) async => [_rule]),
      ],
      settle: false,
    );

    expect(
      find.byKey(const ValueKey(WidgetKeys.screenGrammarLesson)),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.arrow_back_ios_new_rounded), findsNothing);
    expect(find.text(_rule.explanation('fr')), findsOneWidget);
    await tester.tap(find.text('저는 학생이에요.'));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Je suis étudiant.'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('common.close'.tr()));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey(WidgetKeys.screenGrammarLesson)),
      findsOneWidget,
    );
  });

  testWidgets('the summary shows the forms and the whole rule, then gives the '
      'page back', (tester) async {
    await pumpScreen(
      tester,
      screen: GrammarLessonScreen(ruleId: actualRule.id),
      overrides: [
        grammarRulesProvider.overrideWith(
          (ref, lang) async => [_rule, actualRule],
        ),
      ],
    );
    // Its place on the Path, and the part being read.
    expect(find.text('NIVEAU 1 · LEÇON 2'), findsOneWidget);
    expect(find.text('Partie 1 sur 6'), findsOneWidget);
    expect(_key(WidgetKeys.grammarLessonPrevious), findsNothing);
    await tester.tap(_key(WidgetKeys.grammarLessonNext));
    await tester.pumpAndSettle();
    expect(find.text('Partie 2 sur 6'), findsOneWidget);
    expect(_key(WidgetKeys.grammarLessonPrevious), findsOneWidget);

    await tester.tap(_key(WidgetKeys.lessonSummaryOpen));
    await tester.pumpAndSettle();
    final summary = _key(WidgetKeys.lessonSummary);
    Finder inSummary(String text) =>
        find.descendant(of: summary, matching: find.text(text));
    // One row a particle: its form after a vowel, then after a consonant.
    final rows = tester
        .widget<Table>(
          find.descendant(of: summary, matching: find.byType(Table)),
        )
        .children;
    expect(rows, hasLength(3));
    double x(String text) => tester.getCenter(inSummary(text)).dx;
    double y(String text) => tester.getCenter(inSummary(text)).dy;
    for (final (name, vowel, consonant) in [
      ('de sujet', '가', '이'),
      ("d'objet", '를', '을'),
    ]) {
      expect(y(vowel), closeTo(y(name), 1));
      expect(y(consonant), closeTo(y(name), 1));
      expect(x(vowel), closeTo(x('Après une voyelle'), 60));
      expect(x(consonant), greaterThan(x(vowel)));
    }
    expect(inSummary(actualRule.explanation('fr')), findsOneWidget);
    for (final example in actualRule.workedExamples) {
      expect(inSummary(example.target), findsOneWidget);
      expect(inSummary(example.translation('fr')), findsOneWidget);
    }

    await tester.tap(find.byTooltip('common.close'.tr()));
    await tester.pumpAndSettle();
    expect(summary, findsNothing);
    expect(find.text('Partie 2 sur 6'), findsOneWidget);
    await tester.tap(_key(WidgetKeys.grammarLessonPrevious));
    await tester.pumpAndSettle();
    expect(find.text('Partie 1 sur 6'), findsOneWidget);
  });

  testWidgets('the summary of particles that never change has no table', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      screen: GrammarLessonScreen(ruleId: actualPlaceRule.id),
      overrides: [
        grammarRulesProvider.overrideWith(
          (ref, lang) async => [actualPlaceRule],
        ),
      ],
    );
    await tester.tap(_key(WidgetKeys.lessonSummaryOpen));
    await tester.pumpAndSettle();
    expect(_key(WidgetKeys.lessonSummary), findsOneWidget);
    expect(find.byType(Table), findsNothing);
  });

  testWidgets('the summary of a rule without two forms has no table', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      screen: GrammarLessonScreen(ruleId: actualFrenchNegation.id),
      overrides: [
        defaultPairProvider.overrideWith(_KoreanToFrenchPair.new),
        grammarRulesProvider.overrideWith(
          (ref, lang) async => [actualFrenchNegation],
        ),
      ],
    );
    await tester.tap(_key(WidgetKeys.lessonSummaryOpen));
    await tester.pumpAndSettle();
    expect(find.byType(Table), findsNothing);
    // Explained in the learner's own language.
    expect(
      find.descendant(
        of: _key(WidgetKeys.lessonSummary),
        matching: find.text(actualFrenchNegation.explanation('ko')),
      ),
      findsOneWidget,
    );
  });

  testWidgets('Korean is never under 18 in a lesson', (tester) async {
    await pumpScreen(
      tester,
      screen: GrammarLessonScreen(ruleId: actualRule.id),
      overrides: [
        grammarRulesProvider.overrideWith((ref, lang) async => [actualRule]),
      ],
    );
    final hangul = RegExp('[가-힣]');
    var read = 0, examples = 0;
    void check() {
      for (final text in tester.widgetList<RichText>(find.byType(RichText))) {
        void visit(InlineSpan span, double size) {
          if (span is! TextSpan) return;
          final own = span.style?.fontSize ?? size;
          if (hangul.hasMatch(span.text ?? '')) {
            read++;
            expect(own, greaterThanOrEqualTo(18), reason: span.text);
          }
          for (final child in span.children ?? const <InlineSpan>[]) {
            visit(child, own);
          }
        }

        visit(text.text, 14);
      }
    }

    while (_key(WidgetKeys.grammarLessonNext).evaluate().isNotEmpty) {
      check();
      final example = find.text('lesson.example_open'.tr());
      if (example.evaluate().isNotEmpty) {
        await tester.tap(example.first);
        await tester.pumpAndSettle();
        check();
        await tester.tap(find.byIcon(Icons.close_rounded).last);
        await tester.pumpAndSettle();
        examples++;
      }
      await tester.tap(_key(WidgetKeys.grammarLessonNext));
      await tester.pumpAndSettle();
    }
    expect(examples, greaterThan(0));
    await tester.tap(_key(WidgetKeys.lessonCheckChoice(0)));
    await tester.pumpAndSettle();
    check();
    await tester.tap(_key(WidgetKeys.lessonSummaryOpen));
    await tester.pumpAndSettle();
    check();
    expect(read, greaterThan(30));
  });

  testWidgets('with reduced motion a page turns at once', (tester) async {
    await pumpScreen(
      tester,
      screen: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: GrammarLessonScreen(ruleId: actualRule.id),
        ),
      ),
      overrides: [
        grammarRulesProvider.overrideWith((ref, lang) async => [actualRule]),
      ],
    );
    await tester.tap(_key(WidgetKeys.grammarLessonNext));
    await tester.pump();
    await tester.pump();
    expect(tester.widget<PageView>(find.byType(PageView)).controller!.page, 1);
  });

  testWidgets('a fixed quick check reveals the answer and its feedback', (
    tester,
  ) async {
    final rule = GrammarRule(
      id: 'ko-topic',
      titles: _rule.titles,
      descriptions: _rule.descriptions,
      explanations: _rule.explanations,
      workedExamples: _rule.workedExamples,
      lessonPages: const [
        LessonPage(
          type: 'check',
          texts: {'fr': 'Tu parles de ton ami (친구).'},
          choices: ['친구은', '친구는'],
          answer: 1,
          feedbacks: {'fr': '친구 se termine par une voyelle : 친구는.'},
        ),
      ],
      prerequisiteLists: const [],
      appliesToCategories: const ['nom'],
      minKnownWords: const {'nom': 5},
      mechanics: _rule.mechanics,
      testVectors: const [],
    );
    await pumpScreen(
      tester,
      screen: const GrammarLessonScreen(ruleId: 'ko-topic'),
      overrides: [
        grammarRulesProvider.overrideWith((ref, lang) async => [rule]),
      ],
      settle: false,
    );

    expect(find.text('Tu parles de ton ami (친구).'), findsOneWidget);
    expect(find.text('lesson.check_label'.tr()), findsOneWidget);
    expect(
      find.byKey(const ValueKey(WidgetKeys.lessonCheckVerdict)),
      findsNothing,
    );
    expect(find.text('친구 se termine par une voyelle : 친구는.'), findsNothing);

    await tester.tap(find.byKey(ValueKey(WidgetKeys.lessonCheckChoice(0))));
    await tester.pump();
    expect(
      find.text('lesson.check_wrong'.tr(namedArgs: {'answer': '친구는'})),
      findsOneWidget,
    );
    expect(find.text('친구 se termine par une voyelle : 친구는.'), findsOneWidget);
    // The verdict is marked by icons, not only by a faint tint.
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    expect(find.byIcon(Icons.cancel_rounded), findsOneWidget);

    await tester.tap(find.byKey(ValueKey(WidgetKeys.lessonCheckChoice(1))));
    await tester.pump();
    expect(find.text('lesson.check_correct'.tr()), findsOneWidget);
    // The quick check is not graded: the reader still leads to practice.
    expect(
      find.byKey(const ValueKey(WidgetKeys.grammarLessonPractice)),
      findsOneWidget,
    );
  });

  test('the wrong-answer verdict never doubles a full stop', () {
    final plain = checkWrongVerdict('친구는');
    expect(plain, 'lesson.check_wrong'.tr(namedArgs: {'answer': '친구는'}));
    expect(checkWrongVerdict('저는 역에 가요.'), isNot(contains('가요..')));
    expect(checkWrongVerdict('저는 역에 가요.'), contains('저는 역에 가요.'));
    expect(checkWrongVerdict('어디예요?'), isNot(contains('?.')));
    expect(checkWrongVerdict('어디예요?'), contains('어디예요?'));
  });

  testWidgets('continues from the final lesson page to practice', (
    tester,
  ) async {
    String? route;
    await pumpScreen(
      tester,
      screen: const GrammarLessonScreen(ruleId: 'ko-topic'),
      overrides: [
        grammarRulesProvider.overrideWith((ref, lang) async => [_rule]),
      ],
      routes: [
        GoRoute(
          path: '/start-session-grammar',
          builder: (_, state) {
            route = state.uri.toString();
            return const SizedBox();
          },
        ),
      ],
      settle: false,
    );

    await tester.tap(
      find.byKey(const ValueKey(WidgetKeys.grammarLessonPractice)),
    );
    await tester.pump(const Duration(milliseconds: 250));
    final destination = Uri.parse(route!);
    expect(destination.path, '/start-session-grammar');
    expect(destination.queryParameters, {
      'rule': 'ko-topic',
      'langA': 'fr',
      'langB': 'ko',
    });
  });

  testWidgets('French lesson practice preserves its rule and Korean base', (
    tester,
  ) async {
    Uri? destination;
    String? curriculum;
    final french = GrammarRule(
      id: 'fr-articles-le-la',
      titles: const {'fr': 'Les articles'},
      descriptions: const {'fr': 'Choisir un article.'},
      explanations: const {
        'fr': 'Le pour un nom masculin.',
        'ko': '남성 명사 앞에는 le를 써요.',
      },
      workedExamples: const [
        WorkedExample(target: 'le café', translations: {'ko': '커피'}),
      ],
      prerequisiteLists: const [],
      appliesToCategories: const ['nom'],
      minKnownWords: const {'nom': 1},
      mechanics: const ArticleMechanics(forms: {'m': 'le', 'f': 'la'}),
      testVectors: const [],
    );
    await pumpScreen(
      tester,
      screen: const GrammarLessonScreen(ruleId: 'fr-articles-le-la'),
      overrides: [
        defaultPairProvider.overrideWith(_KoreanToFrenchPair.new),
        grammarRulesProvider.overrideWith((ref, lang) async {
          curriculum = lang;
          return [french];
        }),
      ],
      routes: [
        GoRoute(
          path: '/start-session-grammar',
          builder: (_, state) {
            destination = state.uri;
            return const SizedBox();
          },
        ),
      ],
      settle: false,
    );
    expect(curriculum, 'fr');
    // Teaching follows the Korean base while navigation remains in French.
    expect(find.text('NIVEAU 1 · LEÇON 1'), findsOneWidget);
    expect(find.text('Les articles'), findsOneWidget);
    expect(find.text('남성 명사 앞에는 le를 써요.'), findsOneWidget);
    expect(find.text('Le pour un nom masculin.'), findsNothing);
    await tester.tap(find.text('le café'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(BottomSheet), matching: find.text('커피')),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('common.close'.tr()));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey(WidgetKeys.grammarLessonPractice)),
    );
    await tester.pump(const Duration(milliseconds: 250));
    expect(destination!.path, '/start-session-grammar');
    expect(destination!.queryParameters, {
      'rule': 'fr-articles-le-la',
      'langA': 'ko',
      'langB': 'fr',
    });
  });
}
