import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_kr/core/script/script_exercise_generator.dart';
import 'package:vocab_kr/domain/entities/script_course.dart';

ScriptItem _i(String g, String rr) => ScriptItem(glyph: g, romanization: rr);

final _course = ScriptCourse(
  lang: 'ko',
  clusters: [
    ScriptCluster(
      id: 'vowels',
      titles: const {'en': 'Vowels'},
      intros: const {},
      letters: [_i('ㅏ', 'a'), _i('ㅓ', 'eo'), _i('ㅗ', 'o'), _i('ㅜ', 'u')],
      syllables: [_i('아', 'a'), _i('어', 'eo'), _i('오', 'o'), _i('우', 'u')],
      words: [_i('오이', 'oi'), _i('우유', 'uyu')],
    ),
    ScriptCluster(
      id: 'consonants',
      titles: const {'en': 'Consonants'},
      intros: const {},
      letters: [_i('ㄱ', 'g'), _i('ㄴ', 'n')],
      syllables: [_i('가', 'ga'), _i('나', 'na')],
      words: const [],
    ),
  ],
);

void main() {
  test('every exercise has its answer among the options', () {
    final exercises = ScriptExerciseGenerator.forCluster(
      _course,
      'vowels',
      seed: 1,
    );
    expect(exercises, hasLength(ScriptExerciseGenerator.sessionLength));
    for (final e in exercises) {
      if (e.isAssemble) continue;
      expect(e.choices, contains(e.answer));
      expect(e.choices.toSet(), hasLength(e.choices.length));
      expect(e.check(e.answer), isTrue);
    }
  });

  test('a syllable is built from its letters, in writing order only', () {
    final assemble = ScriptExerciseGenerator.forCluster(
      _course,
      'consonants',
      seed: 3,
    ).firstWhere((e) => e.isAssemble && e.answer == '가');
    expect(assemble.prompt, 'ga');
    expect(assemble.choices, containsAll(['ㄱ', 'ㅏ']));
    expect(assemble.check(['ㄱ', 'ㅏ']), isTrue);
    expect(assemble.check(['ㅏ', 'ㄱ']), isFalse);
    expect(assemble.check(['ㄴ', 'ㅏ']), isFalse);
  });

  test('distractors never come from a later cluster', () {
    final later = {'ㄱ', 'ㄴ', 'g', 'n', '가', '나', 'ga', 'na'};
    for (final seed in [1, 2, 3, 4, 5]) {
      for (final e in ScriptExerciseGenerator.forCluster(
        _course,
        'vowels',
        seed: seed,
      )) {
        expect(e.choices.toSet().intersection(later), isEmpty);
      }
    }
  });

  test('the same seed gives the same session; an unknown cluster none', () {
    List<String> run(int seed) => [
      for (final e in ScriptExerciseGenerator.forCluster(
        _course,
        'vowels',
        seed: seed,
      ))
        '${e.kind.name}:${e.prompt}:${e.choices.join()}',
    ];
    expect(run(7), run(7));
    expect(ScriptExerciseGenerator.forCluster(_course, 'nope'), isEmpty);
  });

  test('every session holds each format the cluster offers', () {
    for (var seed = 0; seed < 100; seed++) {
      final kinds = ScriptExerciseGenerator.forCluster(
        _course,
        'vowels',
        seed: seed,
      ).map((e) => e.kind).toSet();
      expect(kinds, ScriptExerciseKind.values.toSet(), reason: 'seed $seed');
    }
  });

  test('in the real course, no distractor is another right answer', () {
    final course = ScriptCourse.fromJson(
      jsonDecode(File('assets/seed/script/ko.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    // Every reading of a glyph, and every glyph of a reading, across the
    // clusters taught so far (ㄱ reads g, then k as a final).
    for (final (index, cluster) in course.clusters.indexed) {
      final known = [
        for (final c in course.clusters.take(index + 1)) ...[
          ...c.letters,
          ...c.syllables,
          ...c.words,
        ],
      ];
      for (var seed = 0; seed < 20; seed++) {
        for (final e in ScriptExerciseGenerator.forCluster(
          course,
          cluster.id,
          seed: seed,
        )) {
          if (e.isAssemble) continue;
          final readsGlyph = e.kind != ScriptExerciseKind.findGlyph;
          final right = {
            for (final i in known)
              if ((readsGlyph ? i.glyph : i.romanization) == e.prompt)
                readsGlyph ? i.romanization : i.glyph,
          };
          expect(
            e.choices.where(right.contains),
            [e.answer],
            reason: '${cluster.id} ${e.kind.name} ${e.prompt}: ${e.choices}',
          );
          expect(e.choices, hasLength(ScriptExerciseGenerator.choiceCount));
        }
      }
    }
  });
}
