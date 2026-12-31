import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ponderin/core/theme/app_theme.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/domain/entities/variant_progress.dart';
import 'package:ponderin/domain/entities/vocabulary_list.dart';
import 'package:ponderin/domain/entities/grammar_rule.dart';
import 'package:ponderin/domain/usecases/quiz/get_due_cards_usecase.dart'
    show QuizSource;
import 'package:ponderin/presentation/providers/grammar/grammar_provider.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import 'package:ponderin/presentation/providers/quiz/quiz_provider.dart';
import 'package:ponderin/presentation/providers/quiz/quiz_availability_provider.dart';
import 'package:ponderin/presentation/screens/grammar/grammar_lesson_screen.dart';
import 'package:ponderin/presentation/screens/grammar/path_screen.dart';
import 'package:ponderin/presentation/screens/home/today_screen.dart';
import 'package:ponderin/presentation/screens/quiz/prepare_session_screen.dart';
import 'package:ponderin/presentation/screens/quiz/start_session_screen.dart';
import 'package:ponderin/presentation/widgets/pond_card.dart';
import 'package:ponderin/presentation/widgets/scroll_affordance.dart';
import 'package:ponderin/presentation/widgets/study/study_page.dart';
import '../../helpers/pump_screen.dart';
import '../../helpers/rendered_text_contrast.dart';
import '../../helpers/local_owner.dart';

/// The exercises of a lesson: the lesson, the mode and the count on one screen.
/// The CTA fires /quiz with exactly the QuizArgs assembled.

final _now = DateTime(2026, 7, 3);

const _frenchPlural = GrammarRule(
  id: 'fr-plural-s',
  titles: {'fr': 'Le pluriel en -s', 'ko': '-s 복수형'},
  descriptions: {},
  explanations: {'fr': 'On ajoute un s au nom.', 'ko': '명사 뒤에 s를 붙여요.'},
  workedExamples: [
    WorkedExample(
      target: 'les pommes',
      translations: {'fr': 'des pommes', 'ko': '사과 여러 개'},
    ),
  ],
  prerequisiteLists: [],
  appliesToCategories: ['nom'],
  minKnownWords: {'nom': 1},
  mechanics: PluralMechanics(irregulars: {}),
  testVectors: [],
);

VocabularyList _list(
  String id,
  String name, {
  int wordCount = 5,
  String langA = 'fr',
  String langB = 'ko',
}) => VocabularyList(
  id: id,
  ownerId: 'u',
  name: name,
  wordCount: wordCount,
  langA: langA,
  langB: langB,
  createdAt: _now,
  updatedAt: _now,
);

GrammarRule _rule(String id, String title) => GrammarRule(
  id: id,
  titles: {'fr': title},
  descriptions: const {'fr': ''},
  explanations: const {'fr': 'Une explication.'},
  workedExamples: const [
    WorkedExample(target: '저는 학생이에요', translations: {'fr': 'Je suis étudiant'}),
  ],
  prerequisiteLists: const ['Salutations & politesse'],
  appliesToCategories: const ['nom'],
  minKnownWords: const {'nom': 5},
  mechanics: const ParticleMechanics(
    variants: [
      ParticleVariant(key: 'default', afterConsonant: '은', afterVowel: '는'),
    ],
  ),
  testVectors: const [],
);

void main() {
  setUpAll(initTestLocalization);

  QuizArgs? capturedArgs;

  Future<void> pump(
    WidgetTester tester, {
    String? initialRuleId,
    String? langA,
    String? langB,
    GrammarRule? rule,
    List<RuleStatus>? statuses,
    ThemeMode themeMode = ThemeMode.light,
  }) {
    capturedArgs = null;
    return pumpScreen(
      tester,
      themeMode: themeMode,
      screen: StartSessionScreen(
        initialRuleId: initialRuleId,
        initialLangA: langA,
        initialLangB: langB,
      ),
      overrides: [
        grammarPrerequisiteNameKeysProvider.overrideWith(
          (ref) async => {
            'starter-food': 'seed.list.starter-food.name',
            'starter-daily-life': 'seed.list.starter-daily-life.name',
          },
        ),
        ruleStatusesProvider.overrideWith(
          (ref, lang) async =>
              statuses ??
              [
                RuleStatus(
                  rule:
                      rule ??
                      _rule(
                        initialRuleId ?? 'regle-debloquee',
                        'La particule de thème',
                      ),
                  availability: RuleAvailability.unlocked,
                  missingLists: const [],
                  enoughWords: true,
                  correct: 3,
                ),
                RuleStatus(
                  rule: _rule('regle-verrouillee', 'Le présent poli'),
                  availability: RuleAvailability.locked,
                  missingLists: const ['La nourriture'],
                  prereqNames: const {'La nourriture': 'La nourriture'},
                  enoughWords: true,
                  correct: 0,
                ),
              ],
        ),
      ],
      routes: [
        GoRoute(
          path: '/quiz',
          builder: (_, state) {
            capturedArgs = state.extra as QuizArgs?;
            return const Scaffold(body: SizedBox());
          },
        ),
      ],
    );
  }

  Finder byKey(String key) => find.byKey(ValueKey(key));

  bool startable(WidgetTester tester) =>
      tester
          .widget<PondMainButton>(byKey(WidgetKeys.startSessionStart))
          .onPressed !=
      null;

  VoidCallback? choice(WidgetTester tester, String key) =>
      tester.widget<PondChoice>(byKey(key)).onTap;

  final card = QuizCard(
    progress: VariantProgress(
      id: 'p',
      userId: 'u',
      variantId: 'v',
      direction: QuizDirection.frToKo,
      createdAt: _now,
      updatedAt: _now,
    ),
    questionWord: 'chat',
    answerWords: const ['고양이'],
  );
  for (final entry in {
    'fr': ['DERNIÈRE CARTE', '3 CARTES À DÉPILER'],
    'en': ['LAST CARD', '3 CARDS LEFT'],
    'ko': ['마지막 카드', '남은 카드 3장'],
  }.entries) {
    testWidgets('remaining counters use ${entry.key}', (tester) async {
      final raw = (await tester.runAsync(
        () => rootBundle.loadString('assets/translations/${entry.key}.json'),
      ))!;
      final translations = Translations(
        jsonDecode(raw) as Map<String, dynamic>,
      );
      Localization.load(
        Locale(entry.key),
        translations: translations,
        fallbackTranslations: translations,
      );
      addTearDown(initTestLocalization);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Column(
            children: [
              for (final left in [1, 3])
                Expanded(
                  child: StudyPage(
                    quiz: QuizState(cards: List.filled(left, card)),
                    onQuit: () {},
                    child: const SizedBox.shrink(),
                  ),
                ),
            ],
          ),
        ),
      );
      for (final label in entry.value) {
        expect(find.text(label), findsOneWidget);
      }
      await unmountScreen(tester);
    });
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.ensureVisible(byKey(key));
    await tester.tap(byKey(key), warnIfMissed: false);
    await tester.pumpAndSettle();
  }

  Future<void> activateByKeyboard(WidgetTester tester, String key) async {
    final element = tester.element(byKey(key));
    bool containsFocus() {
      final focused = FocusManager.instance.primaryFocus?.context as Element?;
      if (focused == element) return true;
      var found = false;
      focused?.visitAncestorElements((ancestor) {
        found = ancestor == element;
        return !found;
      });
      return found;
    }

    for (var tabs = 0; tabs < 20 && !containsFocus(); tabs++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
    }
    expect(containsFocus(), isTrue, reason: '$key must be reachable by Tab');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
  }

  Future<void> pumpTrail(WidgetTester tester) {
    SharedPreferences.setMockInitialValues({});
    final rule = _rule('ko-topic', 'La particule de thème');
    return pumpScreen(
      tester,
      screen: const TickerMode(enabled: false, child: TodayScreen()),
      overrides: [
        ...signedInAs(null),
        myListsProvider.overrideWith(
          (ref) => Stream.value([_list('l1', 'Animaux')]),
        ),
        dueCountForPairProvider.overrideWith((ref, pair) => Stream.value(4)),
        quizAvailabilityProvider.overrideWith(
          (ref, q) => Stream.value(q.source == QuizSource.allDue ? 4 : 0),
        ),
        studiedListIdsProvider.overrideWith((ref) => Stream.value(const {})),
        grammarRulesProvider.overrideWith((ref, lang) async => [rule]),
        ruleStatusesProvider.overrideWith(
          (ref, lang) async => [
            RuleStatus(
              rule: rule,
              availability: RuleAvailability.unlocked,
              missingLists: const [],
              enoughWords: true,
              correct: 0,
            ),
          ],
        ),
      ],
      routes: [
        GoRoute(path: '/path', builder: (_, _) => const PathScreen()),
        GoRoute(
          path: '/grammar/:ruleId',
          builder: (_, state) =>
              GrammarLessonScreen(ruleId: state.pathParameters['ruleId']!),
        ),
        vocabularySessionRoute(),
        GoRoute(
          path: '/start-session-grammar',
          builder: (_, state) => StartSessionScreen(
            initialRuleId: state.uri.queryParameters['rule'],
            initialLangA: state.uri.queryParameters['langA'],
            initialLangB: state.uri.queryParameters['langB'],
          ),
        ),
        GoRoute(
          path: '/quiz',
          builder: (context, _) => Scaffold(
            body: BackButton(
              key: const ValueKey('quiz-back'),
              onPressed: () => context.pop(),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> appBarBack(WidgetTester tester) async {
    final semantics = tester.ensureSemantics();
    final back = find.byTooltip('common.back'.tr());
    expect(back, findsOneWidget);
    expect(
      tester.getSemantics(back).getSemanticsData().tooltip,
      'common.back'.tr(),
    );
    await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
    await tester.pumpAndSettle();
    semantics.dispose();
  }

  testWidgets('another activity opens its setup and returns to Today', (
    tester,
  ) async {
    await pumpTrail(tester);
    await tapKey(tester, WidgetKeys.todayOther);
    expect(byKey(WidgetKeys.screenStartSession), findsOneWidget);
    await tapKey(tester, WidgetKeys.startQuizType('typing'));
    await tapKey(tester, WidgetKeys.startSessionStart);
    await tapKey(tester, 'quiz-back');
    expect(byKey(WidgetKeys.screenStartSession), findsOneWidget);
    await tester.tap(find.byTooltip('common.close'.tr()));
    await tester.pumpAndSettle();
    expect(byKey(WidgetKeys.screenHome), findsOneWidget);
    // The mode of that session is the one Today proposes now.
    expect(find.text('v3.mode_typing'.tr()), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('lesson quiz returns through setup and reader to Today', (
    tester,
  ) async {
    await pumpTrail(tester);
    await tapKey(tester, WidgetKeys.todayLesson);
    await tapKey(tester, WidgetKeys.grammarRuleOpenLesson('ko-topic'));
    await tapKey(tester, WidgetKeys.grammarLessonPractice);
    await tapKey(tester, WidgetKeys.startQuizType('typing'));
    await tapKey(tester, WidgetKeys.startCount(10));
    await tapKey(tester, WidgetKeys.startSessionStart);

    await tapKey(tester, 'quiz-back');
    expect(byKey(WidgetKeys.screenStartSession), findsOneWidget);
    await tester.tap(find.byTooltip('common.close'.tr()));
    await tester.pumpAndSettle();
    expect(byKey(WidgetKeys.screenGrammarLesson), findsOneWidget);
    await appBarBack(tester);
    expect(byKey(WidgetKeys.screenPath), findsOneWidget);
    await appBarBack(tester);
    expect(byKey(WidgetKeys.screenHome), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keyboard selects mode and count and starts the quiz', (
    tester,
  ) async {
    await pump(tester, initialRuleId: 'regle-debloquee');

    bool? selected(String key) {
      final flags = tester
          .getSemantics(byKey(key))
          .getSemanticsData()
          .flagsCollection;
      expect(flags.isButton, isTrue, reason: '$key must expose a button');
      return flags.isSelected.toBoolOrNull();
    }

    final semantics = tester.ensureSemantics();
    try {
      final typing = WidgetKeys.startQuizType('typing');
      final count = WidgetKeys.startCount(20);
      // Nothing is chosen for the learner.
      expect(selected(typing), isFalse);
      expect(selected(count), isFalse);
      await activateByKeyboard(tester, typing);
      expect(selected(typing), isTrue);
      expect(startable(tester), isFalse);
      await activateByKeyboard(tester, count);
      expect(selected(count), isTrue);
      await activateByKeyboard(tester, WidgetKeys.startSessionStart);
    } finally {
      semantics.dispose();
    }

    expect(capturedArgs?.source, QuizSource.grammar);
    expect(capturedArgs?.mode, QuizMode.typing);
    expect(capturedArgs?.cardLimit, 20);
  });

  testWidgets(
    'grammar flow: a lesson is chosen after a look at its summary, starting '
    'fires /quiz with a grammar source; locked lessons are closed',
    (tester) async {
      await pump(tester);

      await tapKey(tester, WidgetKeys.startSource);

      final locked = WidgetKeys.startRule('regle-verrouillee');
      expect(find.textContaining('La nourriture'), findsOneWidget);
      expect(choice(tester, locked), isNull);
      expect(
        byKey(WidgetKeys.startRuleSummary('regle-verrouillee')),
        findsNothing,
      );
      await tapKey(tester, locked);
      expect(byKey(locked), findsOneWidget);

      await tapKey(tester, WidgetKeys.startRuleSummary('regle-debloquee'));
      expect(find.text('Une explication.'), findsOneWidget);
      expect(find.text('저는 학생이에요'), findsOneWidget);
      await tester.tap(find.byTooltip('common.close'.tr()).last);
      await tester.pumpAndSettle();

      await tapKey(tester, WidgetKeys.startRule('regle-debloquee'));
      expect(find.text('La particule de thème'), findsOneWidget);

      await tapKey(tester, WidgetKeys.startQuizType('typing'));
      expect(byKey(WidgetKeys.startDirection('frToKo')), findsNothing);
      await tapKey(tester, WidgetKeys.startCount(10));
      await tapKey(tester, WidgetKeys.startSessionStart);

      expect(capturedArgs, isNotNull);
      expect(capturedArgs!.source, QuizSource.grammar);
      expect(capturedArgs!.ruleId, 'regle-debloquee');
      expect(capturedArgs!.mode, QuizMode.typing);
    },
  );

  for (final locale in ['fr', 'en', 'ko']) {
    testWidgets('setup resolves missing prerequisite labels in $locale', (
      tester,
    ) async {
      final raw = (await tester.runAsync(
        () => rootBundle.loadString('assets/translations/$locale.json'),
      ))!;
      final translations = Translations(
        jsonDecode(raw) as Map<String, dynamic>,
      );
      Localization.load(
        Locale(locale),
        translations: translations,
        fallbackTranslations: translations,
      );
      addTearDown(initTestLocalization);
      await pump(
        tester,
        initialRuleId: 'available',
        statuses: [
          RuleStatus(
            rule: _rule('available', 'Available'),
            availability: RuleAvailability.unlocked,
            missingLists: const [],
            enoughWords: true,
            correct: 0,
          ),
          RuleStatus(
            rule: _rule('locked', 'Locked'),
            availability: RuleAvailability.locked,
            missingLists: const ['starter-food', 'starter-daily-life'],
            prereqNames: const {'starter-food': 'Cuisine personnelle'},
            enoughWords: false,
            correct: 0,
          ),
        ],
      );
      await tapKey(tester, WidgetKeys.startSource);
      expect(find.textContaining('Cuisine personnelle'), findsOneWidget);
      expect(
        find.textContaining('seed.list.starter-daily-life.name'.tr()),
        findsOneWidget,
      );
      expect(find.textContaining('starter-daily-life'), findsNothing);
      expect(tester.takeException(), isNull);
      await unmountScreen(tester);
    });
  }

  testWidgets(
    'French lesson keeps its exact rule and Korean base through setup',
    (tester) async {
      await pump(
        tester,
        initialRuleId: 'fr-articles-le-la',
        langA: 'ko',
        langB: 'fr',
      );
      await tapKey(tester, WidgetKeys.startQuizType('typing'));
      await tapKey(tester, WidgetKeys.startCount(10));
      await tapKey(tester, WidgetKeys.startSessionStart);
      expect(capturedArgs!.source, QuizSource.grammar);
      expect(capturedArgs!.ruleId, 'fr-articles-le-la');
      expect(capturedArgs!.langA, 'ko');
      expect(capturedArgs!.langB, 'fr');
    },
  );

  for (final theme in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('preview translation has readable contrast in ${theme.name}', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      useFallbackFontsForContrast();
      await pump(tester, themeMode: theme);
      await tapKey(tester, WidgetKeys.startSource);
      await tapKey(tester, WidgetKeys.startRuleSummary('regle-debloquee'));
      final label = find.descendant(
        of: byKey(WidgetKeys.lessonSummary),
        matching: find.text('Je suis étudiant'),
      );
      final contrast = await renderedTextContrast(tester, label);
      expect(contrast, inInclusiveRange(4.5, 21.0));
    });

    testWidgets('French -er setup keeps disabled voice guidance readable in '
        '${theme.name} and launches writing', (tester) async {
      SharedPreferences.setMockInitialValues({});
      useFallbackFontsForContrast();
      final raw = (await tester.runAsync(
        () => rootBundle.loadString('assets/seed/grammar/fr/rules.json'),
      ))!;
      final rules = (jsonDecode(raw) as Map<String, dynamic>)['rules'] as List;
      final rule = rules
          .map((json) => GrammarRule.fromJson(json as Map<String, dynamic>))
          .firstWhere((rule) => rule.id == 'fr-present-er');
      expect(rule.mechanics, isA<ConjugationMechanics>());
      await pump(
        tester,
        initialRuleId: rule.id,
        langA: 'ko',
        langB: 'fr',
        rule: rule,
        themeMode: theme,
      );
      for (final mode in ['voice', 'handsFree']) {
        final tile = byKey(WidgetKeys.startQuizType(mode));
        final note = find.descendant(
          of: tile,
          matching: find.text('grammar.written_only'.tr()),
        );
        expect(choice(tester, WidgetKeys.startQuizType(mode)), isNull);
        await tester.ensureVisible(note);
        await tester.pumpAndSettle();
        expect(
          await renderedTextContrast(tester, note),
          inInclusiveRange(4.5, 21.0),
        );
      }
      await tapKey(tester, WidgetKeys.startCount(10));
      await tapKey(tester, WidgetKeys.startQuizType('voice'));
      expect(startable(tester), isFalse);
      await tapKey(tester, WidgetKeys.startQuizType('typing'));
      await tapKey(tester, WidgetKeys.startSessionStart);
      expect(capturedArgs?.ruleId, rule.id);
      expect(capturedArgs?.mode, QuizMode.typing);
    });
  }

  testWidgets('French plural preview teaches in Korean and starts in writing', (
    tester,
  ) async {
    await pump(tester, langA: 'ko', langB: 'fr', rule: _frenchPlural);
    await tapKey(tester, WidgetKeys.startSource);
    await tapKey(tester, WidgetKeys.startRuleSummary('fr-plural-s'));

    expect(find.text('명사 뒤에 s를 붙여요.'), findsOneWidget);
    expect(find.text('사과 여러 개'), findsOneWidget);
    expect(find.text('les pommes'), findsOneWidget);
    expect(find.text('On ajoute un s au nom.'), findsNothing);
    expect(find.text('des pommes'), findsNothing);
    expect(find.text('Exemples'), findsOneWidget);
    await tester.tap(find.byTooltip('common.close'.tr()).last);
    await tester.pumpAndSettle();
    await tapKey(tester, WidgetKeys.startRule('fr-plural-s'));

    for (final mode in ['voice', 'handsFree']) {
      expect(choice(tester, WidgetKeys.startQuizType(mode)), isNull);
    }
    await tapKey(tester, WidgetKeys.startQuizType('typing'));
    await tapKey(tester, WidgetKeys.startCount(10));
    await tapKey(tester, WidgetKeys.startSessionStart);
    expect(capturedArgs?.ruleId, 'fr-plural-s');
    expect(capturedArgs?.mode, QuizMode.typing);
    expect(capturedArgs?.langA, 'ko');
    expect(capturedArgs?.langB, 'fr');
  });

  for (final locale in ['fr', 'en', 'ko']) {
    testWidgets(
      'the lesson configurator signals overflow and can launch in $locale',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          'settings_default_lang_a': 'ko',
          'settings_default_lang_b': 'fr',
        });
        final raw = (await tester.runAsync(
          () => rootBundle.loadString('assets/translations/$locale.json'),
        ))!;
        final translations = Translations(
          jsonDecode(raw) as Map<String, dynamic>,
        );
        Localization.load(
          Locale(locale),
          translations: translations,
          fallbackTranslations: translations,
        );
        addTearDown(initTestLocalization);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        const ruleId = 'fr-present-er';
        final asset = (await tester.runAsync(
          () => rootBundle.loadString('assets/seed/grammar/fr/rules.json'),
        ))!;
        final entries =
            (jsonDecode(asset) as Map<String, dynamic>)['rules'] as List;
        final rule = entries
            .map((entry) => GrammarRule.fromJson(entry as Map<String, dynamic>))
            .singleWhere((entry) => entry.id == ruleId);
        QuizArgs? directArgs;
        await pumpScreen(
          tester,
          screen: const GrammarLessonScreen(ruleId: ruleId),
          overrides: [
            myListsProvider.overrideWith((ref) => Stream.value([])),
            grammarRulesProvider.overrideWith(
              (ref, language) async => language == 'fr' ? [rule] : [],
            ),
            ruleStatusesProvider.overrideWith(
              (ref, language) async => [
                if (language == 'fr')
                  RuleStatus(
                    rule: rule,
                    availability: RuleAvailability.unlocked,
                    missingLists: const [],
                    enoughWords: true,
                    correct: 0,
                  ),
              ],
            ),
          ],
          routes: [
            GoRoute(
              path: '/start-session-grammar',
              builder: (_, state) => StartSessionScreen(
                initialRuleId: state.uri.queryParameters['rule'],
                initialLangA: state.uri.queryParameters['langA'],
                initialLangB: state.uri.queryParameters['langB'],
              ),
            ),
            GoRoute(
              path: '/quiz',
              builder: (_, state) {
                directArgs = state.extra as QuizArgs;
                return const Scaffold();
              },
            ),
          ],
        );
        tester.view.physicalSize = const Size(568, 320);
        tester.view.devicePixelRatio = 1;
        await tester.pumpAndSettle();
        // fr-present-er ships authored lesson pages: page to the last one.
        final practice = byKey(WidgetKeys.grammarLessonPractice);
        for (var i = 0; i < 12 && practice.evaluate().isEmpty; i++) {
          final next = byKey(WidgetKeys.grammarLessonNext);
          await tester.ensureVisible(next);
          await tester.pumpAndSettle();
          await tester.tap(next, warnIfMissed: false);
          await tester.pumpAndSettle();
        }
        await tapKey(tester, WidgetKeys.grammarLessonPractice);

        final setup = byKey(WidgetKeys.screenStartSession);
        final cue = find.descendant(
          of: setup,
          matching: find.text('v3.scroll_hint'.tr()),
        );
        expect(cue, findsOneWidget);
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
        final scrollable = find.descendant(
          of: setup,
          matching: find.byType(Scrollable),
        );
        final position = tester.state<ScrollableState>(scrollable).position;
        expect(position.pixels, 0);
        expect(position.maxScrollExtent, greaterThan(0));
        final quantity = byKey(WidgetKeys.startCount(10));
        expect(quantity.hitTestable(), findsNothing);
        final start = byKey(WidgetKeys.startSessionStart);
        expect(startable(tester), isFalse);

        Future<void> scrollTo(String key) async {
          final target = byKey(key).hitTestable();
          await tester.scrollUntilVisible(target, 72, scrollable: scrollable);
          await tester.pumpAndSettle();
          expect(target, findsOneWidget);
          await tester.tap(target);
          await tester.pumpAndSettle();
        }

        await scrollTo(WidgetKeys.startQuizType('typing'));
        await scrollTo(WidgetKeys.startCount(10));
        expect(start.hitTestable(), findsOneWidget);
        await tester.tap(start);
        await tester.pumpAndSettle();
        expect(directArgs?.ruleId, ruleId);
        expect(directArgs?.langA, 'ko');
        expect(directArgs?.langB, 'fr');
        expect(directArgs?.mode, QuizMode.typing);
        expect(directArgs?.cardLimit, 10);
        expect(tester.takeException(), isNull);
        await unmountScreen(tester);
      },
    );
  }

  testWidgets(
    'real French lesson preview and 100-card CTA fit at 320x568 with double text',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final raw = (await tester.runAsync(
        () => rootBundle.loadString('assets/seed/grammar/fr/rules.json'),
      ))!;
      final rules = (jsonDecode(raw) as Map<String, dynamic>)['rules'] as List;
      final rule = rules
          .map((json) => GrammarRule.fromJson(json as Map<String, dynamic>))
          .firstWhere((r) => r.id == 'fr-articles-le-la');
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pump(tester, langA: 'ko', langB: 'fr', rule: rule);
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      await tester.pumpAndSettle();
      final title = find.text('prepare.title'.tr());
      expect(
        find.ancestor(of: title, matching: find.byType(Scrollable)),
        findsOneWidget,
      );
      final titleRect = tester.getRect(title);
      final viewport = tester.getRect(find.byType(Scrollable).first);
      expect(titleRect.top, greaterThanOrEqualTo(viewport.top));
      expect(titleRect.bottom, lessThanOrEqualTo(viewport.bottom));
      Future<void> tapConfig(String key) async {
        final control = byKey(key);
        await tester.ensureVisible(control);
        await tester.pumpAndSettle();
        expect(control.hitTestable(), findsOneWidget);
        await tester.tap(control);
        await tester.pumpAndSettle();
      }

      await tapConfig(WidgetKeys.startSource);
      await tapConfig(WidgetKeys.startRuleSummary(rule.id));
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('common.close'.tr()).last);
      await tester.pumpAndSettle();
      await tapConfig(WidgetKeys.startRule(rule.id));
      expect(tester.takeException(), isNull);
      await tapConfig(WidgetKeys.startQuizType('typing'));
      await tapConfig(WidgetKeys.startCount(100));
      final start = byKey(WidgetKeys.startSessionStart);
      const cta = 'Commencer · 100 cartes';
      final label = find.descendant(of: start, matching: find.text(cta));
      expect(label, findsOneWidget);
      final paragraph = tester.renderObject<RenderParagraph>(label);
      final glyphs = paragraph.getBoxesForSelection(
        TextSelection(baseOffset: 0, extentOffset: cta.length),
      );
      final buttonBounds = tester.getRect(start);
      final labelOrigin = tester.getTopLeft(label);
      expect(glyphs.map((box) => box.top).toSet().length, greaterThan(1));
      expect(paragraph.didExceedMaxLines, isFalse);
      for (final box in glyphs) {
        final bounds = box.toRect().shift(labelOrigin);
        expect(bounds.left, greaterThanOrEqualTo(buttonBounds.left));
        expect(bounds.top, greaterThanOrEqualTo(buttonBounds.top));
        expect(bounds.right, lessThanOrEqualTo(buttonBounds.right));
        expect(bounds.bottom, lessThanOrEqualTo(buttonBounds.bottom));
      }
      expect(
        tester.getRect(find.byType(ScrollAffordance)).bottom,
        lessThanOrEqualTo(buttonBounds.top),
      );
      expect(buttonBounds.bottom, lessThanOrEqualTo(568));
      expect(start.hitTestable(), findsOneWidget);
      await tester.tap(start);
      await tester.pumpAndSettle();
      expect(capturedArgs?.source, QuizSource.grammar);
      expect(capturedArgs?.ruleId, rule.id);
      expect(capturedArgs?.cardLimit, 100);
      expect(tester.takeException(), isNull);
      await unmountScreen(tester);
    },
  );

  testWidgets('the CTA label shows the selected card count', (tester) async {
    await pump(tester, initialRuleId: 'regle-debloquee');
    await tapKey(tester, WidgetKeys.startQuizType('flashcard'));
    await tapKey(tester, WidgetKeys.startCount(100));

    final label = tester
        .widget<Text>(
          find.descendant(
            of: byKey(WidgetKeys.startSessionStart),
            matching: find.byType(Text),
          ),
        )
        .data;
    expect(label, contains('100'));
  });

  testWidgets('another lesson closes the spoken mode chosen before it', (
    tester,
  ) async {
    RuleStatus open(GrammarRule rule) => RuleStatus(
      rule: rule,
      availability: RuleAvailability.unlocked,
      missingLists: const [],
      enoughWords: true,
      correct: 0,
    );
    await pump(
      tester,
      initialRuleId: 'spoken',
      langA: 'ko',
      langB: 'fr',
      statuses: [open(_rule('spoken', 'À voix haute')), open(_frenchPlural)],
    );
    await tapKey(tester, WidgetKeys.startQuizType('voice'));
    await tapKey(tester, WidgetKeys.startCount(10));
    expect(startable(tester), isTrue);

    await tapKey(tester, WidgetKeys.startSource);
    await tapKey(tester, WidgetKeys.startRule('fr-plural-s'));
    expect(find.text('Le pluriel en -s'), findsOneWidget);
    expect(choice(tester, WidgetKeys.startQuizType('voice')), isNull);
    expect(startable(tester), isFalse);
    await tapKey(tester, WidgetKeys.startQuizType('flashcard'));
    expect(startable(tester), isTrue);
  });

  testWidgets('two quick taps start one session of the lesson', (tester) async {
    await pump(tester, initialRuleId: 'regle-debloquee');
    await tapKey(tester, WidgetKeys.startQuizType('typing'));
    await tapKey(tester, WidgetKeys.startCount(10));
    final start = byKey(WidgetKeys.startSessionStart);
    await tester.tap(start);
    await tester.tap(start);
    await tester.pumpAndSettle();
    // One way back leads to the setup, which can start again.
    GoRouter.of(tester.element(find.byType(Scaffold).last)).pop();
    await tester.pumpAndSettle();
    expect(byKey(WidgetKeys.screenStartSession), findsOneWidget);
    capturedArgs = null;
    await tapKey(tester, WidgetKeys.startSessionStart);
    expect(capturedArgs?.ruleId, 'regle-debloquee');
  });

  testWidgets('lessons that cannot be read say so and are read again', (
    tester,
  ) async {
    final error = find.text('v3.lessons_error'.tr());
    final retry = find.text('common.retry'.tr());
    for (final source in ['rules', 'progress']) {
      for (final fromSheet in [false, true]) {
        final reason = '$source, from the ${fromSheet ? 'sheet' : 'page'}';
        // The real statuses: a failed reading behind them keeps its error.
        var fail = true;
        await pumpScreen(
          tester,
          screen: const StartSessionScreen(initialRuleId: 'r'),
          overrides: [
            grammarRulesProvider.overrideWith((ref, lang) async {
              if (fail && source == 'rules') throw StateError('unreadable');
              return [_rule('r', 'La particule de thème')];
            }),
            grammarProgressProvider.overrideWith(
              (ref) => fail && source == 'progress'
                  ? Stream.error(StateError('unreadable'))
                  : Stream.value(const {}),
            ),
          ],
        );
        expect(error, findsOneWidget, reason: reason);
        // Nothing is said about a lesson that was not read.
        expect(find.text('grammar.written_only'.tr()), findsNothing);
        if (fromSheet) {
          await tapKey(tester, WidgetKeys.startSource);
          expect(error, findsNWidgets(2), reason: reason);
        }
        fail = false;
        await tester.tap(retry.last);
        await tester.pumpAndSettle();
        expect(error, findsNothing, reason: reason);
        if (fromSheet) {
          expect(byKey(WidgetKeys.startRule('r')), findsOneWidget);
          await tester.tap(find.byTooltip('common.close'.tr()).last);
          await tester.pumpAndSettle();
        }
        expect(find.text('La particule de thème'), findsOneWidget);
        await unmountScreen(tester);
      }
    }
  });
}
