import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/languages.dart';
import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/widget_keys.dart';
import '../../providers/quiz/quiz_provider.dart';
import '../../widgets/hangul_text.dart';
import '../../widgets/pond_card.dart';
import '../../widgets/pond_card_stack.dart';
import '../../widgets/scroll_affordance.dart';
import '../../widgets/study/study_page.dart';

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
  final _answer = TextEditingController();

  /// Keeps the field and its keyboard when the layout changes around it.
  final _fieldKey = GlobalKey();
  int? _leaving;

  @override
  void dispose() {
    _answer.dispose();
    super.dispose();
  }

  void _submit() {
    // An empty field is not an answer (TYPE-10): nothing happens.
    if (_answer.text.trim().isEmpty) return;
    widget.onSubmit(_answer.text);
    _answer.clear();
  }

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
    final asking = quiz.answerState == QuizAnswerState.idle;
    return StudyPage(
      remaining: quiz.total - quiz.currentIndex,
      onQuit: widget.onQuit,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // The keyboard or a large text leaves no room for the stack: the
          // margins and a little of the word, then the texts of the field (its
          // hint can take two lines) and of the button.
          final texts = MediaQuery.textScalerOf(context).scale(72);
          if (asking && constraints.maxHeight < 184 + texts) {
            return _short(card, wide: constraints.maxWidth >= 420);
          }
          return Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 12),
            child: Column(
              children: [
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: 420,
                        maxHeight: 560,
                      ),
                      child: PondCardStack(
                        index: quiz.currentIndex,
                        total: quiz.total,
                        leaving: _leaving,
                        child: Material(
                          type: MaterialType.transparency,
                          child: asking
                              ? Column(
                                  children: [
                                    Expanded(
                                      child: StudyCardContent(
                                        key: const ValueKey(
                                          WidgetKeys.quizPrompt,
                                        ),
                                        children: _question(card),
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        24,
                                        0,
                                        24,
                                        12,
                                      ),
                                      child: _field(card),
                                    ),
                                  ],
                                )
                              : _verdict(card),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                asking
                    ? _validate()
                    : PondMainButton(
                        key: const ValueKey(WidgetKeys.feedbackContinue),
                        autofocus: true,
                        label: 'quiz.continue_button'.tr(),
                        onPressed: _leaving == null
                            ? () => unawaited(_continue())
                            : null,
                      ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Everything on one sheet that scrolls.
  Widget _short(QuizCard card, {required bool wide}) => ScrollAffordance(
    key: const ValueKey(WidgetKeys.quizPrompt),
    hint: 'v3.scroll_hint'.tr(),
    padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
    child: PondCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ..._question(card),
          const SizedBox(height: 12),
          if (wide)
            Row(
              children: [
                Expanded(flex: 2, child: _field(card)),
                const SizedBox(width: 12),
                Expanded(child: _validate()),
              ],
            )
          else ...[
            _field(card),
            const SizedBox(height: 16),
            _validate(),
          ],
        ],
      ),
    ),
  );

  List<Widget> _question(QuizCard card) => [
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

  Widget _validate() => PondMainButton(
    key: const ValueKey(WidgetKeys.ecrireValidate),
    label: 'quiz.validate'.tr(),
    onPressed: _submit,
  );

  Widget _field(QuizCard card) => KeyedSubtree(
    key: _fieldKey,
    child: TextField(
      key: const ValueKey(WidgetKeys.ecrireInput),
      controller: _answer,
      autofocus: true,
      textAlign: TextAlign.center,
      textInputAction: TextInputAction.done,
      cursorColor: PondPalette.action,
      style:
          (Languages.usesHangul(card.direction.answerLang)
                  ? PondText.koreanTitle
                  : PondText.button.copyWith(fontSize: 20))
              .copyWith(color: PondPalette.ink),
      decoration: InputDecoration(
        filled: false,
        hintText: 'quiz.typing_hint'.tr(),
        hintMaxLines: 2,
        hintStyle: PondText.body.copyWith(color: PondPalette.inkSecondary),
        border: const UnderlineInputBorder(),
        enabledBorder: const UnderlineInputBorder(
          borderSide: BorderSide(color: PondPalette.inkSecondary),
        ),
        focusedBorder: const UnderlineInputBorder(
          borderSide: BorderSide(color: PondPalette.action, width: 2),
        ),
      ),
      onSubmitted: (_) => _submit(),
    ),
  );

  Widget _verdict(QuizCard card) {
    final correct = widget.quiz.answerState == QuizAnswerState.correct;
    final color = correct
        ? PondPalette.knownOnPaper
        : PondPalette.toStudyOnPaper;
    return StudyCardContent(
      key: ValueKey(
        correct ? WidgetKeys.feedbackCorrect : WidgetKeys.feedbackWrong,
      ),
      children: [
        HangulText(
          card.questionWord,
          style: PondText.body,
          color: PondPalette.inkSecondary,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        Icon(
          correct ? Icons.check_rounded : Icons.close_rounded,
          size: 40,
          color: color,
        ),
        // Writing says "Correct!" or "Review it! Answer:" (Thomas,
        // 6 December); the spoken modes have their own words.
        MergeSemantics(
          child: Semantics(
            liveRegion: true,
            child: Column(
              children: [
                Text(
                  (correct ? 'quiz.typing_correct' : 'quiz.typing_wrong').tr(),
                  textAlign: TextAlign.center,
                  style: PondText.title.copyWith(color: color),
                ),
                const SizedBox(height: 16),
                StudyWord(
                  card.answerWords.join(' / '),
                  korean: Languages.usesHangul(card.direction.answerLang),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        StudyListen(
          key: const ValueKey(WidgetKeys.feedbackPlayAudio),
          onPressed: () => widget.onListen(card),
        ),
        if (widget.nextReview case final next?) ...[
          const SizedBox(height: 16),
          Text(
            next,
            textAlign: TextAlign.center,
            style: PondText.body.copyWith(color: PondPalette.inkSecondary),
          ),
        ],
      ],
    );
  }
}
