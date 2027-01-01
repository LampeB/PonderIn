import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/languages.dart';
import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/widget_keys.dart';
import '../../providers/profile/first_launch_provider.dart';
import '../../providers/script/script_provider.dart';
import '../../providers/settings/default_pair_provider.dart';
import '../../widgets/opening_page.dart';
import '../../widgets/pair_sheet.dart';
import '../../widgets/pond_card.dart';

/// The very first launch (OFF-01 to OFF-03): the two languages, one button. No
/// account is asked for, nor mentioned.
class FirstLaunchScreen extends ConsumerWidget {
  const FirstLaunchScreen({super.key});

  /// Back to the opening, which prepares the lists of the pair and then opens
  /// the app.
  Future<void> _start(BuildContext context, WidgetRef ref) async {
    await ref.read(firstLaunchProvider.notifier).finish();
    if (context.mounted) context.go('/splash?start=true');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (spoken, learnt) = ref.watch(defaultPairProvider);
    return OpeningPage(
      screenKey: WidgetKeys.screenFirstLaunch,
      sentence: 'first_launch.sentence'.tr(),
      children: [
        PondCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Language(label: 'first_launch.speak'.tr(), code: spoken),
              const SizedBox(height: 12),
              _Language(label: 'first_launch.learn'.tr(), code: learnt),
              PondLink(
                key: const ValueKey(WidgetKeys.firstLaunchPair),
                label: 'first_launch.change'.tr(),
                onPressed: () => showPairSheet(context, ref),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        PondMainButton(
          key: const ValueKey(WidgetKeys.firstLaunchStart),
          label: 'v3.start'.tr(),
          onPressed: () => _start(context, ref),
        ),
        if (scriptCourseLangs.contains(learnt)) ...[
          const SizedBox(height: 8),
          Text(
            'first_launch.alphabet'.tr(),
            textAlign: TextAlign.center,
            style: PondText.caption.copyWith(
              color: PondPalette.of(context).onWater,
            ),
          ),
        ],
      ],
    );
  }
}

class _Language extends StatelessWidget {
  const _Language({required this.label, required this.code});

  final String label;
  final String code;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PondLabel(label),
        const SizedBox(height: 4),
        Text(
          Languages.autonym(code),
          style:
              (Languages.usesHangul(code)
                      ? PondText.koreanTitle
                      : PondText.title)
                  .copyWith(color: PondPalette.ink),
        ),
      ],
    ),
  );
}
