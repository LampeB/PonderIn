import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/languages.dart' show uiLocaleCode;
import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/widget_keys.dart';
import '../../../domain/entities/grammar_rule.dart';
import '../../widgets/hangul_text.dart';
import '../../widgets/pond_card.dart';

/// Whether texts that need [needed] pixels side by side at the normal text size
/// have less than that in [width] at the size of the learner. They then go one
/// under the other, so that no word is cut.
bool isTooNarrow(
  BuildContext context,
  double width, {
  required double needed,
}) => width < needed * MediaQuery.textScalerOf(context).scale(16) / 16;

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
      HangulText(target, style: PondText.title),
      const SizedBox(height: 4),
      HangulText(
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
      HangulText(rule.explanation(base), style: PondText.body),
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
        cell(HangulText(text, style: PondText.koreanHeadline));
    Widget name(ParticleVariant variant) => cell(
      Text(
        'grammar.hint.${variant.key}'.tr(),
        style: PondText.button.copyWith(color: PondPalette.ink),
      ),
    );

    final stacked = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final variant in variants) ...[
          if (named) name(variant),
          for (final (key, text) in [
            ('lesson.after_vowel', variant.afterVowel),
            ('lesson.after_consonant', variant.afterConsonant),
          ])
            Row(
              children: [
                Expanded(child: heading(key)),
                form(text),
              ],
            ),
        ],
      ],
    );
    final table = Table(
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
              if (named) name(variant),
              form(variant.afterVowel),
              form(variant.afterConsonant),
            ],
          ),
      ],
    );
    // Three columns of words like "consonne", with their margins.
    return LayoutBuilder(
      builder: (context, constraints) =>
          isTooNarrow(context, constraints.maxWidth, needed: 255)
          ? stacked
          : table,
    );
  }
}
