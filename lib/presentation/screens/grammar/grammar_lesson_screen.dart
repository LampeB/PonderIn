import 'dart:async' show unawaited;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/languages.dart' show uiLocaleCode;
import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/widget_keys.dart';
import '../../../domain/entities/grammar_rule.dart';
import '../../design/v3/v3_tokens.dart' show V3Radii;
import '../../providers/grammar/grammar_provider.dart';
import '../../providers/settings/default_pair_provider.dart';
import '../../widgets/hangul_text.dart';
import '../../widgets/pond_card.dart';
import '../../widgets/pond_water.dart';
import '../../widgets/scroll_affordance.dart';
import 'lesson_summary.dart';

/// The non-graded reading leg of a grammar rule, on the pond
/// (docs/design/charte-etang.md): one opaque sheet of paper per part, examples
/// that open on touch, and the summary of the lesson always at hand.
///
/// A rule without `lesson_pages` reads as one part, from its explanation and
/// its worked examples.
class GrammarLessonScreen extends ConsumerWidget {
  const GrammarLessonScreen({required this.ruleId, super.key});

  final String ruleId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pair = ref.watch(defaultPairProvider);
    final rules = ref.watch(grammarRulesProvider(pair.$2));
    final index =
        rules.valueOrNull?.indexWhere((rule) => rule.id == ruleId) ?? -1;
    return PondWater(
      child: Scaffold(
        key: const ValueKey(WidgetKeys.screenGrammarLesson),
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: index >= 0
              ? _LessonReader(
                  rule: rules.requireValue[index],
                  number: index + 1,
                  pair: pair,
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _Header(),
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          (rules.isLoading
                                  ? 'v3.lessons_loading'
                                  : 'lesson.not_found')
                              .tr(),
                          style: PondText.body.copyWith(
                            color: PondPalette.of(context).onWater,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// The way back, then the [part] being read and the way to the summary.
class _Header extends StatelessWidget {
  const _Header({this.part, this.onSummary});

  final String? part;
  final VoidCallback? onSummary;

  @override
  Widget build(BuildContext context) {
    final onWater = PondPalette.of(context).onWater;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        children: [
          if (context.canPop())
            IconButton(
              tooltip: 'common.back'.tr(),
              color: onWater,
              icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
              onPressed: () => context.pop(),
            )
          else
            const SizedBox.square(dimension: 48),
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(
                part ?? '',
                textAlign: TextAlign.center,
                style: PondText.body.copyWith(color: onWater),
              ),
            ),
          ),
          if (onSummary case final onSummary?)
            PondLink(
              key: const ValueKey(WidgetKeys.lessonSummaryOpen),
              label: 'lesson.summary'.tr(),
              onWater: true,
              onPressed: onSummary,
            ),
        ],
      ),
    );
  }
}

class _LessonReader extends StatefulWidget {
  const _LessonReader({
    required this.rule,
    required this.number,
    required this.pair,
  });

  final GrammarRule rule;

  /// Its place on the Path.
  final int number;
  final (String, String) pair;

  @override
  State<_LessonReader> createState() => _LessonReaderState();
}

class _LessonReaderState extends State<_LessonReader> {
  final _controller = PageController();
  var _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _goTo(int page) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.jumpToPage(page);
      return;
    }
    unawaited(
      _controller.animateToPage(
        page,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  void _practice() => context.push(
    Uri(
      path: '/start-session-grammar',
      queryParameters: {
        'rule': widget.rule.id,
        'langA': widget.pair.$1,
        'langB': widget.pair.$2,
      },
    ).toString(),
  );

  @override
  Widget build(BuildContext context) {
    final pages = _ReaderPage.fromRule(widget.rule, widget.pair.$1);
    final atLastPage = _index == pages.length - 1;
    final forward = PondMainButton(
      key: ValueKey(
        atLastPage
            ? WidgetKeys.grammarLessonPractice
            : WidgetKeys.grammarLessonNext,
      ),
      label: (atLastPage ? 'lesson.practice' : 'lesson.next').tr(),
      onPressed: atLastPage ? _practice : () => _goTo(_index + 1),
    );
    final back = _index == 0
        ? null
        : PondLink(
            key: const ValueKey(WidgetKeys.grammarLessonPrevious),
            label: 'lesson.previous'.tr(),
            onWater: true,
            onPressed: () => _goTo(_index - 1),
          );
    // Side by side, the words of the two would be cut on a small phone with a
    // large text: "Précédent" and "exercices" need 210 at the normal size.
    Widget controls(double width) => isTooNarrow(context, width, needed: 210)
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              forward,
              if (back != null) ...[const SizedBox(height: 8), back],
            ],
          )
        : Row(
            children: [
              if (back != null) ...[back, const SizedBox(width: 16)],
              Expanded(child: forward),
            ],
          );

    return Column(
      children: [
        _Header(
          part: pages.length == 1
              ? null
              : 'lesson.part'.tr(
                  namedArgs: {'n': '${_index + 1}', 'total': '${pages.length}'},
                ),
          onSummary: () => showLessonSummary(
            context,
            rule: widget.rule,
            base: widget.pair.$1,
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Without room for both, the controls scroll with the text.
              final compact =
                  constraints.maxHeight < 400 ||
                  MediaQuery.textScalerOf(context).scale(16) >= 24;
              final buttons = controls(constraints.maxWidth - 32);
              return Column(
                children: [
                  Expanded(
                    child: PageView.builder(
                      controller: _controller,
                      itemCount: pages.length,
                      onPageChanged: (value) => setState(() => _index = value),
                      itemBuilder: (context, index) => ScrollAffordance(
                        hint: 'lesson.scroll_hint'.tr(),
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            PondCard(
                              child: _LessonPage(
                                page: pages[index],
                                place: 'lesson.place'.tr(
                                  namedArgs: {
                                    'level': '1',
                                    'n': '${widget.number}',
                                  },
                                ),
                                title: widget.rule.title(uiLocaleCode(context)),
                              ),
                            ),
                            if (compact) ...[
                              const SizedBox(height: 16),
                              buttons,
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (!compact)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      child: buttons,
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _LessonPage extends StatelessWidget {
  const _LessonPage({
    required this.page,
    required this.place,
    required this.title,
  });

  final _ReaderPage page;
  final String place;
  final String title;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(place, style: PondText.label.copyWith(color: PondPalette.action)),
      const SizedBox(height: 4),
      Semantics(
        header: true,
        child: HangulText(title, style: PondText.headline),
      ),
      const SizedBox(height: 16),
      if (page.check != null) ...[
        Text(
          'lesson.check_label'.tr(),
          style: PondText.label.copyWith(color: PondPalette.action),
        ),
        const SizedBox(height: 4),
      ],
      HangulText(page.text, style: PondText.body),
      if (page.check case final check?) ...[
        const SizedBox(height: 16),
        _QuickCheck(check: check),
      ],
      for (final example in page.examples) ...[
        const SizedBox(height: 16),
        _TappableExample(example: example),
      ],
    ],
  );
}

/// An example on inner paper: a touch opens its detail over the page, which
/// keeps its place.
class _TappableExample extends StatelessWidget {
  const _TappableExample({required this.example});

  final _ReaderExample example;

  @override
  Widget build(BuildContext context) => Material(
    color: PondPalette.innerPaper,
    borderRadius: const BorderRadius.all(V3Radii.block),
    clipBehavior: Clip.antiAlias,
    child: PondInk(
      color: PondPalette.ink,
      onTap: () => showPondSheet<void>(
        context,
        title: example.target,
        titleStyle: HangulText.hasHangul(example.target)
            ? PondText.koreanHeadline
            : null,
        builder: (_) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HangulText(
              example.translation,
              style: PondText.body,
              color: PondPalette.inkSecondary,
            ),
            if (example.detail.isNotEmpty) ...[
              const SizedBox(height: 16),
              HangulText(example.detail, style: PondText.body),
            ],
          ],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LessonSentence(
              target: example.target,
              translation: example.translation,
            ),
            const SizedBox(height: 8),
            Text(
              'lesson.example_open'.tr(),
              style: PondText.button.copyWith(
                color: PondPalette.link,
                decoration: TextDecoration.underline,
                decorationColor: PondPalette.link,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ReaderPage {
  const _ReaderPage({required this.text, this.examples = const [], this.check});

  final String text;
  final List<_ReaderExample> examples;
  final _ReaderCheck? check;

  static List<_ReaderPage> fromRule(GrammarRule rule, String locale) {
    if (rule.lessonPages.isNotEmpty) {
      return [
        for (final page in rule.lessonPages)
          _ReaderPage(
            text: page.text(locale),
            check: page.isCheck
                ? _ReaderCheck(
                    choices: page.choices,
                    answer: page.answer!,
                    feedback: page.feedback(locale),
                  )
                : null,
            examples: page.example == null
                ? const []
                : [
                    _ReaderExample(
                      target: page.example!.target,
                      translation: page.example!.translation(locale),
                      detail: page.example!.detail(locale),
                    ),
                  ],
          ),
      ];
    }

    return [
      _ReaderPage(
        text: rule.explanation(locale),
        examples: [
          for (final example in rule.workedExamples)
            _ReaderExample(
              target: example.target,
              translation: example.translation(locale),
            ),
        ],
      ),
    ];
  }
}

class _ReaderExample {
  const _ReaderExample({
    required this.target,
    required this.translation,
    this.detail = '',
  });

  final String target;
  final String translation;
  final String detail;
}

class _ReaderCheck {
  const _ReaderCheck({
    required this.choices,
    required this.answer,
    required this.feedback,
  });

  final List<String> choices;
  final int answer;
  final String feedback;
}

/// A fixed, non-graded quick check: one tap reveals whether the choice was
/// right, marks the right answer and shows the authored explanation. Nothing
/// is recorded; the learner can try again.
class _QuickCheck extends StatefulWidget {
  const _QuickCheck({required this.check});

  final _ReaderCheck check;

  @override
  State<_QuickCheck> createState() => _QuickCheckState();
}

class _QuickCheckState extends State<_QuickCheck> {
  int? _picked;

  @override
  Widget build(BuildContext context) {
    final check = widget.check;
    final picked = _picked;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, choice) in check.choices.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _CheckChoice(
              key: ValueKey(WidgetKeys.lessonCheckChoice(i)),
              text: choice,
              right: picked == null || (i != check.answer && i != picked)
                  ? null
                  : i == check.answer,
              onPressed: () => setState(() => _picked = i),
            ),
          ),
        if (picked != null) ...[
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: HangulText(
              picked == check.answer
                  ? 'lesson.check_correct'.tr()
                  : checkWrongVerdict(check.choices[check.answer]),
              key: const ValueKey(WidgetKeys.lessonCheckVerdict),
              style: PondText.button,
              color: picked == check.answer
                  ? PondPalette.knownOnPaper
                  : PondPalette.toStudyOnPaper,
            ),
          ),
          if (check.feedback.isNotEmpty) ...[
            const SizedBox(height: 8),
            HangulText(check.feedback, style: PondText.body),
          ],
        ],
      ],
    );
  }
}

/// An answer of a check. Once one is picked, the [right] one and the one picked
/// by mistake carry a mark, not only a colour.
class _CheckChoice extends StatelessWidget {
  const _CheckChoice({
    super.key,
    required this.text,
    required this.right,
    required this.onPressed,
  });

  final String text;
  final bool? right;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final color = switch (right) {
      null => PondPalette.ink,
      true => PondPalette.knownOnPaper,
      false => PondPalette.toStudyOnPaper,
    };
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        backgroundColor: PondPalette.innerPaper,
        foregroundColor: color,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        side: BorderSide(
          color: right == null ? PondPalette.inkSecondary : color,
          width: right == null ? 1 : 2.5,
        ),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(V3Radii.block),
        ),
      ),
      onPressed: onPressed,
      child: Row(
        children: [
          Expanded(
            child: HangulText(text, style: PondText.title, color: color),
          ),
          if (right case final right?)
            Icon(right ? Icons.check_circle_rounded : Icons.cancel_rounded),
        ],
      ),
    );
  }
}

/// The wrong-answer verdict without a doubled full stop when the answer is a
/// sentence that already ends with punctuation ("…est 저는 역에 가요..").
@visibleForTesting
String checkWrongVerdict(String answer) {
  final verdict = 'lesson.check_wrong'.tr(namedArgs: {'answer': answer});
  if (!RegExp(r'[.!?。！？]$').hasMatch(answer)) return verdict;
  return verdict.replaceFirst('$answer.', answer);
}
