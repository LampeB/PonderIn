import 'dart:math' as math;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../hangul_text.dart';
import '../pond_water.dart';

/// The effort left in a session, never a position in it.
String cardsLeft(int remaining) => switch (remaining) {
  0 => 'v3.stack_done'.tr(),
  1 => 'v3.stack_last'.tr(),
  _ => 'v3.stack_remaining'.tr(namedArgs: {'count': '$remaining'}),
};

/// The page of a quiz on the pond: the way out, the cards left, and [child].
class StudyPage extends StatelessWidget {
  const StudyPage({
    super.key,
    required this.remaining,
    required this.onQuit,
    required this.child,
  });

  final int remaining;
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
                        cardsLeft(remaining),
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

/// The word or the sentence a card asks or answers: large, but small enough
/// for its longest word to stay whole on a narrow screen or in large text.
class StudyWord extends StatelessWidget {
  const StudyWord(this.text, {super.key, required this.korean});

  final String text;

  /// False for another language, which may still quote some Korean.
  final bool korean;

  @override
  Widget build(BuildContext context) {
    final style = (korean ? PondText.koreanDisplay : PondText.display).copyWith(
      color: PondPalette.ink,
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
