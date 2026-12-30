import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/languages.dart' show uiLocaleCode;
import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/widget_keys.dart';
import '../../../domain/entities/script_course.dart';
import '../../widgets/pond_card.dart';

/// The letters of some [groups] of Level 0 with their romanisation: one group,
/// or all of them for the hangul table.
Future<void> showScriptLetters(
  BuildContext context, {
  required String title,
  required List<ScriptCluster> groups,
}) => showPondSheet<void>(
  context,
  title: title,
  builder: (context) => Column(
    key: const ValueKey(WidgetKeys.scriptLettersSheet),
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (groups.length > 1)
        Text(
          'script.intro'.tr(),
          style: PondText.body.copyWith(color: PondPalette.inkSecondary),
        ),
      for (final group in groups) ...[
        const SizedBox(height: 16),
        if (groups.length > 1)
          Semantics(
            header: true,
            child: Text(
              group.title(uiLocaleCode(context)),
              style: PondText.title.copyWith(color: PondPalette.ink),
            ),
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 12,
          children: [
            for (final letter in group.letters)
              MergeSemantics(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 48),
                  child: Column(
                    children: [
                      Text(
                        letter.glyph,
                        style: PondText.koreanHeadline.copyWith(
                          color: PondPalette.ink,
                        ),
                      ),
                      Text(
                        letter.romanization,
                        style: PondText.body.copyWith(
                          color: PondPalette.inkSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    ],
  ),
);
