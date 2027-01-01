import 'dart:async' show unawaited;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/languages.dart';
import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/utils/answer_validator.dart';
import '../../../core/utils/stt_debug_log.dart';
import '../../../core/widget_keys.dart';
import '../../../domain/entities/dive_word.dart';
import '../../../services/quiz_orchestration/audio_director.dart';
import '../../providers/audio/audio_provider.dart';
import '../../providers/quiz/dive_provider.dart';
import '../../widgets/hangul_text.dart';
import '../../widgets/pond_card.dart';
import '../../widgets/pond_water.dart';
import '../../widgets/scroll_affordance.dart';
import '../../widgets/study/study_page.dart';
import '../../widgets/study/written_answer.dart';

/// Dive (docs/design/charte-etang.md): the long format, one word at a time,
/// with its voice, a sentence, its recent mistakes and a written check. It is
/// not a session: nothing is graded.
class DiveScreen extends ConsumerStatefulWidget {
  const DiveScreen({super.key, required this.args});

  final DiveArgs args;

  @override
  ConsumerState<DiveScreen> createState() => _DiveScreenState();
}

class _DiveScreenState extends ConsumerState<DiveScreen>
    with WidgetsBindingObserver {
  var _index = 0;
  AudioDirector? _director;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _silence();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _silence();
  }

  void _silence() {
    final director = _director;
    if (director == null) return;
    unawaited(
      director.stop().catchError((Object error) {
        sttLog('[DIVE] stop failed: $error');
      }),
    );
  }

  void _listen(String text, {String? audioPath}) {
    final index = _index;
    final director = ref.read(audioDirectorProvider);
    _director = director;
    unawaited(
      director
          .speak(
            text,
            widget.args.pair.$2,
            audioPath: audioPath,
            keepGoing: () => mounted && _index == index,
          )
          .catchError((Object error) {
            sttLog('[DIVE] playback failed: $error');
          }),
    );
  }

  void _next() {
    _silence();
    setState(() => _index++);
  }

  void _surface() => context.canPop() ? context.pop() : context.go('/home');

  @override
  Widget build(BuildContext context) {
    final words = ref.watch(diveProvider(widget.args));
    final shown = words.valueOrNull ?? const [];
    final last = _index + 1 >= shown.length;
    return PondWater(
      deep: true,
      child: Scaffold(
        key: const ValueKey(WidgetKeys.screenDive),
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Header(index: _index, total: shown.length, onSurface: _surface),
              Expanded(
                child: shown.isEmpty
                    ? _noWord(words)
                    : _DiveWordPage(
                        key: ValueKey(shown[_index].id),
                        word: shown[_index],
                        targetLang: widget.args.pair.$2,
                        onListen: _listen,
                        button: PondMainButton(
                          key: const ValueKey(WidgetKeys.diveNext),
                          label: (last ? 'dive.surface' : 'dive.next').tr(),
                          onPressed: last ? _surface : _next,
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _noWord(AsyncValue<List<DiveWord>> words) => SingleChildScrollView(
    padding: const EdgeInsets.all(24),
    child: words.hasValue && !words.hasError
        ? Text(
            'dive.empty'.tr(),
            style: PondText.body.copyWith(
              color: PondPalette.of(context).onWater,
            ),
          )
        : PondReading(
            loading: words.isLoading,
            message:
                (words.isLoading ? 'dive.words_loading' : 'dive.words_error')
                    .tr(),
            onWater: true,
            retryKey: const ValueKey(WidgetKeys.diveRetry),
            onRetry: () => ref.invalidate(diveProvider(widget.args)),
          ),
  );
}

/// The way back up, and how far down the learner is.
class _Header extends StatelessWidget {
  const _Header({
    required this.index,
    required this.total,
    required this.onSurface,
  });

  final int index;

  /// 0 until the words are there.
  final int total;
  final VoidCallback onSurface;

  @override
  Widget build(BuildContext context) {
    // Only the colour of the texts is readable on this water.
    final onWater = PondPalette.of(context).onWater;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            children: [
              PondTouch(
                child: TextButton.icon(
                  key: const ValueKey(WidgetKeys.diveSurface),
                  onPressed: onSurface,
                  style: TextButton.styleFrom(
                    foregroundColor: onWater,
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    textStyle: PondText.button,
                  ),
                  icon: const Icon(Icons.arrow_upward_rounded, size: 20),
                  label: Text('dive.surface'.tr()),
                ),
              ),
              if (total > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      'dive.position'.tr(
                        namedArgs: {'n': '${index + 1}', 'total': '$total'},
                      ),
                      style: PondText.body.copyWith(color: onWater),
                    ),
                  ),
                ),
            ],
          ),
          if (total > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
              // The text above says it.
              child: ExcludeSemantics(
                child: LinearProgressIndicator(
                  value: (index + 1) / total,
                  minHeight: 4,
                  borderRadius: BorderRadius.circular(2),
                  color: onWater,
                  backgroundColor: onWater.withValues(alpha: .25),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DiveWordPage extends StatefulWidget {
  const _DiveWordPage({
    super.key,
    required this.word,
    required this.targetLang,
    required this.onListen,
    required this.button,
  });

  final DiveWord word;
  final String targetLang;
  final void Function(String text, {String? audioPath}) onListen;
  final Widget button;

  @override
  State<_DiveWordPage> createState() => _DiveWordPageState();
}

class _DiveWordPageState extends State<_DiveWordPage> {
  final _answer = TextEditingController();

  /// Whether the answer on display is right. Null: not checked.
  bool? _correct;

  @override
  void dispose() {
    _answer.dispose();
    super.dispose();
  }

  void _check() {
    if (_answer.text.trim().isEmpty) return;
    setState(
      () => _correct = AnswerValidator.validate(
        userAnswer: _answer.text,
        acceptedAnswers: widget.word.acceptedAnswers,
        langCode: widget.targetLang,
        typed: true,
      ).isCorrect,
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      // The button stays in reach, unless it would hide the word: with the
      // keyboard or a large text, it comes after the cards.
      final pinned =
          constraints.maxHeight >=
          360 * MediaQuery.textScalerOf(context).scale(16) / 16;
      return Column(
        children: [
          Expanded(
            child: ScrollAffordance(
              hint: 'v3.scroll_hint'.tr(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ..._cards(),
                  if (!pinned) ...[const SizedBox(height: 16), widget.button],
                ],
              ),
            ),
          ),
          if (pinned)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: widget.button,
            ),
        ],
      );
    },
  );

  List<Widget> _cards() {
    final word = widget.word;
    return [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Semantics(
          header: true,
          child: Text(
            'dive.title'.tr(),
            style: PondText.headline.copyWith(
              color: PondPalette.of(context).onWater,
            ),
          ),
        ),
      ),
      const SizedBox(height: 12),
      PondCard(
        child: Column(
          children: [
            StudyWord(
              word.target,
              korean: Languages.usesHangul(widget.targetLang),
            ),
            const SizedBox(height: 4),
            HangulText(
              word.base,
              style: PondText.button,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            StudyListen(
              key: const ValueKey(WidgetKeys.diveListen),
              onPressed: () => widget.onListen(
                word.acceptedAnswers.first,
                audioPath: word.audioPath,
              ),
            ),
            if (word.note case final note?) ...[
              const SizedBox(height: 12),
              _secondary(note, textAlign: TextAlign.center),
            ],
          ],
        ),
      ),
      if (word.example case final example?)
        _card('dive.example', [
          Row(
            children: [
              Expanded(child: HangulText(example, style: PondText.body)),
              IconButton(
                key: const ValueKey(WidgetKeys.diveListenExample),
                tooltip: 'dive.listen_example'.tr(),
                color: PondPalette.ink,
                onPressed: () => widget.onListen(example),
                icon: const Icon(Icons.volume_up_rounded),
              ),
            ],
          ),
          if (word.exampleTranslation case final translation?)
            _secondary(translation),
        ]),
      _card('dive.trail', [
        _secondary(switch (word) {
          DiveWord(asked: 0) => 'dive.not_asked'.tr(),
          DiveWord(missed: 0) => 'dive.no_mistake'.tr(),
          DiveWord(missed: 1) => 'dive.missed_one'.tr(),
          DiveWord(:final missed) => 'dive.missed'.tr(
            namedArgs: {'count': '$missed'},
          ),
        }),
      ]),
      _card('dive.check', [
        _secondary(
          'dive.write'.tr(
            namedArgs: {
              'word': word.base,
              'lang': 'lang.${widget.targetLang}'.tr(),
            },
          ),
        ),
        AnswerField(
          key: const ValueKey(WidgetKeys.diveInput),
          controller: _answer,
          lang: widget.targetLang,
          onSubmitted: _check,
          onChanged: () {
            if (_correct != null) setState(() => _correct = null);
          },
        ),
        if (_correct case final correct?) _verdict(correct: correct),
        const SizedBox(height: 12),
        PondOutlineButton(
          key: const ValueKey(WidgetKeys.diveCheck),
          label: 'quiz.validate'.tr(),
          color: PondPalette.ink,
          onPressed: _check,
        ),
      ]),
    ];
  }

  Widget _card(String title, List<Widget> children) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: PondCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              title.tr(),
              style: PondText.title.copyWith(color: PondPalette.ink),
            ),
          ),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    ),
  );

  Widget _secondary(String text, {TextAlign? textAlign}) => HangulText(
    text,
    style: PondText.body,
    color: PondPalette.inkSecondary,
    textAlign: textAlign,
  );

  Widget _verdict({required bool correct}) {
    final color = correct
        ? PondPalette.knownOnPaper
        : PondPalette.toStudyOnPaper;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        key: const ValueKey(WidgetKeys.diveVerdict),
        children: [
          Icon(
            correct ? Icons.check_rounded : Icons.close_rounded,
            color: color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(
                (correct ? 'quiz.typing_correct' : 'dive.wrong').tr(),
                style: PondText.button.copyWith(color: color),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
