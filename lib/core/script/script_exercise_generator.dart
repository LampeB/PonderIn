import 'dart:math';

import '../../domain/entities/script_course.dart';
import 'hangul_syllables.dart';

enum ScriptExerciseKind {
  /// A letter or syllable is shown: pick its romanisation.
  readGlyph,

  /// A romanisation is shown: pick the letter or syllable.
  findGlyph,

  /// A romanisation is shown: build the syllable from letter chips.
  assemble,

  /// A word is shown: pick its romanisation (its meaning follows).
  readWord,
}

class ScriptExercise {
  const ScriptExercise({
    required this.kind,
    required this.item,
    required this.prompt,
    required this.choices,
    required this.answer,
  });

  final ScriptExerciseKind kind;
  final ScriptItem item;

  /// What the learner reads: a glyph, or a romanisation.
  final String prompt;

  /// The options (multiple choice) or the letter chips (assemble).
  final List<String> choices;

  /// The right option, or for [ScriptExerciseKind.assemble] the syllable.
  final String answer;

  bool get isAssemble => kind == ScriptExerciseKind.assemble;

  /// Whether [response] is right: an option, or the letters tapped in order.
  bool check(Object response) => switch (response) {
    final String option => option == answer,
    final List<String> letters => HangulSyllables.compose(letters) == answer,
    _ => false,
  };
}

/// Builds the fixed-size practice of one cluster. Distractors come from the
/// cluster and the clusters before it, so a learner never meets a letter the
/// course has not shown yet. [seed] makes a session reproducible.
abstract final class ScriptExerciseGenerator {
  static const choiceCount = 4;
  static const sessionLength = 12;

  static List<ScriptExercise> forCluster(
    ScriptCourse course,
    String clusterId, {
    int? seed,
  }) {
    final index = course.clusters.indexWhere((c) => c.id == clusterId);
    if (index < 0) return const [];
    final cluster = course.clusters[index];
    final known = course.clusters.take(index + 1);
    final letterPool = [for (final c in known) ...c.letters];
    final syllablePool = [for (final c in known) ...c.syllables];
    final wordPool = [for (final c in known) ...c.words];
    final random = Random(seed);

    // A distractor never maps to the prompt: ㄱ is « g » as an initial and
    // « k » as a final, so « g » cannot be a wrong reading of ㄱ, nor ㅋ a
    // wrong spelling of « k » once ㄱ reads « k ».
    List<String> options(
      ScriptItem item,
      Iterable<ScriptItem> pool, {
      required bool readGlyph,
    }) {
      String shown(ScriptItem i) => readGlyph ? i.glyph : i.romanization;
      String picked(ScriptItem i) => readGlyph ? i.romanization : i.glyph;
      final answer = picked(item);
      final forbidden = {
        for (final i in pool)
          if (shown(i) == shown(item)) picked(i),
      };
      final others =
          pool
              .map(picked)
              .where((o) => o != answer && !forbidden.contains(o))
              .toSet()
              .toList()
            ..shuffle(random);
      return [answer, ...others.take(choiceCount - 1)]..shuffle(random);
    }

    final exercises = <ScriptExercise>[];
    var flip = false;
    for (final (items, pool) in [
      (cluster.letters, letterPool),
      (cluster.syllables, syllablePool),
    ]) {
      for (final item in items) {
        flip = !flip;
        exercises.add(
          flip
              ? ScriptExercise(
                  kind: ScriptExerciseKind.readGlyph,
                  item: item,
                  prompt: item.glyph,
                  choices: options(item, pool, readGlyph: true),
                  answer: item.romanization,
                )
              : ScriptExercise(
                  kind: ScriptExerciseKind.findGlyph,
                  item: item,
                  prompt: item.romanization,
                  choices: options(item, pool, readGlyph: false),
                  answer: item.glyph,
                ),
        );
      }
    }
    for (final item in cluster.syllables) {
      if (!HangulSyllables.isSyllable(item.glyph)) continue;
      final letters = HangulSyllables.letters(item.glyph);
      final spare = {
        for (final l in letterPool)
          if (l.glyph.runes.length == 1) l.glyph,
      }.difference(letters.toSet()).toList()..shuffle(random);
      exercises.add(
        ScriptExercise(
          kind: ScriptExerciseKind.assemble,
          item: item,
          prompt: item.romanization,
          choices: [...letters, ...spare.take(2)]..shuffle(random),
          answer: item.glyph,
        ),
      );
    }
    for (final item in cluster.words) {
      exercises.add(
        ScriptExercise(
          kind: ScriptExerciseKind.readWord,
          item: item,
          prompt: item.glyph,
          choices: options(item, wordPool, readGlyph: true),
          answer: item.romanization,
        ),
      );
    }
    final valid =
        exercises.where((e) => e.isAssemble || e.choices.length >= 2).toList()
          ..shuffle(random);
    // Every format the cluster offers appears at least once, so a session
    // never drops the assembling or the words with their meaning.
    final session = <ScriptExercise>[];
    for (final kind in ScriptExerciseKind.values) {
      final first = valid.where((e) => e.kind == kind).firstOrNull;
      if (first != null) session.add(first);
    }
    for (final e in valid) {
      if (session.length >= sessionLength) break;
      if (!session.contains(e)) session.add(e);
    }
    return session.take(sessionLength).toList()..shuffle(random);
  }
}
