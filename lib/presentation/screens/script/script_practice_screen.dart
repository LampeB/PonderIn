import 'dart:math';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/languages.dart' show uiLocaleCode;
import '../../../core/script/script_exercise_generator.dart';
import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/widget_keys.dart';
import '../../design/v3/v3_tokens.dart' show V3Radii;
import '../../providers/script/script_provider.dart';
import '../../widgets/pond_card.dart';
import '../../widgets/pond_water.dart';
import '../../widgets/scroll_affordance.dart';

/// Practice of one Niveau 0 cluster, without audio: multiple choice between
/// romanisation and hangul in both directions, syllables built from letter
/// chips and words to read. The best score is kept per cluster.
class ScriptPracticeScreen extends ConsumerStatefulWidget {
  const ScriptPracticeScreen({
    super.key,
    required this.lang,
    required this.clusterId,
    this.seed,
  });

  final String lang;
  final String clusterId;

  /// Fixes the order of the exercises (tests).
  final int? seed;

  @override
  ConsumerState<ScriptPracticeScreen> createState() =>
      _ScriptPracticeScreenState();
}

class _ScriptPracticeScreenState extends ConsumerState<ScriptPracticeScreen> {
  // A session is drawn once: a rebuild (locale, provider refresh) must not
  // swap the exercises under the learner's current index and score.
  List<ScriptExercise>? _exercises;
  late int _seed = widget.seed ?? Random().nextInt(1 << 31);

  String get lang => widget.lang;
  String get clusterId => widget.clusterId;

  @override
  void didUpdateWidget(ScriptPracticeScreen old) {
    super.didUpdateWidget(old);
    if (old.lang != lang ||
        old.clusterId != clusterId ||
        old.seed != widget.seed) {
      _exercises = null;
      _seed = widget.seed ?? Random().nextInt(1 << 31);
    }
  }

  @override
  Widget build(BuildContext context) {
    final course = ref.watch(scriptCourseProvider(lang));
    final loaded = course.valueOrNull;
    final exercises = loaded == null
        ? null
        : _exercises ??= ScriptExerciseGenerator.forCluster(
            loaded,
            clusterId,
            seed: _seed,
          );
    return PondWater(
      child: Scaffold(
        key: const ValueKey(WidgetKeys.screenScriptPractice),
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: exercises == null || exercises.isEmpty
              ? ScrollAffordance(
                  hint: 'v3.scroll_hint'.tr(),
                  padding: _padding,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _CloseButton(onPressed: () => _leave(context)),
                      PondReading(
                        loading: course.isLoading,
                        message: course.isLoading
                            ? 'v3.lessons_loading'.tr()
                            : 'common.error'.tr(),
                        onWater: true,
                        onRetry: () =>
                            ref.invalidate(scriptCourseProvider(lang)),
                      ),
                    ],
                  ),
                )
              : _Practice(
                  key: ValueKey('$lang/$clusterId/$_seed'),
                  title: loaded!
                      .cluster(clusterId)!
                      .title(uiLocaleCode(context)),
                  exercises: exercises,
                  onFinished: (score) => ref
                      .read(scriptBestScoresProvider(lang).notifier)
                      .record(clusterId, score),
                  onLeave: () => _leave(context),
                ),
        ),
      ),
    );
  }

  void _leave(BuildContext context) =>
      context.canPop() ? context.pop() : context.go('/path');
}

const _padding = EdgeInsets.fromLTRB(16, 8, 16, 24);

class _CloseButton extends StatelessWidget {
  const _CloseButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'common.back'.tr(),
    color: PondPalette.of(context).onWater,
    icon: const Icon(Icons.close_rounded),
    onPressed: onPressed,
  );
}

class _Practice extends StatefulWidget {
  const _Practice({
    super.key,
    required this.title,
    required this.exercises,
    required this.onFinished,
    required this.onLeave,
  });

  final String title;
  final List<ScriptExercise> exercises;
  final ValueChanged<int> onFinished;
  final VoidCallback onLeave;

  @override
  State<_Practice> createState() => _PracticeState();
}

class _PracticeState extends State<_Practice> {
  var _index = 0;
  var _correct = 0;
  bool? _verdict;
  String? _picked;
  final _built = <int>[];

  ScriptExercise get _exercise => widget.exercises[_index];
  bool get _finished => _index >= widget.exercises.length;

  void _answer(Object response) {
    final right = _exercise.check(response);
    setState(() {
      _verdict = right;
      if (right) _correct++;
    });
  }

  void _next() {
    setState(() {
      _index++;
      _verdict = null;
      _picked = null;
      _built.clear();
    });
    if (_finished) {
      widget.onFinished((_correct * 100 / widget.exercises.length).round());
    }
  }

  @override
  Widget build(BuildContext context) {
    final onWater = PondPalette.of(context).onWater;
    final total = widget.exercises.length;
    return ScrollAffordance(
      // Each exercise starts at the top.
      key: ValueKey(_index),
      hint: 'v3.scroll_hint'.tr(),
      padding: _padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _CloseButton(onPressed: widget.onLeave),
              if (!_finished)
                Expanded(
                  child: Text(
                    '${_index + 1} / $total',
                    textAlign: TextAlign.end,
                    style: PondText.body.copyWith(color: onWater),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          ExcludeSemantics(
            child: LinearProgressIndicator(
              value: _index / total,
              minHeight: 8,
              borderRadius: BorderRadius.circular(4),
              color: PondPalette.of(context).known,
              backgroundColor: onWater.withValues(alpha: .25),
            ),
          ),
          const SizedBox(height: 16),
          if (_finished) _result() else ..._question(),
        ],
      ),
    );
  }

  List<Widget> _question() {
    final e = _exercise;
    final glyph =
        e.kind == ScriptExerciseKind.readGlyph ||
        e.kind == ScriptExerciseKind.readWord;
    return [
      PondCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.title,
              textAlign: TextAlign.center,
              style: PondText.caption.copyWith(color: PondPalette.action),
            ),
            const SizedBox(height: 8),
            // A whole word stays on one line.
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                e.prompt,
                style: (glyph ? PondText.koreanLetter : PondText.display)
                    .copyWith(color: PondPalette.ink),
              ),
            ),
            if (e.isAssemble) ...[
              const SizedBox(height: 8),
              Container(
                constraints: const BoxConstraints(minHeight: 64),
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: PondPalette.innerPaper,
                  borderRadius: BorderRadius.all(V3Radii.block),
                ),
                child: Text(
                  [for (final i in _built) e.choices[i]].join(' + '),
                  textAlign: TextAlign.center,
                  style: PondText.koreanHeadline.copyWith(
                    color: PondPalette.ink,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            _promptOrVerdict(e),
          ],
        ),
      ),
      const SizedBox(height: 16),
      if (e.isAssemble) _chips(e) else _choices(e),
      const SizedBox(height: 16),
      if (_verdict != null)
        PondMainButton(
          key: const ValueKey(WidgetKeys.scriptNext),
          label: 'script.next'.tr(),
          onPressed: _next,
        )
      else if (e.isAssemble) ...[
        PondMainButton(
          key: const ValueKey(WidgetKeys.scriptCheck),
          label: 'script.check'.tr(),
          onPressed: _built.isEmpty
              ? null
              : () => _answer([for (final i in _built) e.choices[i]]),
        ),
        if (_built.isNotEmpty)
          Center(
            child: PondLink(
              key: const ValueKey(WidgetKeys.scriptClear),
              label: 'script.clear'.tr(),
              onWater: true,
              onPressed: () => setState(_built.clear),
            ),
          ),
      ] else
        PondMainButton(label: 'path.choose'.tr()),
    ];
  }

  /// The question, then in its place the verdict in words.
  Widget _promptOrVerdict(ScriptExercise e) {
    final verdict = _verdict;
    if (verdict == null) {
      return Text(
        switch (e.kind) {
          ScriptExerciseKind.readGlyph => 'script.prompt_read',
          ScriptExerciseKind.findGlyph => 'script.prompt_find',
          ScriptExerciseKind.assemble => 'script.prompt_assemble',
          ScriptExerciseKind.readWord => 'script.prompt_word',
        }.tr(),
        textAlign: TextAlign.center,
        style: PondText.body.copyWith(color: PondPalette.inkSecondary),
      );
    }
    final meaning = e.kind == ScriptExerciseKind.readWord
        ? e.item.meaning(uiLocaleCode(context))
        : null;
    return Semantics(
      liveRegion: true,
      child: Text(
        [
          verdict
              ? 'script.correct'.tr()
              : 'script.wrong'.tr(namedArgs: {'answer': e.answer}),
          if (meaning != null)
            'script.meaning'.tr(namedArgs: {'meaning': meaning}),
        ].join('\n'),
        key: const ValueKey(WidgetKeys.scriptVerdict),
        textAlign: TextAlign.center,
        style: PondText.button.copyWith(
          color: verdict
              ? PondPalette.knownOnPaper
              : PondPalette.toStudyOnPaper,
        ),
      ),
    );
  }

  /// Two answers a row.
  Widget _choices(ScriptExercise e) {
    Widget answer(int i) {
      final choice = e.choices[i];
      return Expanded(
        child: _Answer(
          key: ValueKey(WidgetKeys.scriptChoice(i)),
          text: choice,
          korean: e.kind == ScriptExerciseKind.findGlyph,
          right: _verdict == null
              ? null
              : choice == e.answer
              ? true
              : choice == _picked
              ? false
              : null,
          onPressed: _verdict != null
              ? null
              : () {
                  _picked = choice;
                  _answer(choice);
                },
        ),
      );
    }

    return Column(
      children: [
        for (var i = 0; i < e.choices.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 12),
          Row(
            children: [
              answer(i),
              const SizedBox(width: 12),
              if (i + 1 < e.choices.length)
                answer(i + 1)
              else
                const Expanded(child: SizedBox()),
            ],
          ),
        ],
      ],
    );
  }

  Widget _chips(ScriptExercise e) => Wrap(
    alignment: WrapAlignment.center,
    spacing: 12,
    runSpacing: 12,
    children: [
      for (final (i, letter) in e.choices.indexed)
        _Answer(
          key: ValueKey(WidgetKeys.scriptChip(i)),
          text: letter,
          korean: true,
          onPressed: _verdict != null || _built.contains(i)
              ? null
              : () => setState(() => _built.add(i)),
        ),
    ],
  );

  Widget _result() {
    final total = widget.exercises.length;
    final score = (_correct * 100 / total).round();
    final passed = score >= scriptPassScore;
    return PondCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(
            passed ? Icons.check_rounded : Icons.refresh_rounded,
            size: 48,
            color: passed
                ? PondPalette.knownOnPaper
                : PondPalette.toStudyOnPaper,
          ),
          const SizedBox(height: 8),
          Text(
            'script.result'.tr(
              namedArgs: {'correct': '$_correct', 'total': '$total'},
            ),
            key: const ValueKey(WidgetKeys.scriptResult),
            textAlign: TextAlign.center,
            style: PondText.headline.copyWith(color: PondPalette.ink),
          ),
          const SizedBox(height: 8),
          Text(
            passed
                ? 'script.result_pass'.tr()
                : 'script.result_retry'.tr(
                    namedArgs: {'score': '$scriptPassScore'},
                  ),
            textAlign: TextAlign.center,
            style: PondText.body.copyWith(color: PondPalette.inkSecondary),
          ),
          const SizedBox(height: 16),
          PondMainButton(
            key: const ValueKey(WidgetKeys.scriptDone),
            label: 'script.done'.tr(),
            onPressed: widget.onLeave,
          ),
        ],
      ),
    );
  }
}

/// An answer or a letter to tap, on paper. Once answered, the [right] one and
/// the one picked by mistake carry a mark, not only a colour.
class _Answer extends StatelessWidget {
  const _Answer({
    super.key,
    required this.text,
    required this.korean,
    required this.onPressed,
    this.right,
  });

  final String text;
  final bool korean;
  final bool? right;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final right = this.right;
    final color = switch (right) {
      null => PondPalette.ink,
      true => PondPalette.knownOnPaper,
      false => PondPalette.toStudyOnPaper,
    };
    return PondTouch(
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: PondPalette.of(context).paper,
          foregroundColor: color,
          disabledForegroundColor: right == null
              ? PondPalette.inkSecondary
              : color,
          minimumSize: const Size(64, 64),
          padding: const EdgeInsets.all(8),
          side: BorderSide(
            color: right == null
                ? PondPalette.ink.withValues(alpha: .12)
                : color,
            width: right == null ? 1 : 2.5,
          ),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(V3Radii.block),
          ),
        ),
        // A long reading in a large text size stays in one piece.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (right != null) ...[
                Icon(right ? Icons.check_rounded : Icons.close_rounded),
                const SizedBox(width: 4),
              ],
              Text(
                text,
                style: korean ? PondText.koreanHeadline : PondText.title,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
