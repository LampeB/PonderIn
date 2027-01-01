import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/number_format.dart';
import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/widget_keys.dart';
import '../../../domain/entities/session_words.dart';
import '../../widgets/hangul_text.dart';
import '../../widgets/pond_card.dart';
import '../../widgets/pond_water.dart';
import '../../widgets/pond_words.dart';
import '../../widgets/scroll_affordance.dart';

/// The end of a session: its score, the words to study in full, then the known
/// ones.
class QuizSummary extends StatelessWidget {
  const QuizSummary({
    super.key,
    required this.correct,
    required this.total,
    required this.toStudy,
    required this.known,
    required this.notSaved,
    required this.onDone,
    this.onRestart,
    this.onStudyMissed,
    this.title,
    this.detail,
    this.note,
  });

  final int correct;
  final int total;
  final List<SessionWord> toStudy;
  final List<SessionWord> known;
  final bool notSaved;
  final VoidCallback onDone;

  /// Null: a session of the history, which only offers the way back.
  final VoidCallback? onRestart;

  /// Starts a session on the missed cards. Null: this session cannot give one.
  final VoidCallback? onStudyMissed;

  /// For a session of the history: its name, what it was, and what is missing.
  final String? title, detail, note;

  @override
  Widget build(BuildContext context) => PondWater(
    child: Scaffold(
      key: const ValueKey(WidgetKeys.summary),
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final actions = _actions(context);
            // The buttons stay in reach, unless they would hide the words.
            final pinned =
                constraints.maxHeight >=
                480 * MediaQuery.textScalerOf(context).scale(16) / 16;
            final page = ScrollAffordance(
              hint: 'v3.scroll_hint'.tr(),
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ..._result(context),
                  if (!pinned) ...[const SizedBox(height: 24), actions],
                ],
              ),
            );
            if (!pinned) return page;
            return Column(
              children: [
                Expanded(child: page),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: actions,
                ),
              ],
            );
          },
        ),
      ),
    ),
  );

  List<Widget> _result(BuildContext context) {
    final palette = PondPalette.of(context);
    final onWater = palette.onWater;
    Widget inset(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: child,
    );
    return [
      inset(
        Semantics(
          header: true,
          child: Text(
            title ?? 'quiz.summary_title'.tr(),
            style: (title == null ? PondText.display : PondText.headline)
                .copyWith(color: onWater),
          ),
        ),
      ),
      if (detail case final detail?)
        inset(Text(detail, style: PondText.body.copyWith(color: onWater))),
      const SizedBox(height: 16),
      inset(PondShareBar(known: correct, total: total)),
      const SizedBox(height: 8),
      inset(
        Wrap(
          spacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              formatPercent(
                context,
                total == 0 ? 0 : (correct / total * 100).round(),
              ),
              style: PondText.headline.copyWith(color: onWater),
            ),
            Text(
              'quiz.summary_correct_count'.tr(
                namedArgs: {'correct': '$correct', 'total': '$total'},
              ),
              style: PondText.body.copyWith(color: onWater),
            ),
          ],
        ),
      ),
      if (notSaved) ...[
        const SizedBox(height: 16),
        inset(
          Semantics(
            liveRegion: true,
            child: Text(
              'quiz.session_not_saved'.tr(),
              style: PondText.button.copyWith(color: onWater),
            ),
          ),
        ),
      ],
      if (note case final note?) ...[
        const SizedBox(height: 16),
        inset(Text(note, style: PondText.body.copyWith(color: onWater))),
      ],
      if (toStudy.isNotEmpty) ...[
        const SizedBox(height: 24),
        PondCard(
          key: const ValueKey(WidgetKeys.summaryToStudy),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PondLabel(
                'quiz.summary_to_study'.tr(
                  namedArgs: {'count': '${toStudy.length}'},
                ),
              ),
              for (final (index, word) in toStudy.indexed) ...[
                if (index > 0)
                  Divider(
                    height: 1,
                    color: PondPalette.ink.withValues(alpha: .12),
                  ),
                PondWordRow(
                  target: word.target,
                  base: word.base,
                  sayState: false,
                ),
              ],
            ],
          ),
        ),
      ],
      if (known.isNotEmpty) ...[
        const SizedBox(height: 24),
        inset(
          Column(
            key: const ValueKey(WidgetKeys.summaryKnown),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'quiz.summary_known'.tr(
                  namedArgs: {'count': '${known.length}'},
                ),
                style: PondText.label.copyWith(color: palette.known),
              ),
              const SizedBox(height: 8),
              HangulText(
                [for (final word in known) word.target].join(' · '),
                style: PondText.body,
                color: onWater,
              ),
            ],
          ),
        ),
      ],
    ];
  }

  Widget _actions(BuildContext context) {
    final done = (context.canPop() ? 'common.back' : 'quiz.summary_home').tr();
    const doneKey = ValueKey(WidgetKeys.summaryDone);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (onStudyMissed case final study? when toStudy.isNotEmpty) ...[
          PondMainButton(
            key: const ValueKey(WidgetKeys.summaryStudyMissed),
            label:
                (toStudy.length == 1
                        ? 'quiz.summary_study_missed_one'
                        : 'quiz.summary_study_missed')
                    .tr(namedArgs: {'count': '${toStudy.length}'}),
            onPressed: study,
          ),
          const SizedBox(height: 8),
          PondOutlineButton(
            key: doneKey,
            label: done,
            color: PondPalette.of(context).onWater,
            onPressed: onDone,
          ),
        ] else
          PondMainButton(key: doneKey, label: done, onPressed: onDone),
        if (onRestart case final restart?)
          PondLink(
            key: const ValueKey(WidgetKeys.summaryRestart),
            label: 'quiz.summary_restart'.tr(),
            onPressed: restart,
            onWater: true,
          ),
      ],
    );
  }
}
