import 'dart:math';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/languages.dart' show uiLocaleCode;
import '../../../core/script/script_exercise_generator.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widget_keys.dart';
import '../../providers/script/script_provider.dart';
import '../../widgets/dotted_ground.dart';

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
    return Scaffold(
      key: const ValueKey(WidgetKeys.screenScriptPractice),
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'common.back'.tr(),
          icon: const Icon(Icons.close_rounded),
          onPressed: () => _leave(context),
        ),
        title: Text(
          course.valueOrNull
                  ?.cluster(clusterId)
                  ?.title(uiLocaleCode(context)) ??
              'script.title'.tr(),
        ),
      ),
      body: Stack(
        children: [
          const DottedGround(),
          course.when(
            loading: () => const Center(
              child: CircularProgressIndicator(
                color: AppColors.clay,
                strokeWidth: 2,
              ),
            ),
            error: (_, _) => Center(child: Text('common.error'.tr())),
            data: (course) {
              final exercises = _exercises ??= course == null
                  ? const <ScriptExercise>[]
                  : ScriptExerciseGenerator.forCluster(
                      course,
                      clusterId,
                      seed: _seed,
                    );
              if (exercises.isEmpty) {
                return Center(child: Text('common.error'.tr()));
              }
              return _Practice(
                key: ValueKey('$lang/$clusterId/$_seed'),
                exercises: exercises,
                onFinished: (score) => ref
                    .read(scriptBestScoresProvider(lang).notifier)
                    .record(clusterId, score),
                onDone: () => _leave(context),
              );
            },
          ),
        ],
      ),
    );
  }

  void _leave(BuildContext context) =>
      context.canPop() ? context.pop() : context.go('/script/$lang');
}

class _Practice extends StatefulWidget {
  const _Practice({
    super.key,
    required this.exercises,
    required this.onFinished,
    required this.onDone,
  });

  final List<ScriptExercise> exercises;
  final ValueChanged<int> onFinished;
  final VoidCallback onDone;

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
    if (_finished) return _result(context);
    final e = _exercise;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final glyphPrompt =
        e.kind == ScriptExerciseKind.readGlyph ||
        e.kind == ScriptExerciseKind.readWord;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        LinearProgressIndicator(
          value: _index / widget.exercises.length,
          color: AppColors.clay,
          backgroundColor: Theme.of(
            context,
          ).colorScheme.outline.withValues(alpha: 0.25),
        ),
        const SizedBox(height: 20),
        Text(
          switch (e.kind) {
            ScriptExerciseKind.readGlyph => 'script.prompt_read',
            ScriptExerciseKind.findGlyph => 'script.prompt_find',
            ScriptExerciseKind.assemble => 'script.prompt_assemble',
            ScriptExerciseKind.readWord => 'script.prompt_word',
          }.tr(),
          style: AppTextStyles.body.copyWith(color: muted),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        Center(
          child: Text(
            e.prompt,
            style: glyphPrompt
                ? AppTextStyles.kr(56, FontWeight.w600)
                : AppTextStyles.fig(36, FontWeight.w700),
          ),
        ),
        const SizedBox(height: 24),
        if (e.isAssemble) ..._assemble(context) else ..._choices(context),
        if (_verdict != null) ...[
          const SizedBox(height: 16),
          Text(
            [
              _verdict!
                  ? 'script.correct'.tr()
                  : 'script.wrong'.tr(namedArgs: {'answer': e.answer}),
              if (e.kind == ScriptExerciseKind.readWord &&
                  e.item.meaning(uiLocaleCode(context)) != null)
                'script.meaning'.tr(
                  namedArgs: {
                    'meaning': e.item.meaning(uiLocaleCode(context))!,
                  },
                ),
            ].join('\n'),
            key: const ValueKey(WidgetKeys.scriptVerdict),
            textAlign: TextAlign.center,
            style: AppTextStyles.fig(
              15,
              FontWeight.w600,
            ).copyWith(color: _verdict! ? AppColors.teal : AppColors.roseText),
          ),
          const SizedBox(height: 16),
          FilledButton(
            key: const ValueKey(WidgetKeys.scriptNext),
            onPressed: _next,
            child: Text('script.next'.tr()),
          ),
        ],
      ],
    );
  }

  List<Widget> _choices(BuildContext context) {
    final e = _exercise;
    final glyphChoices = e.kind == ScriptExerciseKind.findGlyph;
    return [
      for (final (i, choice) in e.choices.indexed) ...[
        OutlinedButton(
          key: ValueKey(WidgetKeys.scriptChoice(i)),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            foregroundColor: _verdict == null
                ? Theme.of(context).colorScheme.onSurface
                : choice == e.answer
                ? AppColors.teal
                : choice == _picked
                ? AppColors.roseText
                : null,
          ),
          onPressed: _verdict != null
              ? null
              : () {
                  _picked = choice;
                  _answer(choice);
                },
          child: Text(
            choice,
            style: glyphChoices
                ? AppTextStyles.kr(24, FontWeight.w600)
                : AppTextStyles.fig(18, FontWeight.w600),
          ),
        ),
        const SizedBox(height: 8),
      ],
    ];
  }

  List<Widget> _assemble(BuildContext context) {
    final e = _exercise;
    final built = [for (final i in _built) e.choices[i]].join(' + ');
    return [
      Container(
        height: 56,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.4),
          ),
        ),
        child: Text(built, style: AppTextStyles.kr(24, FontWeight.w600)),
      ),
      const SizedBox(height: 16),
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final (i, letter) in e.choices.indexed)
            OutlinedButton(
              key: ValueKey(WidgetKeys.scriptChip(i)),
              style: OutlinedButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.onSurface,
              ),
              onPressed: _verdict != null || _built.contains(i)
                  ? null
                  : () => setState(() => _built.add(i)),
              child: Text(letter, style: AppTextStyles.kr(24, FontWeight.w600)),
            ),
        ],
      ),
      const SizedBox(height: 16),
      Row(
        children: [
          Expanded(
            child: OutlinedButton(
              key: const ValueKey(WidgetKeys.scriptClear),
              onPressed: _verdict != null || _built.isEmpty
                  ? null
                  : () => setState(_built.clear),
              child: Text('script.clear'.tr()),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton(
              key: const ValueKey(WidgetKeys.scriptCheck),
              onPressed: _verdict != null || _built.isEmpty
                  ? null
                  : () => _answer([for (final i in _built) e.choices[i]]),
              child: Text('script.check'.tr()),
            ),
          ),
        ],
      ),
    ];
  }

  Widget _result(BuildContext context) {
    final total = widget.exercises.length;
    final score = (_correct * 100 / total).round();
    final passed = score >= scriptPassScore;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              passed ? Icons.verified_rounded : Icons.refresh_rounded,
              size: 48,
              color: passed ? AppColors.teal : AppColors.clay,
            ),
            const SizedBox(height: 12),
            Text(
              'script.result'.tr(
                namedArgs: {'correct': '$_correct', 'total': '$total'},
              ),
              key: const ValueKey(WidgetKeys.scriptResult),
              style: AppTextStyles.fig(22, FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              passed
                  ? 'script.result_pass'.tr()
                  : 'script.result_retry'.tr(
                      namedArgs: {'score': '$scriptPassScore'},
                    ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            FilledButton(
              key: const ValueKey(WidgetKeys.scriptDone),
              onPressed: widget.onDone,
              child: Text('script.done'.tr()),
            ),
          ],
        ),
      ),
    );
  }
}
