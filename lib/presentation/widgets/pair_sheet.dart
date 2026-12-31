import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/languages.dart';
import '../../core/theme/pond_palette.dart';
import '../../core/theme/pond_text.dart';
import '../../core/widget_keys.dart';
import '../providers/settings/default_pair_provider.dart';
import 'pond_card.dart';

/// The languages of [pair], each in its own language.
String pairName((String, String) pair) =>
    '${Languages.autonym(pair.$1)} → ${Languages.autonym(pair.$2)}';

/// The sheet that chooses the language pair, from Today and from Me.
Future<void> showPairSheet(BuildContext context, WidgetRef ref) {
  final pair = ref.read(defaultPairProvider);
  return showPondSheet<void>(
    context,
    title: 'v3.current_pair'.tr(),
    builder: (sheetContext) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'v3.pair_path'.tr(),
          style: PondText.body.copyWith(color: PondPalette.inkSecondary),
        ),
        const SizedBox(height: 8),
        for (final option in guidedLearningPairs)
          PondChoice(
            key: ValueKey(WidgetKeys.homePair(option.$1, option.$2)),
            label: '${Languages.flagFor(option.$1)}  ${pairName(option)}',
            // Without the flag.
            spokenLabel: pairName(option),
            selected: option == pair,
            onTap: () {
              ref.read(defaultPairProvider.notifier).set(option.$1, option.$2);
              Navigator.pop(sheetContext);
            },
          ),
      ],
    ),
  );
}
