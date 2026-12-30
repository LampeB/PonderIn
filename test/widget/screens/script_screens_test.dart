import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ponderin/core/script/hangul_syllables.dart';
import 'package:ponderin/core/script/script_exercise_generator.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/domain/entities/script_course.dart';
import 'package:ponderin/presentation/providers/audio/audio_provider.dart';
import 'package:ponderin/presentation/providers/grammar/grammar_provider.dart';
import 'package:ponderin/presentation/providers/script/script_provider.dart';
import 'package:ponderin/presentation/screens/grammar/path_screen.dart';
import 'package:ponderin/presentation/screens/script/script_practice_screen.dart';

import '../../helpers/pump_screen.dart';

ScriptItem _i(String g, String rr, [Map<String, String> m = const {}]) =>
    ScriptItem(glyph: g, romanization: rr, meanings: m);

final _course = ScriptCourse(
  lang: 'ko',
  clusters: [
    ScriptCluster(
      id: 'vowels',
      titles: const {'fr': 'Voyelles', 'en': 'Vowels'},
      intros: const {'fr': 'Dix voyelles.', 'en': 'Ten vowels.'},
      letters: [_i('ㅏ', 'a'), _i('ㅓ', 'eo'), _i('ㅗ', 'o'), _i('ㅜ', 'u')],
      syllables: [_i('아', 'a'), _i('어', 'eo'), _i('오', 'o'), _i('우', 'u')],
      words: [
        _i('오이', 'oi', const {'fr': 'concombre', 'en': 'cucumber'}),
        _i('우유', 'uyu', const {'fr': 'lait', 'en': 'milk'}),
      ],
    ),
  ],
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final overrides = [
    scriptCourseProvider.overrideWith((_, _) async => _course),
    // The Path without its lessons: the first group is open.
    ruleStatusesProvider.overrideWith((_, _) async => const []),
  ];

  testWidgets('a group shows its letters, and so does the hangul table', (
    tester,
  ) async {
    await pumpScreen(tester, screen: const PathScreen(), overrides: overrides);
    expect(find.byKey(const ValueKey('script.cluster.vowels')), findsOneWidget);
    for (final opener in [
      WidgetKeys.scriptLetters('vowels'),
      WidgetKeys.pathHangulTable,
    ]) {
      expect(find.text('ㅓ'), findsNothing);
      await tester.tap(find.byKey(ValueKey(opener)));
      await tester.pumpAndSettle();
      expect(find.text('ㅓ'), findsOneWidget);
      expect(find.text('eo'), findsOneWidget);
      await tester.tap(find.byTooltip('common.close'.tr()));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('a practice answered right ends with a full score, kept', (
    tester,
  ) async {
    const seed = 11;
    final exercises = ScriptExerciseGenerator.forCluster(
      _course,
      'vowels',
      seed: seed,
    );
    await pumpScreen(
      tester,
      screen: const PathScreen(),
      overrides: overrides,
      routes: [
        GoRoute(
          path: '/script/:lang/:clusterId',
          builder: (_, state) => ScriptPracticeScreen(
            lang: state.pathParameters['lang']!,
            clusterId: state.pathParameters['clusterId']!,
            seed: seed,
          ),
        ),
      ],
    );
    await tester.tap(find.byKey(ValueKey(WidgetKeys.scriptPractice('vowels'))));
    await tester.pumpAndSettle();

    for (final e in exercises) {
      if (e.isAssemble) {
        final used = <int>{};
        for (final letter in HangulSyllables.letters(e.answer)) {
          final i = [
            for (final (i, c) in e.choices.indexed)
              if (c == letter && !used.contains(i)) i,
          ].first;
          used.add(i);
          await tester.tap(find.byKey(ValueKey(WidgetKeys.scriptChip(i))));
          await tester.pump();
        }
        await tester.tap(find.byKey(const ValueKey(WidgetKeys.scriptCheck)));
      } else {
        final i = e.choices.indexOf(e.answer);
        await tester.ensureVisible(
          find.byKey(ValueKey(WidgetKeys.scriptChoice(i))),
        );
        await tester.tap(find.byKey(ValueKey(WidgetKeys.scriptChoice(i))));
      }
      await tester.pump();
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey(WidgetKeys.scriptVerdict)))
            .data,
        startsWith('script.correct'.tr()),
        reason: '${e.kind} ${e.prompt}',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey(WidgetKeys.scriptNext)),
      );
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.scriptNext)));
      await tester.pumpAndSettle();
    }

    expect(find.byKey(const ValueKey(WidgetKeys.scriptResult)), findsOneWidget);
    expect(
      (await SharedPreferences.getInstance()).getInt('script.best.ko.vowels'),
      100,
    );
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.scriptDone)));
    await tester.pumpAndSettle();
    expect(
      find.text('script.best'.tr(namedArgs: {'score': '100'})),
      findsOneWidget,
    );
  });

  testWidgets('a wrong pick shows the answer and a word its meaning', (
    tester,
  ) async {
    // A seed whose session opens on a multiple choice.
    final seed = [for (var i = 0; i < 50; i++) i].firstWhere(
      (i) => !ScriptExerciseGenerator.forCluster(
        _course,
        'vowels',
        seed: i,
      ).first.isAssemble,
    );
    final exercises = ScriptExerciseGenerator.forCluster(
      _course,
      'vowels',
      seed: seed,
    );
    await pumpScreen(
      tester,
      screen: ScriptPracticeScreen(lang: 'ko', clusterId: 'vowels', seed: seed),
      overrides: overrides,
    );
    final e = exercises.first;
    final wrong = e.choices.indexWhere((c) => c != e.answer);
    await tester.tap(find.byKey(ValueKey(WidgetKeys.scriptChoice(wrong))));
    await tester.pump();
    final verdict = tester.widget<Text>(
      find.byKey(const ValueKey(WidgetKeys.scriptVerdict)),
    );
    expect(
      verdict.data,
      startsWith('script.wrong'.tr(namedArgs: {'answer': e.answer})),
    );
  });

  // HAN-02: Level 0 works without audio: no sound service is even created
  // and no exercise offers to listen.
  testWidgets('a practice needs no audio: no sound service, nothing to play', (
    tester,
  ) async {
    // A seed whose session opens on a multiple choice.
    final seed = [for (var i = 0; i < 50; i++) i].firstWhere(
      (i) => !ScriptExerciseGenerator.forCluster(
        _course,
        'vowels',
        seed: i,
      ).first.isAssemble,
    );
    final first = ScriptExerciseGenerator.forCluster(
      _course,
      'vowels',
      seed: seed,
    ).first;
    await pumpScreen(
      tester,
      screen: ScriptPracticeScreen(lang: 'ko', clusterId: 'vowels', seed: seed),
      overrides: overrides,
    );
    final providers = ProviderScope.containerOf(
      tester.element(find.byType(ScriptPracticeScreen)),
    );
    expect(find.byIcon(Icons.volume_up_rounded), findsNothing);
    expect(find.byIcon(Icons.volume_up), findsNothing);
    final right = first.choices.indexOf(first.answer);
    await tester.tap(find.byKey(ValueKey(WidgetKeys.scriptChoice(right))));
    await tester.pump();
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey(WidgetKeys.scriptVerdict)))
          .data,
      startsWith('script.correct'.tr()),
    );
    expect(providers.exists(audioPlayerServiceProvider), isFalse);
    expect(providers.exists(audioDirectorProvider), isFalse);
  });

  testWidgets('a rebuild mid-session keeps the drawn exercises', (
    tester,
  ) async {
    // The second load returns other items: a session redrawn on rebuild
    // would show a prompt from them.
    final other = ScriptCourse(
      lang: 'ko',
      clusters: [
        ScriptCluster(
          id: 'vowels',
          titles: const {'en': 'Vowels'},
          intros: const {},
          letters: [_i('ㅣ', 'i'), _i('ㅡ', 'eu'), _i('ㅑ', 'ya'), _i('ㅕ', 'yeo')],
          syllables: [
            _i('이', 'i'),
            _i('으', 'eu'),
            _i('야', 'ya'),
            _i('여', 'yeo'),
          ],
          words: [_i('여우', 'yeou'), _i('이유', 'iyu')],
        ),
      ],
    );
    var loads = 0;
    await pumpScreen(
      tester,
      screen: const ScriptPracticeScreen(lang: 'ko', clusterId: 'vowels'),
      overrides: [
        scriptCourseProvider.overrideWith(
          (_, _) async => loads++ == 0 ? _course : other,
        ),
      ],
    );
    final screen = find.byType(ScriptPracticeScreen);
    String prompt() => tester
        .widgetList<Text>(
          find.descendant(of: screen, matching: find.byType(Text)),
        )
        .map((t) => t.data)
        .whereType<String>()
        .join('|');
    final before = prompt();
    ProviderScope.containerOf(
      tester.element(screen),
    ).invalidate(scriptCourseProvider('ko'));
    await tester.pumpAndSettle();
    expect(loads, 2);
    expect(prompt(), before);
  });
}
