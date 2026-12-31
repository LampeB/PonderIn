import 'dart:math' as math;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/widget_keys.dart';
import '../../providers/quiz/quiz_provider.dart';
import '../hangul_text.dart';
import '../pond_water.dart';
import '../scroll_affordance.dart';

/// The effort left in a session, never a position in it. The cards passed
/// without an answer come back at the end, with a count of their own.
String _cardsLeft(QuizState quiz) {
  if (quiz.inReviewTail) {
    return 'quiz.review_tail'.tr(
      namedArgs: {'n': '${quiz.reviewPosition}', 'm': '${quiz.reviewTotal}'},
    );
  }
  return switch (quiz.displayTotal - quiz.currentIndex) {
    1 => 'v3.stack_last'.tr(),
    final left => 'v3.stack_remaining'.tr(namedArgs: {'count': '$left'}),
  };
}

/// The page of a quiz on the pond: the way out, the cards left, and [child].
class StudyPage extends StatelessWidget {
  const StudyPage({
    super.key,
    required this.quiz,
    required this.onQuit,
    required this.child,
  });

  final QuizState quiz;
  final VoidCallback onQuit;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final onWater = PondPalette.of(context).onWater;
    return PondWater(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 24, 0),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: onQuit,
                      tooltip: 'v3.quit'.tr(),
                      color: onWater,
                      icon: const Icon(Icons.close_rounded),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _cardsLeft(quiz),
                        textAlign: TextAlign.end,
                        style: PondText.label.copyWith(color: onWater),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(child: child),
            ],
          ),
        ),
      ),
    );
  }
}

/// The content of a card of the stack: centred while it is short, it scrolls
/// when it is long or the text is large.
class StudyCardContent extends StatelessWidget {
  const StudyCardContent({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Scrollbar(
      thumbVisibility: true,
      child: SingleChildScrollView(
        primary: true,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: constraints.maxHeight,
            minWidth: constraints.maxWidth,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: children,
            ),
          ),
        ),
      ),
    ),
  );
}

/// One card in the middle of the page, and the main button under it.
class StudyCardPage extends StatelessWidget {
  const StudyCardPage({super.key, required this.card, required this.button});

  final Widget card;
  final Widget button;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 16, 24, 12),
    child: Column(
      children: [
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420, maxHeight: 560),
              child: card,
            ),
          ),
        ),
        const SizedBox(height: 16),
        button,
      ],
    ),
  );
}

/// Everything of a page on one sheet that scrolls, its parts spread over the
/// height while they are short.
class StudySheet extends StatelessWidget {
  const StudySheet({super.key, required this.children});

  final List<Widget> children;

  static const padding = EdgeInsets.fromLTRB(24, 16, 24, 16);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => ScrollAffordance(
      key: const ValueKey(WidgetKeys.quizPrompt),
      hint: 'v3.scroll_hint'.tr(),
      padding: padding,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: math.max(0, constraints.maxHeight - padding.vertical),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );
}

/// The word or the sentence a card asks or answers: large, but small enough
/// for its longest word to stay whole on a narrow screen or in large text.
class StudyWord extends StatelessWidget {
  const StudyWord(this.text, {super.key, required this.korean})
    : fontSize = null,
      color = PondPalette.ink;

  /// Straight on the water, to be read from afar: larger than the type scale.
  const StudyWord.far(
    this.text, {
    super.key,
    required this.korean,
    required this.color,
  }) : fontSize = 56;

  final String text;

  /// False for another language, which may still quote some Korean.
  final bool korean;

  /// Null: the largest size of the type scale.
  final double? fontSize;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final style = (korean ? PondText.koreanDisplay : PondText.display).copyWith(
      color: color,
      fontSize: fontSize,
    );
    final mixed = !korean && HangulText.hasHangul(text);
    TextSpan sized(TextStyle style) =>
        mixed ? HangulText.span(context, text, style) : TextSpan(text: text);
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(
            style: DefaultTextStyle.of(context).style
                .merge(style)
                .copyWith(
                  // As Text does with the bold text of the system.
                  fontWeight: MediaQuery.boldTextOf(context)
                      ? FontWeight.bold
                      : null,
                ),
            children: [sized(style)],
          ),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout();
        final longest = painter.minIntrinsicWidth;
        painter.dispose();
        final fitting = longest <= constraints.maxWidth
            ? style
            : style.copyWith(
                fontSize: math.max(
                  PondText.title.fontSize!,
                  (style.fontSize! * constraints.maxWidth / longest)
                      .floorToDouble(),
                ),
              );
        return mixed
            ? Text.rich(
                sized(fitting),
                textAlign: TextAlign.center,
                style: fitting,
              )
            : Text(text, textAlign: TextAlign.center, style: fitting);
      },
    );
  }
}

/// What to do with the card, in small capitals.
class StudyCue extends StatelessWidget {
  const StudyCue(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    textAlign: TextAlign.center,
    style: PondText.label.copyWith(color: PondPalette.action),
  );
}

/// Reads a word of the card aloud.
class StudyListen extends StatelessWidget {
  const StudyListen({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      foregroundColor: PondPalette.ink,
      backgroundColor: PondPalette.innerPaper,
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      shape: const StadiumBorder(),
      textStyle: PondText.button,
    ),
    icon: const Icon(Icons.volume_up_rounded, size: 20),
    label: Text('quiz.play_audio'.tr()),
  );
}
