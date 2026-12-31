import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/languages.dart';
import '../../../core/widget_keys.dart';
import '../../providers/quiz/quiz_provider.dart';
import '../../widgets/pond_card.dart';
import '../../widgets/pond_card_stack.dart';
import '../../widgets/study/study_page.dart';
import '../../widgets/study/study_verdict.dart';
import '../../widgets/study/written_answer.dart';

/// The written quiz: the answer is typed on the card on top of the stack. Once
/// checked, the card shows the verdict, then leaves on "Continue".
class TypingStudy extends StatefulWidget {
  const TypingStudy({
    super.key,
    required this.quiz,
    required this.nextReview,
    required this.onQuit,
    required this.onSubmit,
    required this.onAdvance,
    required this.onListen,
  });

  final QuizState quiz;

  /// When the checked word comes back, once it is saved.
  final String? nextReview;
  final VoidCallback onQuit;
  final ValueChanged<String> onSubmit;

  /// Called once the checked card has left the stack.
  final VoidCallback onAdvance;

  /// Reads the answer aloud.
  final ValueChanged<QuizCard> onListen;

  @override
  State<TypingStudy> createState() => _TypingStudyState();
}

class _TypingStudyState extends State<TypingStudy> {
  int? _leaving;

  Future<void> _continue() async {
    if (_leaving != null) return;
    setState(
      () => _leaving = widget.quiz.answerState == QuizAnswerState.correct
          ? 1
          : -1,
    );
    await Future<void>.delayed(PondCardStack.leaveTime(context));
    if (!mounted) return;
    widget.onAdvance();
    setState(() => _leaving = null);
  }

  @override
  Widget build(BuildContext context) {
    final quiz = widget.quiz;
    final card = quiz.currentCard!;
    return StudyPage(
      quiz: quiz,
      onQuit: widget.onQuit,
      child: quiz.answerState == QuizAnswerState.idle
          ? WrittenAnswer(
              question: writtenQuestion(card),
              answerLang: card.direction.answerLang,
              inputKey: WidgetKeys.ecrireInput,
              validateKey: WidgetKeys.ecrireValidate,
              onSubmit: widget.onSubmit,
              cardBuilder: _stack,
            )
          : StudyCardPage(
              card: _stack(_verdict(card)),
              button: PondMainButton(
                key: const ValueKey(WidgetKeys.feedbackContinue),
                autofocus: true,
                label: 'quiz.continue_button'.tr(),
                onPressed: _leaving == null
                    ? () => unawaited(_continue())
                    : null,
              ),
            ),
    );
  }

  Widget _stack(Widget content) => PondCardStack(
    index: widget.quiz.currentIndex,
    total: widget.quiz.total,
    leaving: _leaving,
    child: content,
  );

  Widget _verdict(QuizCard card) {
    final correct = widget.quiz.answerState == QuizAnswerState.correct;
    return Material(
      type: MaterialType.transparency,
      child: StudyVerdict(
        card: card,
        correct: correct,
        // Writing says "Correct!" or "Review it! Answer:" (Thomas,
        // 6 December); the spoken modes have their own words.
        label: (correct ? 'quiz.typing_correct' : 'quiz.typing_wrong').tr(),
        nextReview: widget.nextReview,
        onListen: () => widget.onListen(card),
      ),
    );
  }
}

/// What to write, and for which word.
List<Widget> writtenQuestion(QuizCard card) => [
  StudyCue(
    'quiz.write_in_lang'.tr(
      namedArgs: {'lang': 'lang.${card.direction.answerLang}'.tr()},
    ),
  ),
  const SizedBox(height: 16),
  StudyWord(
    card.questionWord,
    korean: Languages.usesHangul(card.direction.questionLang),
  ),
];
