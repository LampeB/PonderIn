import 'dart:async';
import 'dart:math' as math;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../../../core/languages.dart';
import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/widget_keys.dart';
import '../../design/v3/v3_tokens.dart';
import '../../providers/quiz/quiz_provider.dart';
import '../../widgets/hangul_text.dart';
import '../../widgets/pond_card.dart';
import '../../widgets/pond_card_stack.dart';
import '../../widgets/study/study_page.dart';

/// Cards to turn: one tap or Enter shows the answer, then the learner grades it
/// by swiping, with the two buttons, the arrow keys or the actions of a screen
/// reader. The answer stays for a moment under the stack.
class FlashcardStudy extends StatefulWidget {
  const FlashcardStudy({
    super.key,
    required this.quiz,
    required this.onQuit,
    required this.onFlip,
    required this.onGrade,
    required this.onAdvance,
    required this.onListen,
  });

  final QuizState quiz;
  final VoidCallback onQuit;
  final VoidCallback onFlip;
  final ValueChanged<bool> onGrade;

  /// Called once the graded card has left the stack.
  final VoidCallback onAdvance;

  /// Reads the visible side aloud.
  final void Function(QuizCard card, {required bool back}) onListen;

  @override
  State<FlashcardStudy> createState() => _FlashcardStudyState();
}

class _FlashcardStudyState extends State<FlashcardStudy> {
  static const _bannerTime = Duration(seconds: 2);

  final _cardFocus = FocusNode();

  /// Whether the keyboard is on the card: told to screen readers, and shown
  /// once the keyboard is used.
  bool _focused = false;
  bool _focusShown = false;
  double _drag = 0;
  int? _leaving;
  ({QuizCard card, bool knew})? _banner;
  Timer? _bannerEnd;

  @override
  void dispose() {
    _bannerEnd?.cancel();
    _cardFocus.dispose();
    super.dispose();
  }

  bool get _canGrade =>
      _leaving == null &&
      widget.quiz.isFlipped &&
      widget.quiz.answerState == QuizAnswerState.idle;

  Future<void> _grade(bool knew) async {
    if (!_canGrade) return;
    final card = widget.quiz.currentCard!;
    _bannerEnd?.cancel();
    setState(() {
      _leaving = knew ? 1 : -1;
      _banner = (card: card, knew: knew);
    });
    unawaited(HapticFeedback.selectionClick());
    widget.onGrade(knew);
    await Future<void>.delayed(PondCardStack.leaveTime(context));
    if (!mounted) return;
    widget.onAdvance();
    _bannerEnd = Timer(_bannerTime, () => setState(() => _banner = null));
    setState(() {
      _leaving = null;
      _drag = 0;
    });
    // The keyboard goes on with the next card, whatever was used to grade.
    _cardFocus.requestFocus();
  }

  void _endDrag(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (_drag.abs() < 0.25 && velocity.abs() < 240) {
      setState(() => _drag = 0);
      return;
    }
    unawaited(_grade(_drag.abs() >= 0.05 ? _drag > 0 : velocity > 0));
  }

  @override
  Widget build(BuildContext context) {
    final quiz = widget.quiz;
    final card = quiz.currentCard!;
    final back = quiz.isFlipped;
    final canGrade = _canGrade;
    return StudyPage(
      remaining: quiz.total - quiz.currentIndex,
      onQuit: widget.onQuit,
      child: CallbackShortcuts(
        bindings: {
          // Also taken while the answer is hidden: an arrow would move the
          // keyboard to the way out.
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
              unawaited(_grade(false)),
          const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
              unawaited(_grade(true)),
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: 420,
                      maxHeight: 560,
                    ),
                    child: LayoutBuilder(
                      builder: (context, constraints) => GestureDetector(
                        onHorizontalDragUpdate: canGrade
                            ? (details) => setState(
                                () => _drag =
                                    (_drag +
                                            details.delta.dx /
                                                constraints.maxWidth)
                                        .clamp(-1.0, 1.0),
                              )
                            : null,
                        onHorizontalDragCancel: canGrade
                            ? () => setState(() => _drag = 0)
                            : null,
                        onHorizontalDragEnd: canGrade ? _endDrag : null,
                        child: PondCardStack(
                          index: quiz.currentIndex,
                          total: quiz.total,
                          drag: _drag,
                          leaving: _leaving,
                          child: _card(card, back: back),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Stack(
                alignment: Alignment.center,
                children: [
                  // The buttons keep their place while they are hidden: the
                  // card does not change size when it turns.
                  Visibility(
                    visible: back && _leaving == null,
                    maintainState: true,
                    maintainAnimation: true,
                    maintainSize: true,
                    child: _GradeButtons(
                      shown: back,
                      onGrade: canGrade
                          ? (knew) => unawaited(_grade(knew))
                          : null,
                    ),
                  ),
                  if (_banner case final banner? when !back || _leaving != null)
                    _AnswerBanner(banner: banner),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _card(QuizCard card, {required bool back}) => FocusableActionDetector(
    focusNode: _cardFocus,
    autofocus: true,
    // The side of the card tells a screen reader what it does.
    includeFocusSemantics: false,
    actions: {
      ActivateIntent: CallbackAction<ActivateIntent>(
        onInvoke: (_) {
          if (!back && _leaving == null) widget.onFlip();
          return null;
        },
      ),
    },
    onFocusChange: (focused) => setState(() => _focused = focused),
    onShowFocusHighlight: (shown) => setState(() => _focusShown = shown),
    child: DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.all(V3Radii.card),
        border: _focusShown
            ? Border.all(color: PondPalette.action, width: 3)
            : null,
      ),
      child: _TurningCard(
        key: const ValueKey(WidgetKeys.cartesCard),
        isBack: back,
        front: _side(card, back: false),
        back: _side(card, back: true),
      ),
    ),
  );

  Widget _side(QuizCard card, {required bool back}) {
    final direction = card.direction;
    final pull = _leaving?.toDouble() ?? _drag;
    final cue = switch (card) {
      _ when back => null,
      // A grammar exercise says by itself what to find.
      QuizCard(grammarCardIndex: _?) => null,
      _ => 'quiz.find_in_lang'.tr(
        namedArgs: {'lang': 'lang.${direction.answerLang}'.tr()},
      ),
    };
    final hint = Text(
      back ? 'v3.card_grade_hint'.tr() : 'quiz.card_flip_hint'.tr(),
      textAlign: TextAlign.center,
      style: PondText.body.copyWith(color: PondPalette.inkSecondary),
    );
    final content = StudyCardContent(
      children: [
        if (back)
          _GradeActions(
            onGrade: _canGrade ? (knew) => unawaited(_grade(knew)) : null,
            child: Column(
              children: [
                HangulText(
                  card.questionWord,
                  style: PondText.body,
                  color: PondPalette.inkSecondary,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                StudyWord(
                  card.answerWords.join(' / '),
                  korean: Languages.usesHangul(direction.answerLang),
                ),
              ],
            ),
          )
        else ...[
          if (cue != null) ...[StudyCue(cue), const SizedBox(height: 24)],
          StudyWord(
            card.questionWord,
            korean: Languages.usesHangul(direction.questionLang),
          ),
        ],
        const SizedBox(height: 24),
        hint,
      ],
    );
    return Material(
      color: Color.lerp(
        PondPalette.of(context).paper,
        (pull < 0 ? PondPalette.toStudyLeaves : PondPalette.knownLeaves).first,
        pull.abs() * .28,
      ),
      borderRadius: const BorderRadius.all(V3Radii.card),
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        // The front turns on a tap: a button with a name for screen readers,
        // the word itself is read inside (V1-11).
        button: !back,
        focusable: back ? null : true,
        focused: back ? null : _focused,
        label: back ? null : 'quiz.card_flip_hint'.tr(),
        child: InkWell(
          canRequestFocus: false,
          onTap: back || _leaving != null ? null : widget.onFlip,
          child: Stack(
            children: [
              Column(
                children: [
                  Expanded(child: content),
                  if (card.grammarCardIndex == null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: StudyListen(
                        key: const ValueKey(WidgetKeys.cartesListen),
                        onPressed: () => widget.onListen(card, back: back),
                      ),
                    ),
                ],
              ),
              if (pull != 0) _Verdict(pull: pull),
            ],
          ),
        ),
      ),
    );
  }
}

/// The two grades, as named actions of the answer for a screen reader.
class _GradeActions extends StatelessWidget {
  const _GradeActions({required this.onGrade, required this.child});

  final ValueChanged<bool>? onGrade;
  final Widget child;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      customSemanticsActions: switch (onGrade) {
        null => null,
        final grade => {
          CustomSemanticsAction(label: 'v3.card_knew'.tr()): () => grade(true),
          CustomSemanticsAction(label: 'v3.card_again'.tr()): () =>
              grade(false),
        },
      },
      child: child,
    ),
  );
}

/// The word that doubles the colour of a card being swiped.
class _Verdict extends StatelessWidget {
  const _Verdict({required this.pull});

  final double pull;

  @override
  Widget build(BuildContext context) {
    final knew = pull > 0;
    final color = knew ? PondPalette.knownOnPaper : PondPalette.toStudyOnPaper;
    return Positioned(
      top: 16,
      left: 16,
      right: 16,
      child: ExcludeSemantics(
        child: IgnorePointer(
          child: Opacity(
            // Readable as soon as letting go would grade the card.
            opacity: math.min(1, pull.abs() * 4),
            child: Align(
              alignment: knew ? Alignment.centerLeft : Alignment.centerRight,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: PondPalette.of(context).paper,
                  borderRadius: const BorderRadius.all(V3Radii.button),
                  border: Border.all(color: color, width: 2),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  child: Text(
                    (knew ? 'v3.card_knew' : 'v3.card_again').tr(),
                    style: PondText.button.copyWith(color: color),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GradeButtons extends StatelessWidget {
  const _GradeButtons({required this.shown, required this.onGrade});

  /// False while the card hides its answer: the buttons only hold their place.
  final bool shown;
  final ValueChanged<bool>? onGrade;

  @override
  Widget build(BuildContext context) {
    final palette = PondPalette.of(context);
    Widget button({required bool knew}) => PondOutlineButton(
      key: shown
          ? ValueKey(knew ? WidgetKeys.gradeKnew : WidgetKeys.gradeAgain)
          : null,
      label: (knew ? 'v3.card_knew' : 'v3.card_again').tr(),
      icon: knew ? Icons.check_rounded : Icons.replay_rounded,
      color: knew ? palette.known : palette.toStudy,
      onPressed: switch (onGrade) {
        null => null,
        final grade => () => grade(knew),
      },
    );
    return LayoutBuilder(
      builder: (context, constraints) =>
          isTooNarrow(context, constraints.maxWidth, needed: 240)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                button(knew: false),
                const SizedBox(height: 8),
                button(knew: true),
              ],
            )
          : Row(
              children: [
                Expanded(child: button(knew: false)),
                const SizedBox(width: 12),
                Expanded(child: button(knew: true)),
              ],
            ),
    );
  }
}

/// The answer of the card that has just left, and its grade.
class _AnswerBanner extends StatelessWidget {
  const _AnswerBanner({required this.banner});

  final ({QuizCard card, bool knew}) banner;

  @override
  Widget build(BuildContext context) {
    final palette = PondPalette.of(context);
    final color = banner.knew ? palette.known : palette.toStudy;
    final grade = (banner.knew ? 'v3.card_knew' : 'v3.card_again').tr();
    final words =
        '${banner.card.answerWords.join(' / ')} · ${banner.card.questionWord}';
    return Semantics(
      liveRegion: true,
      label: '$grade. $words',
      child: ExcludeSemantics(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              banner.knew ? Icons.check_rounded : Icons.replay_rounded,
              color: color,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: HangulText(
                words,
                key: const ValueKey(WidgetKeys.cartesBanner),
                style: PondText.body,
                color: palette.onWater,
                maxLines: 3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A real two-sided turn: the answer stays hidden until the card passes its
/// edge. Under reduced motion, one side fades into the other.
class _TurningCard extends StatelessWidget {
  const _TurningCard({
    super.key,
    required this.isBack,
    required this.front,
    required this.back,
  });

  final bool isBack;
  final Widget front;
  final Widget back;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: isBack ? 1 : 0),
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeInOutCubic,
      builder: (context, value, _) {
        final side = value >= .5 ? back : front;
        if (still) {
          return Opacity(opacity: (value - .5).abs() * 2, child: side);
        }
        // Past the edge, the back is seen from behind: turned once more, it
        // reads the right way.
        final angle = value >= .5 ? (value - 1) * math.pi : value * math.pi;
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, .001)
            ..rotateY(angle),
          child: side,
        );
      },
    );
  }
}
