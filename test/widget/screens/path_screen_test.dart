import 'dart:convert';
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
import 'package:ponderin/core/theme/pond_palette.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/domain/entities/grammar_rule.dart';
import 'package:ponderin/data/seed/seed_catalog.dart';
import 'package:ponderin/domain/entities/script_course.dart';
import 'package:ponderin/presentation/providers/grammar/grammar_provider.dart';
import 'package:ponderin/presentation/providers/script/script_provider.dart';
import 'package:ponderin/presentation/providers/settings/default_pair_provider.dart';
import 'package:ponderin/presentation/screens/grammar/path_screen.dart';
import 'package:ponderin/presentation/screens/grammar/grammar_lesson_screen.dart';
import '../../helpers/pump_screen.dart';

/// The Path: a lily pad per lesson, with the card of one of them open beside it.
/// A closed lesson shows HOW to open it (overall + per-prerequisite-list bars),
/// an open one its button, a learnt one its tick.

GrammarRule _rule(String id, String title, {List<String> prereqs = const []}) =>
    GrammarRule(
      id: id,
      titles: {'fr': title},
      descriptions: const {'fr': ''},
      explanations: const {'fr': 'Une explication.'},
      workedExamples: const [
        WorkedExample(
          target: '저는 학생이에요',
          translations: {'fr': 'Je suis étudiant'},
        ),
      ],
      prerequisiteLists: prereqs,
      appliesToCategories: const ['nom'],
      minKnownWords: const {'nom': 5},
      mechanics: const ParticleMechanics(
        variants: [
          ParticleVariant(key: 'default', afterConsonant: '은', afterVowel: '는'),
        ],
      ),
      testVectors: const [],
    );

class _Pair extends DefaultPairNotifier {
  _Pair(this.pair);
  final (String, String) pair;

  @override
  (String, String) build() => pair;
}

void main() {
  late ScriptCourse course;
  setUpAll(() async {
    await initTestLocalization();
    course = ScriptCourse.fromJson(
      jsonDecode(await rootBundle.loadString('assets/seed/script/ko.json'))
          as Map<String, dynamic>,
    );
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  String? navigatedTo;

  Future<void> pump(WidgetTester tester, List<RuleStatus> statuses) async {
    navigatedTo = null;
    final catalog = (await tester.runAsync(
      () => SeedCatalog.load(rootBundle),
    ))!;
    await pumpScreen(
      tester,
      screen: const PathScreen(),
      overrides: [
        ruleStatusesProvider.overrideWith((ref, lang) async => statuses),
        scriptCourseProvider.overrideWith((ref, lang) async => course),
        grammarPrerequisiteNameKeysProvider.overrideWith(
          (ref) async => {
            for (final list in catalog.lists) list.id: list.nameKey,
          },
        ),
        grammarRulesProvider.overrideWith(
          (ref, lang) async => statuses.map((s) => s.rule).toList(),
        ),
      ],
      routes: [
        GoRoute(
          path: '/script/:lang/:group',
          builder: (_, state) {
            navigatedTo = state.uri.toString();
            return const SizedBox();
          },
        ),
        GoRoute(
          path: '/grammar/:ruleId',
          builder: (_, state) {
            navigatedTo = state.uri.toString();
            return GrammarLessonScreen(ruleId: state.pathParameters['ruleId']!);
          },
        ),
      ],
    );
  }

  testWidgets('the Path has no Back at the root of its tab', (tester) async {
    await pump(tester, []);
    expect(find.byKey(const ValueKey(WidgetKeys.screenPath)), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back_ios_new_rounded), findsNothing);
  });

  /// A lesson that needs nothing, in a given state.
  RuleStatus lesson(
    String id, {
    RuleAvailability availability = RuleAvailability.unlocked,
    int correct = 0,
  }) => RuleStatus(
    rule: _rule(id, 'Titre $id'),
    availability: availability,
    missingLists: const [],
    enoughWords: true,
    correct: correct,
  );
  Finder pad(String id) => find.byKey(ValueKey(WidgetKeys.pathPad(id)));
  Finder card(String id) =>
      find.byKey(ValueKey(WidgetKeys.grammarRuleCard(id)));
  final inView = find.byKey(const ValueKey(WidgetKeys.screenPath));

  testWidgets('the Path opens on the first lesson not learnt, on screen, and '
      'touching another pad moves the card', (tester) async {
    await pump(tester, [
      for (var i = 1; i <= 9; i++)
        lesson(
          'l$i',
          availability: i < 8
              ? RuleAvailability.mastered
              : RuleAvailability.unlocked,
        ),
    ]);
    expect(card('l8'), findsOneWidget);
    expect(card('l1'), findsNothing);
    // Seven lessons and Level 0 are above it: the path has scrolled.
    final view = tester.getRect(inView);
    expect(view.contains(tester.getCenter(pad('l8'))), isTrue);
    expect(tester.getRect(card('l8')).bottom, lessThanOrEqualTo(view.bottom));

    await tester.ensureVisible(pad('l9'));
    await tester.tap(pad('l9'));
    await tester.pumpAndSettle();
    expect(card('l8'), findsNothing);
    expect(card('l9'), findsOneWidget);
    expect(tester.getRect(card('l9')).bottom, lessThanOrEqualTo(view.bottom));

    // Every lesson learnt: the last one.
    await tester.pumpWidget(const SizedBox());
    await pump(tester, [
      for (final id in ['a', 'b'])
        lesson(id, availability: RuleAvailability.mastered),
    ]);
    expect(card('b'), findsOneWidget);
  });

  testWidgets('the state of each lesson is told, never by colour alone', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, [
      lesson('learnt', availability: RuleAvailability.mastered),
      lesson('started', correct: 3),
      lesson('ready'),
      lesson('closed', availability: RuleAvailability.locked),
    ]);
    for (final (i, (id, state)) in [
      ('learnt', 'grammar.status_mastered'),
      ('started', 'path.started'),
      ('ready', 'grammar.status_unlocked'),
      ('closed', 'grammar.status_locked'),
    ].indexed) {
      expect(
        tester.getSemantics(pad(id)),
        isSemantics(
          label: 'Leçon ${i + 1} : Titre $id. ${state.tr()}',
          isButton: true,
          hasTapAction: true,
          isFocusable: true,
          isSelected: id == 'started',
        ),
      );
    }
    // Filled with a tick, filled, outlined, dashed.
    Finder drawn(String id) => find.descendant(
      of: pad(id),
      matching: find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter != null,
      ),
    );
    expect(
      find.descendant(
        of: pad('learnt'),
        matching: find.byIcon(Icons.check_rounded),
      ),
      findsOneWidget,
    );
    expect(drawn('learnt'), paints..path(color: PondPalette.leafLearnt));
    expect(drawn('started'), paints..path(color: PondPalette.leafCurrent));
    for (final id in ['ready', 'closed']) {
      expect(
        drawn(id),
        paints..path(
          color: PondPalette.light.onWater,
          style: PaintingStyle.stroke,
          strokeWidth: id == 'ready' ? 2.5 : 1.5,
        ),
      );
    }
    semantics.dispose();
  });

  testWidgets('Level 2 is closed: its test button only says it comes later', (
    tester,
  ) async {
    await pump(tester, [lesson('l1')]);
    final button = find.byKey(const ValueKey(WidgetKeys.pathTestLevel));
    expect(
      find.descendant(
        of: button,
        matching: find.text('Tester ce niveau (bientôt)'),
      ),
      findsOneWidget,
    );
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('path.test_level_soon'.tr()), findsOneWidget);
    expect(navigatedTo, isNull);
    await tester.tap(find.byTooltip('common.close'.tr()));
    await tester.pumpAndSettle();
    expect(card('l1'), findsOneWidget);
  });

  testWidgets('lessons that cannot be read say so and are read again', (
    tester,
  ) async {
    var reads = 0;
    await pumpScreen(
      tester,
      screen: const PathScreen(),
      overrides: [
        ruleStatusesProvider.overrideWith((ref, lang) async {
          if (reads++ == 0) throw StateError('storage');
          return [
            for (var i = 1; i < 8; i++)
              lesson('l$i', availability: RuleAvailability.mastered),
            lesson('l8'),
          ];
        }),
        scriptCourseProvider.overrideWith((ref, lang) async => course),
      ],
    );
    expect(find.text('v3.lessons_error'.tr()), findsOneWidget);
    // Level 0 does not depend on them.
    expect(pad('basic-vowels'), findsOneWidget);
    await tester.ensureVisible(find.text('common.retry'.tr()));
    await tester.tap(find.text('common.retry'.tr()));
    await tester.pumpAndSettle();
    // Then the Path goes to the current lesson.
    expect(
      tester.getRect(card('l8')).bottom,
      lessThanOrEqualTo(tester.getRect(inView).bottom),
    );
    await unmountScreen(tester);
  });

  for (final locale in ['fr', 'en', 'ko']) {
    testWidgets('missing prerequisite uses catalog labels in $locale', (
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
      await pump(tester, [
        RuleStatus(
          rule: _rule(
            'missing',
            'Articles',
            prereqs: ['starter-greetings', 'starter-food'],
          ),
          availability: RuleAvailability.locked,
          missingLists: const ['starter-greetings', 'starter-food'],
          enoughWords: false,
          correct: 0,
          // A resolved list name wins, even when stats have not arrived.
          prereqNames: const {'starter-food': 'Ma cuisine personnelle'},
        ),
      ]);
      expect(
        find.text('seed.list.starter-greetings.name'.tr()),
        findsOneWidget,
      );
      expect(find.text('Ma cuisine personnelle'), findsOneWidget);
      expect(find.text('starter-greetings'), findsNothing);
      expect(find.text('starter-food'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'a locked rule shows the unlock bar plus one bar per prerequisite '
    'list, and no start button',
    (tester) async {
      await pump(tester, [
        RuleStatus(
          rule: _rule(
            'r1',
            'La particule de thème',
            prereqs: ['Salutations', 'La nourriture'],
          ),
          availability: RuleAvailability.locked,
          missingLists: const ['La nourriture'],
          enoughWords: true,
          correct: 0,
          prereqProgress: const {'Salutations': 0.9, 'La nourriture': 0.45},
          prereqTotals: const {'Salutations': 20, 'La nourriture': 20},
          prereqNames: const {
            'Salutations': 'Salutations',
            'La nourriture': 'La nourriture',
          },
        ),
      ]);

      expect(
        find.byKey(ValueKey(WidgetKeys.grammarRuleCard('r1'))),
        findsOneWidget,
      );
      // Both prerequisite lists are named with their own progress bar.
      expect(find.text('Salutations'), findsOneWidget);
      expect(find.text('La nourriture'), findsOneWidget);
      // Equal-sized lists: (18 + 9) / (20 + 20) = 67.5%.
      expect(find.text('68%'), findsOneWidget);
      // GRAM-04/05: a locked rule offers no way into its lesson.
      expect(
        find.byKey(ValueKey(WidgetKeys.grammarRuleOpenLesson('r1'))),
        findsNothing,
      );
    },
  );

  testWidgets('an unlocked rule shows mastery progress and opens its lesson', (
    tester,
  ) async {
    await pump(tester, [
      RuleStatus(
        rule: _rule('r2', 'Le présent poli'),
        availability: RuleAvailability.unlocked,
        missingLists: const [],
        enoughWords: true,
        correct: 3,
      ),
    ]);

    await tester.tap(
      find.byKey(ValueKey(WidgetKeys.grammarRuleOpenLesson('r2'))),
    );
    await tester.pumpAndSettle();
    expect(navigatedTo, '/grammar/r2');
  });

  testWidgets('the Path to Korean offers the optional Level 0 first', (
    tester,
  ) async {
    await pump(tester, [lesson('r2')]);
    expect(find.text('script.entry_title'.tr()), findsOneWidget);
    expect(
      tester.getTopLeft(pad('basic-vowels')).dy,
      lessThan(tester.getTopLeft(pad('r2')).dy),
    );
    await tester.ensureVisible(pad('basic-vowels'));
    await tester.tap(pad('basic-vowels'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(ValueKey(WidgetKeys.scriptPractice('basic-vowels'))),
    );
    await tester.pumpAndSettle();
    expect(navigatedTo, '/script/ko/basic-vowels');
  });

  testWidgets(
    'a mastered rule keeps its reader, example popup and contextual Back',
    (tester) async {
      final raw = (await tester.runAsync(
        () => rootBundle.loadString('assets/seed/grammar/ko/rules.json'),
      ))!;
      final actual = GrammarRule.fromJson(
        ((jsonDecode(raw) as Map<String, dynamic>)['rules'] as List).first
            as Map<String, dynamic>,
      );
      await pump(tester, [
        RuleStatus(
          rule: actual,
          availability: RuleAvailability.mastered,
          missingLists: const [],
          enoughWords: true,
          correct: 10,
        ),
      ]);

      expect(find.byIcon(Icons.check_rounded), findsNWidgets(2));
      expect(
        find.byKey(ValueKey(WidgetKeys.grammarRuleOpenLesson(actual.id))),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(ValueKey(WidgetKeys.grammarRuleOpenLesson(actual.id))),
      );
      await tester.pumpAndSettle();
      expect(find.byType(GrammarLessonScreen), findsOneWidget);
      final example = find.text(actual.workedExamples.first.target);
      await tester.ensureVisible(example);
      await tester.tap(example);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      await tester.tap(find.byTooltip('common.close'.tr()));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      // The rule's authored lesson keeps its pager after the popup closes.
      expect(find.text('lesson.next'.tr()), findsOneWidget);
      await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
      await tester.pumpAndSettle();
      expect(find.byType(PathScreen), findsOneWidget);
      expect(find.byIcon(Icons.check_rounded), findsNWidgets(2));
    },
  );

  group('RuleStatus.unlockFraction (unlock math)', () {
    test('no prerequisites → already 1.0', () {
      final s = RuleStatus(
        rule: _rule('r', 't'),
        availability: RuleAvailability.unlocked,
        missingLists: const [],
        enoughWords: true,
        correct: 0,
      );
      expect(s.unlockFraction, 1.0);
    });

    test('uses the weighted fraction across prerequisite lists', () {
      final s = RuleStatus(
        rule: _rule('r', 't', prereqs: ['a', 'b']),
        availability: RuleAvailability.locked,
        missingLists: const ['b'],
        enoughWords: true,
        correct: 0,
        // (9 + 9) / (10 + 20) = 60%: list sizes influence the total.
        prereqProgress: const {'a': 0.9, 'b': 0.45},
        prereqTotals: const {'a': 10, 'b': 20},
      );
      expect(s.unlockFraction, closeTo(0.6, 0.001));
    });

    test('a list the user does not have yet counts as 0', () {
      final s = RuleStatus(
        rule: _rule('r', 't', prereqs: ['a', 'missing']),
        availability: RuleAvailability.locked,
        missingLists: const ['missing'],
        enoughWords: true,
        correct: 0,
        prereqProgress: const {'a': 0.9},
        prereqTotals: const {'a': 10},
      );
      expect(s.unlockFraction, 0);
    });
  });

  // GRAM-16: each V1 direction opens the lessons of the language it studies,
  // read from the shipped curriculum; a language without one says lessons
  // arrive soon.
  for (final (source, target) in [
    ('fr', 'ko'),
    ('en', 'ko'),
    ('ko', 'fr'),
    ('ko', 'en'),
    ('fr', 'en'),
    ('en', 'fr'),
    ('fr', 'ja'),
  ]) {
    testWidgets('the $source to $target Path shows the lessons of $target', (
      tester,
    ) async {
      // The shipped curriculum of the studied language.
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final rules = (await tester.runAsync(
        () => container.read(grammarRulesProvider(target).future),
      ))!;
      String? requested;
      await pumpScreen(
        tester,
        screen: const PathScreen(),
        overrides: [
          defaultPairProvider.overrideWith(() => _Pair((source, target))),
          ruleStatusesProvider.overrideWith((ref, lang) async {
            requested = lang;
            return [
              for (final rule in lang == target ? rules : const <GrammarRule>[])
                RuleStatus(
                  rule: rule,
                  availability: RuleAvailability.locked,
                  missingLists: rule.prerequisiteLists,
                  enoughWords: false,
                  correct: 0,
                ),
            ];
          }),
          grammarPrerequisiteNameKeysProvider.overrideWith(
            (ref) async => const {},
          ),
        ],
      );
      expect(requested, target);
      final soon = find.text('grammar.no_curriculum'.tr());
      if (target == 'ja') {
        expect(rules, isEmpty);
        expect(soon, findsOneWidget);
      } else {
        expect(rules, isNotEmpty);
        expect(soon, findsNothing);
        for (final rule in rules) {
          expect(pad(rule.id), findsOneWidget);
        }
        expect(
          find.byKey(ValueKey(WidgetKeys.grammarRuleCard(rules.first.id))),
          findsOneWidget,
        );
      }
    });
  }
}
