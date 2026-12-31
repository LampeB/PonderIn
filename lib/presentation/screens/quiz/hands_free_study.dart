import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/languages.dart';
import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/widget_keys.dart';
import '../../providers/quiz/quiz_provider.dart';
import '../../widgets/pond_card.dart';
import '../../widgets/study/study_page.dart';
import '../../widgets/study/study_verdict.dart';
import '../../widgets/study/written_answer.dart';
import 'typing_study.dart';

/// Hands-free, readable from afar: one word, one state, one very large button.
class HandsFreeStudy extends StatelessWidget {
  const HandsFreeStudy({
    super.key,
    required this.quiz,
    required this.cue,
    required this.countdown,
    required this.micProblem,
    required this.live,
    required this.timeSpent,
    required this.status,
    required this.onQuit,
    required this.onPause,
    required this.onRepeat,
    required this.onSkip,
  });

  final QuizState quiz;

  /// What the learner has to do now.
  final String cue;

  /// "3 · 2 · 1" before the microphone opens.
  final int? countdown;

  /// Why the card is stuck, in place of [cue].
  final String? micProblem;

  /// Whether the microphone is open, and how much of its time is gone.
  final bool live;
  final Animation<double> timeSpent;

  /// What the speech engines say.
  final List<Widget> status;
  final VoidCallback onQuit;
  final VoidCallback onPause;
  final VoidCallback onRepeat;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) => StudyPage(
    quiz: quiz,
    onQuit: onQuit,
    child: LayoutBuilder(
      builder: (context, constraints) {
        final prompt = _prompt(context, quiz.currentCard!);
        final controls = _controls(context);
        // The buttons stay in reach, unless they would hide the word.
        if (constraints.maxHeight <
            500 * MediaQuery.textScalerOf(context).scale(16) / 16) {
          return StudySheet(children: [prompt, controls]);
        }
        return Padding(
          padding: StudySheet.padding,
          child: Column(
            children: [
              Expanded(
                child: StudyCardContent(
                  key: const ValueKey(WidgetKeys.quizPrompt),
                  children: [prompt],
                ),
              ),
              controls,
            ],
          ),
        );
      },
    ),
  );

  Widget _prompt(BuildContext context, QuizCard card) {
    final palette = PondPalette.of(context);
    return Column(
      children: [
        GestureDetector(
          onTap: onPause,
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          child: Column(
            children: [
              StudyWord.far(
                card.questionWord,
                korean: Languages.usesHangul(card.direction.questionLang),
                color: palette.onWater,
              ),
              if (micProblem == null) ...[
                const SizedBox(height: 16),
                Text(
                  cue,
                  key: const ValueKey(WidgetKeys.hfCue),
                  textAlign: TextAlign.center,
                  style: PondText.title.copyWith(
                    color: live || countdown != null
                        ? palette.label
                        : palette.onWater,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (micProblem case final micProblem?)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Semantics(
              liveRegion: true,
              child: Text(
                micProblem,
                textAlign: TextAlign.center,
                style: PondText.body.copyWith(color: palette.onWater),
              ),
            ),
          ),
        if (countdown case final countdown?)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(
              '$countdown',
              key: const ValueKey('hf_countdown'),
              style: PondText.display.copyWith(color: palette.label),
            ),
          )
        else
          // It keeps its place: the word does not move when the microphone
          // opens or closes.
          Opacity(
            opacity: live ? 1 : 0,
            child: Padding(
              padding: const EdgeInsets.only(top: 16),
              child: ExcludeSemantics(child: _Wave(color: palette.label)),
            ),
          ),
      ],
    );
  }

  Widget _controls(BuildContext context) {
    final palette = PondPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...status,
        const SizedBox(height: 16),
        Opacity(
          opacity: live ? 1 : 0,
          child: AnimatedBuilder(
            animation: timeSpent,
            builder: (_, _) => LinearProgressIndicator(
              value: 1 - timeSpent.value,
              minHeight: 6,
              borderRadius: BorderRadius.circular(3),
              backgroundColor: palette.onWater.withValues(alpha: .2),
              color: palette.label,
            ),
          ),
        ),
        const SizedBox(height: 16),
        PondMainButton(
          key: const ValueKey(WidgetKeys.hfPause),
          large: true,
          label: 'quiz.hf_pause'.tr(),
          onPressed: onPause,
        ),
        const SizedBox(height: 12),
        PondButtonPair(
          first: PondOutlineButton(
            key: const ValueKey(WidgetKeys.hfRepeat),
            icon: Icons.replay_rounded,
            label: 'quiz.hf_repeat'.tr(),
            color: palette.onWater,
            onPressed: onRepeat,
          ),
          second: PondOutlineButton(
            key: const ValueKey(WidgetKeys.hfSkip),
            icon: Icons.skip_next_rounded,
            label: 'quiz.hf_skip'.tr(),
            color: palette.onWater,
            onPressed: onSkip,
          ),
        ),
      ],
    );
  }
}

/// "Your turn", for who only glances at the screen: still, as the rest of the
/// pond.
class _Wave extends StatelessWidget {
  const _Wave({required this.color});

  final Color color;

  static const _bars = [18.0, 32.0, 44.0, 32.0, 18.0];

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 44,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        for (final height in _bars)
          Container(
            width: 6,
            height: height,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
      ],
    ),
  );
}

/// The session waits for the learner.
class HandsFreePaused extends StatelessWidget {
  const HandsFreePaused({
    super.key,
    required this.quiz,
    required this.silence,
    required this.onQuit,
    required this.onResume,
    required this.onEnd,
  });

  final QuizState quiz;

  /// The app paused by itself, since it heard nothing.
  final bool silence;
  final VoidCallback onQuit;
  final VoidCallback onResume;

  /// Ends the session here.
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    final onWater = PondPalette.of(context).onWater;
    return StudyPage(
      quiz: quiz,
      onQuit: onQuit,
      child: StudySheet(
        children: [
          const SizedBox.shrink(),
          Column(
            children: [
              Icon(
                silence ? Icons.hearing_disabled_rounded : Icons.pause_rounded,
                size: 56,
                color: onWater,
              ),
              const SizedBox(height: 12),
              Text(
                (silence ? 'quiz.hf_paused_silence' : 'quiz.hf_paused').tr(),
                textAlign: TextAlign.center,
                style: PondText.display.copyWith(color: onWater),
              ),
              const SizedBox(height: 12),
              Text(
                (quiz.notSaved
                        ? 'quiz.session_not_saved'
                        : 'quiz.hf_answers_kept')
                    .tr(),
                textAlign: TextAlign.center,
                style: PondText.body.copyWith(color: onWater),
              ),
              const SizedBox(height: 24),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PondMainButton(
                key: const ValueKey(WidgetKeys.hfResume),
                autofocus: true,
                large: true,
                label: 'quiz.hf_resume'.tr(),
                onPressed: onResume,
              ),
              const SizedBox(height: 12),
              PondOutlineButton(
                key: const ValueKey(WidgetKeys.hfEnd),
                label: 'quiz.hf_end'.tr(),
                color: onWater,
                onPressed: onEnd,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The verdict, for a moment: the session goes on by itself.
class HandsFreeVerdict extends StatelessWidget {
  const HandsFreeVerdict({super.key, required this.quiz, required this.onQuit});

  final QuizState quiz;
  final VoidCallback onQuit;

  @override
  Widget build(BuildContext context) {
    final correct = quiz.answerState == QuizAnswerState.correct;
    return StudyPage(
      quiz: quiz,
      onQuit: onQuit,
      child: Padding(
        padding: StudySheet.padding,
        child: SizedBox.expand(
          child: SpokenVerdictCard(
            verdict: StudyVerdict(
              card: quiz.currentCard!,
              correct: correct,
              label: (correct ? 'quiz.feedback_correct' : 'quiz.feedback_wrong')
                  .tr(),
              // The learner has just said it.
              showAnswer: !correct,
              noteColor: PondPalette.ink,
              far: true,
            ),
          ),
        ),
      ),
    );
  }
}

/// Nothing can listen to this card (VOICE-06, VOICE-20): why, and the text
/// input. The session goes on by itself afterwards.
class HandsFreeKeyboard extends StatelessWidget {
  const HandsFreeKeyboard({
    super.key,
    required this.quiz,
    required this.reason,
    required this.modelStatus,
    required this.onQuit,
    required this.onSubmit,
    required this.onSkip,
  });

  final QuizState quiz;
  final String? reason;

  /// The installation of the speech model, on paper.
  final Widget modelStatus;
  final VoidCallback onQuit;
  final ValueChanged<String> onSubmit;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final card = quiz.currentCard!;
    return StudyPage(
      quiz: quiz,
      onQuit: onQuit,
      child: WrittenAnswer(
        key: ValueKey(quiz.currentIndex),
        question: [
          ...writtenQuestion(card),
          if (reason case final reason?)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  reason,
                  key: const ValueKey(WidgetKeys.speechUnavailable),
                  textAlign: TextAlign.center,
                  style: PondText.body.copyWith(
                    color: PondPalette.inkSecondary,
                  ),
                ),
              ),
            ),
          const SizedBox(height: 12),
          modelStatus,
          PondLink(
            key: const ValueKey(WidgetKeys.hfSkip),
            label: 'quiz.hf_skip'.tr(),
            onPressed: onSkip,
          ),
        ],
        answerLang: card.direction.answerLang,
        inputKey: WidgetKeys.voiceInput,
        validateKey: WidgetKeys.voiceValidate,
        onSubmit: onSubmit,
        cardBuilder: (content) => DecoratedBox(
          decoration: pondPaper(PondPalette.of(context).paper),
          child: content,
        ),
      ),
    );
  }
}
