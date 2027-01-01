import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/languages.dart';
import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/widget_keys.dart';
import '../../providers/quiz/quiz_provider.dart';
import '../pond_card.dart';
import '../scroll_affordance.dart';
import 'study_page.dart';

/// A question whose answer is typed: the written quiz, and the keyboard of the
/// spoken modes. [question] and the field share a card, above the button.
class WrittenAnswer extends StatefulWidget {
  const WrittenAnswer({
    super.key,
    required this.question,
    required this.answerLang,
    required this.inputKey,
    required this.validateKey,
    required this.onSubmit,
    this.cardBuilder,
  });

  final List<Widget> question;
  final String answerLang;
  final String inputKey;
  final String validateKey;

  /// Called with an answer that is never blank.
  final ValueChanged<String> onSubmit;

  /// Lays the content on its card, when there is room for a whole one. A plain
  /// card by default.
  final Widget Function(Widget content)? cardBuilder;

  @override
  State<WrittenAnswer> createState() => _WrittenAnswerState();
}

class _WrittenAnswerState extends State<WrittenAnswer> {
  final _answer = TextEditingController();

  /// Keeps the field and its keyboard when the layout changes around it.
  final _fieldKey = GlobalKey();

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

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      // The keyboard or a large text leaves no room for a whole card: the
      // margins and a little of the word, then the texts of the field (its
      // hint can take two lines) and of the button.
      final texts = MediaQuery.textScalerOf(context).scale(72);
      if (constraints.maxHeight < 184 + texts) {
        return _short(wide: constraints.maxWidth >= 420);
      }
      return StudyCardPage(
        card: (widget.cardBuilder ?? _paper)(
          Material(
            type: MaterialType.transparency,
            child: Column(
              children: [
                Expanded(
                  child: StudyCardContent(
                    key: const ValueKey(WidgetKeys.quizPrompt),
                    children: widget.question,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                  child: _field(),
                ),
              ],
            ),
          ),
        ),
        button: _validate(),
      );
    },
  );

  Widget _paper(Widget content) => DecoratedBox(
    decoration: pondPaper(PondPalette.of(context).paper),
    child: content,
  );

  /// Everything on one sheet that scrolls.
  Widget _short({required bool wide}) => ScrollAffordance(
    key: const ValueKey(WidgetKeys.quizPrompt),
    hint: 'v3.scroll_hint'.tr(),
    padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
    child: PondCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...widget.question,
          const SizedBox(height: 12),
          if (wide)
            Row(
              children: [
                Expanded(flex: 2, child: _field()),
                const SizedBox(width: 12),
                Expanded(child: _validate()),
              ],
            )
          else ...[
            _field(),
            const SizedBox(height: 16),
            _validate(),
          ],
        ],
      ),
    ),
  );

  Widget _validate() => PondMainButton(
    key: ValueKey(widget.validateKey),
    label: 'quiz.validate'.tr(),
    onPressed: _submit,
  );

  Widget _field() => KeyedSubtree(
    key: _fieldKey,
    child: AnswerField(
      key: ValueKey(widget.inputKey),
      controller: _answer,
      lang: widget.answerLang,
      autofocus: true,
      onSubmitted: _submit,
    ),
  );
}

/// Where an answer in [lang] is typed, on paper.
class AnswerField extends StatelessWidget {
  const AnswerField({
    super.key,
    required this.controller,
    required this.lang,
    required this.onSubmitted,
    this.onChanged,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String lang;
  final VoidCallback onSubmitted;
  final VoidCallback? onChanged;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    autofocus: autofocus,
    textAlign: TextAlign.center,
    textInputAction: TextInputAction.done,
    cursorColor: PondPalette.action,
    style:
        (Languages.usesHangul(lang)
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
    onChanged: (_) => onChanged?.call(),
    onSubmitted: (_) => onSubmitted(),
  );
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
