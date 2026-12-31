import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../core/theme/pond_palette.dart';
import '../../core/theme/pond_text.dart';
import 'hangul_text.dart';
import 'pond_card.dart';

/// The share of known words or right answers, in green then brown. The figures
/// near it say the same in words.
class PondShareBar extends StatelessWidget {
  const PondShareBar({
    super.key,
    required this.known,
    required this.total,
    this.onPaper = false,
  });

  final int known;
  final int total;
  final bool onPaper;

  @override
  Widget build(BuildContext context) {
    final palette = PondPalette.of(context);
    Widget part(int share, Color color) => Expanded(
      flex: share,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          borderRadius: const BorderRadius.all(Radius.circular(4)),
        ),
      ),
    );
    return SizedBox(
      height: 8,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (known > 0)
            part(known, onPaper ? PondPalette.knownOnPaper : palette.known),
          if (known > 0 && known < total) const SizedBox(width: 4),
          if (known < total)
            part(
              total - known,
              onPaper ? PondPalette.toStudyOnPaper : palette.toStudy,
            ),
        ],
      ),
    );
  }
}

/// A word on paper with its state, side by side with its translation, or above
/// it when the two do not fit. [actions], [actionsWidth] wide, follow them, or
/// go under them when they leave too little room.
class PondWordRow extends StatelessWidget {
  const PondWordRow({
    super.key,
    required this.target,
    required this.base,
    this.known = false,
    this.showState = true,
    this.sayState = true,
    this.actions,
    this.actionsWidth = 0,
  });

  final String target;
  final String base;
  final bool known;

  /// False: the state could not be read.
  final bool showState;

  /// Whether a screen reader says the state. Not when the title of the card
  /// already does.
  final bool sayState;
  final Widget? actions;
  final double actionsWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final beside =
          actions != null &&
          !isTooNarrow(context, width - actionsWidth, needed: 110);
      final words = _words(context, width - (beside ? actionsWidth : 0));
      if (actions == null) return words;
      return beside
          ? Row(
              children: [
                Expanded(child: words),
                actions!,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                words,
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: actions,
                ),
              ],
            );
    },
  );

  Widget _words(BuildContext context, double width) {
    final narrow = isTooNarrow(context, width, needed: 270);
    final targetText = HangulText(target, style: PondText.button);
    final baseText = HangulText(
      base,
      style: PondText.body,
      color: PondPalette.inkSecondary,
      textAlign: narrow ? TextAlign.start : TextAlign.end,
    );
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            if (showState) ...[
              Icon(
                known ? Icons.check_rounded : Icons.circle,
                size: known ? 16 : 12,
                color: known
                    ? PondPalette.knownOnPaper
                    : PondPalette.toStudyOnPaper,
                semanticLabel: sayState
                    ? (known
                              ? 'list_detail.word_known'
                              : 'list_detail.word_to_study')
                          .tr()
                    : null,
              ),
              SizedBox(width: known ? 8 : 12),
            ],
            if (narrow)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [targetText, baseText],
                ),
              )
            else ...[
              Expanded(child: targetText),
              const SizedBox(width: 12),
              Expanded(child: baseText),
            ],
          ],
        ),
      ),
    );
  }
}
