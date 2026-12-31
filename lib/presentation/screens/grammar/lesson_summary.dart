import 'dart:math' as math;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/languages.dart' show uiLocaleCode;
import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/widget_keys.dart';
import '../../../domain/entities/grammar_rule.dart';
import '../../widgets/pond_card.dart';

/// A text of a lesson, on paper. Its Hangul is in the Korean serif and never
/// under 20, whatever the size of the words around it (charter, "Type").
class LessonText extends StatelessWidget {
  const LessonText(
    this.text, {
    super.key,
    required this.style,
    this.color = PondPalette.ink,
  });

  final String text;
  final TextStyle style;
  final Color color;

  static const _letters = '[가-힣ㄱ-ㆎᄀ-ᇿ]+';
  static final _hangul = RegExp('$_letters(?:[ /,.?!]+$_letters)*[.?!]?');

  static bool hasHangul(String text) => _hangul.hasMatch(text);

  @override
  Widget build(BuildContext context) {
    final korean = PondText.koreanTitle;
    final hangul = korean.copyWith(
      fontSize: math.max(korean.fontSize!, style.fontSize!),
    );
    final spans = <TextSpan>[];
    text.splitMapJoin(
      _hangul,
      onMatch: (match) {
        spans.add(TextSpan(text: match[0], style: hangul));
        return '';
      },
      onNonMatch: (other) {
        spans.add(TextSpan(text: other));
        return '';
      },
    );
    return Text.rich(
      TextSpan(children: spans),
      style: style.copyWith(color: color),
    );
  }
}

/// A sentence in the studied language, then its translation.
class LessonSentence extends StatelessWidget {
  const LessonSentence({
    super.key,
    required this.target,
    required this.translation,
  });

  final String target;
  final String translation;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      LessonText(target, style: PondText.title),
      const SizedBox(height: 4),
      LessonText(
        translation,
        style: PondText.body,
        color: PondPalette.inkSecondary,
      ),
    ],
  );
}

/// Opens the summary of a lesson over the current screen: the whole rule, the
/// forms of its particles and its examples, explained in [base].
Future<void> showLessonSummary(
  BuildContext context, {
  required GrammarRule rule,
  required String base,
}) => showPondSheet<void>(
  context,
  title: rule.title(uiLocaleCode(context)),
  builder: (_) => Column(
    key: const ValueKey(WidgetKeys.lessonSummary),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (rule.mechanics case final ParticleMechanics particles
          when particles.variants.any((v) => v.afterVowel != v.afterConsonant))
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: _ParticleTable(particles.variants),
        ),
      LessonText(rule.explanation(base), style: PondText.body),
      if (rule.workedExamples.isNotEmpty) ...[
        const SizedBox(height: 24),
        Semantics(
          header: true,
          child: Text(
            'grammar.lesson.examples'.tr(),
            style: PondText.title.copyWith(color: PondPalette.ink),
          ),
        ),
        for (final example in rule.workedExamples) ...[
          const SizedBox(height: 12),
          LessonSentence(
            target: example.target,
            translation: example.translation(base),
          ),
        ],
      ],
    ],
  ),
);

/// The form of each particle after a vowel and after a consonant.
class _ParticleTable extends StatelessWidget {
  const _ParticleTable(this.variants);

  final List<ParticleVariant> variants;

  @override
  Widget build(BuildContext context) {
    // A rule on one particle has no name to give it.
    final named = variants.length > 1;
    Widget cell(Widget child) =>
        Padding(padding: const EdgeInsets.all(8), child: child);
    Widget heading(String key) => cell(
      Text(
        key.tr(),
        style: PondText.caption.copyWith(color: PondPalette.inkSecondary),
      ),
    );
    Widget form(String text) =>
        cell(LessonText(text, style: PondText.koreanHeadline));

    return Table(
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      border: TableBorder(
        horizontalInside: BorderSide(
          color: PondPalette.ink.withValues(alpha: .12),
        ),
      ),
      children: [
        TableRow(
          children: [
            if (named) heading('lesson.particle'),
            heading('lesson.after_vowel'),
            heading('lesson.after_consonant'),
          ],
        ),
        for (final variant in variants)
          TableRow(
            children: [
              if (named)
                cell(
                  Text(
                    'grammar.hint.${variant.key}'.tr(),
                    style: PondText.button.copyWith(color: PondPalette.ink),
                  ),
                ),
              form(variant.afterVowel),
              form(variant.afterConsonant),
            ],
          ),
      ],
    );
  }
}
