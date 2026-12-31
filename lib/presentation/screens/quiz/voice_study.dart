import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/languages.dart';
import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/widget_keys.dart';
import '../../providers/quiz/quiz_provider.dart';
import '../../widgets/hangul_text.dart';
import '../../widgets/mic_button.dart';
import '../../widgets/pond_card.dart';
import '../../widgets/study/study_page.dart';
import '../../widgets/study/study_verdict.dart';
import '../../widgets/study/written_answer.dart';
import 'typing_study.dart';

/// The "Aloud" mode: one card and a large microphone. It is ready, then it
/// listens, then the card takes the colour of the verdict.
class VoiceStudy extends StatelessWidget {
  const VoiceStudy({
    super.key,
    required this.quiz,
    required this.typing,
    required this.nextReview,
    required this.status,
    required this.onQuit,
    required this.onSpeak,
    required this.onReveal,
    required this.onType,
    required this.onSubmit,
    required this.onAdvance,
    required this.onListen,
  });

  final QuizState quiz;

  /// The keyboard has replaced the microphone on this card.
  final bool typing;

  /// When the checked word comes back, once it is saved.
  final String? nextReview;

  /// What the speech engines say, under the microphone.
  final List<Widget> status;
  final VoidCallback onQuit;

  /// Opens the microphone.
  final VoidCallback onSpeak;
  final VoidCallback onReveal;

  /// Asks for the keyboard.
  final VoidCallback onType;
  final ValueChanged<String> onSubmit;
  final VoidCallback onAdvance;

  /// Reads the answer aloud.
  final ValueChanged<QuizCard> onListen;

  @override
  Widget build(BuildContext context) {
    final card = quiz.currentCard!;
    return StudyPage(
      quiz: quiz,
      onQuit: onQuit,
      child: switch (quiz.answerState) {
        QuizAnswerState.idle when typing => WrittenAnswer(
          key: ValueKey(quiz.currentIndex),
          question: writtenQuestion(card),
          answerLang: card.direction.answerLang,
          inputKey: WidgetKeys.voiceInput,
          validateKey: WidgetKeys.voiceValidate,
          onSubmit: onSubmit,
          cardBuilder: _paper,
        ),
        QuizAnswerState.idle => _question(context, card),
        final state => _verdict(card, state == QuizAnswerState.correct),
      },
    );
  }

  Widget _paper(Widget content) => Builder(
    builder: (context) => DecoratedBox(
      decoration: pondPaper(PondPalette.of(context).paper),
      child: content,
    ),
  );

  Widget _question(BuildContext context, QuizCard card) {
    final onWater = PondPalette.of(context).onWater;
    final language = {'lang': 'lang.${card.direction.answerLang}'.tr()};
    return StudySheet(
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: PondCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 12),
                  StudyCue('quiz.say_in_lang'.tr(namedArgs: language)),
                  const SizedBox(height: 16),
                  StudyWord(
                    card.questionWord,
                    korean: Languages.usesHangul(card.direction.questionLang),
                  ),
                  if (quiz.partialTranscript.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    HangulText(
                      quiz.partialTranscript,
                      style: PondText.body,
                      color: PondPalette.inkSecondary,
                      textAlign: TextAlign.center,
                    ),
                  ],
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            children: [
              MicButton(
                key: const ValueKey(WidgetKeys.micButton),
                label: 'quiz.voice_start_microphone'.tr(),
                isListening: quiz.isListening,
                onTap: onSpeak,
              ),
              Text(
                quiz.isListening
                    ? 'quiz.stt_listening'.tr(namedArgs: language)
                    : 'quiz.voice_tap_mic'.tr(),
                key: quiz.isListening
                    ? const ValueKey(WidgetKeys.voiceListening)
                    : null,
                textAlign: TextAlign.center,
                style: PondText.button.copyWith(color: onWater),
              ),
              ...status,
            ],
          ),
        ),
        PondButtonPair(
          first: PondOutlineButton(
            key: const ValueKey(WidgetKeys.voiceReveal),
            icon: Icons.visibility_outlined,
            label: 'quiz.voice_reveal'.tr(),
            color: onWater,
            onPressed: onReveal,
          ),
          second: PondOutlineButton(
            key: const ValueKey(WidgetKeys.voiceKeyboard),
            icon: Icons.keyboard_outlined,
            label: 'quiz.voice_keyboard'.tr(),
            color: onWater,
            onPressed: onType,
          ),
          needed: 300,
        ),
      ],
    );
  }

  Widget _verdict(QuizCard card, bool correct) => StudyCardPage(
    card: SpokenVerdictCard(
      verdict: StudyVerdict(
        card: card,
        correct: correct,
        label: (correct ? 'quiz.feedback_correct' : 'quiz.feedback_wrong').tr(),
        // A typed answer was not heard.
        heard: typing ? '' : quiz.userAnswer.trim(),
        nextReview: nextReview,
        noteColor: PondPalette.ink,
        onListen: () => onListen(card),
      ),
    ),
    button: PondMainButton(
      key: const ValueKey(WidgetKeys.feedbackContinue),
      autofocus: true,
      label: 'quiz.continue_button'.tr(),
      onPressed: onAdvance,
    ),
  );
}
