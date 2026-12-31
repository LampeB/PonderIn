import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/languages.dart';
import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/widget_keys.dart';
import '../../providers/quiz/quiz_provider.dart';
import '../hangul_text.dart';
import '../pond_card.dart';
import 'study_page.dart';

/// Whether the answer to [card] was right, and the right answer: the content of
/// a card of a quiz once it is checked.
class StudyVerdict extends StatelessWidget {
  const StudyVerdict({
    super.key,
    required this.card,
    required this.correct,
    required this.label,
    this.showAnswer = true,
    this.heard = '',
    this.nextReview,
    this.onListen,
    this.far = false,
    this.noteColor = PondPalette.inkSecondary,
  });

  final QuizCard card;
  final bool correct;

  /// The verdict in words.
  final String label;
  final bool showAnswer;

  /// What the microphone understood. Empty: nothing to say about it.
  final String heard;

  /// When the word comes back, once it is saved.
  final String? nextReview;

  /// Reads the answer aloud.
  final VoidCallback? onListen;

  /// Larger, to be read from afar.
  final bool far;

  /// The question and the notes around the answer. The secondary ink is too
  /// pale for the tinted card of a spoken answer.
  final Color noteColor;

  @override
  Widget build(BuildContext context) {
    final color = correct
        ? PondPalette.knownOnPaper
        : PondPalette.toStudyOnPaper;
    Widget note(String text) => Padding(
      padding: const EdgeInsets.only(top: 16),
      child: HangulText(
        text,
        style: PondText.body,
        color: noteColor,
        textAlign: TextAlign.center,
      ),
    );
    return StudyCardContent(
      key: ValueKey(
        correct ? WidgetKeys.feedbackCorrect : WidgetKeys.feedbackWrong,
      ),
      children: [
        HangulText(
          card.questionWord,
          style: PondText.body,
          color: noteColor,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        Icon(
          correct ? Icons.check_rounded : Icons.close_rounded,
          size: far ? 96 : 40,
          color: color,
        ),
        MergeSemantics(
          child: Semantics(
            liveRegion: true,
            child: Column(
              children: [
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: (far ? PondText.headline : PondText.title).copyWith(
                    color: color,
                  ),
                ),
                if (showAnswer) ...[
                  const SizedBox(height: 16),
                  StudyWord(
                    card.answerWords.join(' / '),
                    korean: Languages.usesHangul(card.direction.answerLang),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (heard.isNotEmpty)
          note('quiz.voice_heard'.tr(namedArgs: {'text': heard})),
        if (onListen case final onListen?) ...[
          const SizedBox(height: 16),
          StudyListen(
            key: const ValueKey(WidgetKeys.feedbackPlayAudio),
            onPressed: onListen,
          ),
        ],
        if (nextReview case final next?) note(next),
      ],
    );
  }
}

/// The card of a spoken answer: the whole sheet takes the colour of the
/// verdict, to be seen at a glance.
class SpokenVerdictCard extends StatelessWidget {
  const SpokenVerdictCard({super.key, required this.verdict});

  final StudyVerdict verdict;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: pondPaper(
      PondPalette.of(context).verdictPaper(correct: verdict.correct),
    ),
    child: Material(type: MaterialType.transparency, child: verdict),
  );
}
