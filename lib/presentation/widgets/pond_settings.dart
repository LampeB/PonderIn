import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/pond_palette.dart';
import '../../core/theme/pond_text.dart';
import 'hangul_text.dart';
import 'pond_card.dart';
import 'pond_water.dart';
import 'scroll_affordance.dart';

/// A page opened from Me: the way back, a title, then its content.
class PondSubpage extends StatelessWidget {
  const PondSubpage({
    super.key,
    required this.screenKey,
    required this.title,
    required this.slivers,
  });

  final String screenKey;
  final String title;
  final List<Widget> slivers;

  @override
  Widget build(BuildContext context) {
    final onWater = PondPalette.of(context).onWater;
    return PondWater(
      child: Scaffold(
        key: ValueKey(screenKey),
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                child: PondTouch(
                  child: IconButton(
                    tooltip: 'common.back'.tr(),
                    color: onWater,
                    icon: const Icon(Icons.arrow_back_rounded),
                    // Opened by its address, it has nothing to go back to.
                    onPressed: () => context.canPop()
                        ? context.pop()
                        : context.go('/profile'),
                  ),
                ),
              ),
              Expanded(
                child: ScrollAffordance.slivers(
                  hint: 'v3.scroll_hint'.tr(),
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  slivers: [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                        child: Semantics(
                          header: true,
                          child: Text(
                            title,
                            style: PondText.display.copyWith(color: onWater),
                          ),
                        ),
                      ),
                    ),
                    ...slivers,
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A row of a paper card that opens something: its name, what is chosen now or
/// a line that says more, and the round arrow.
class PondSettingRow extends StatelessWidget {
  const PondSettingRow({
    super.key,
    required this.label,
    required this.onTap,
    this.value,
    this.detail,
  });

  final String label;
  final String? value;
  final String? detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name = Text(
      label,
      style: PondText.body.copyWith(color: PondPalette.ink),
    );
    return MergeSemantics(
      child: PondInk(
        color: PondPalette.ink,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final narrow = isTooNarrow(
                context,
                constraints.maxWidth,
                needed: 300,
              );
              final chosen = value == null
                  ? null
                  : HangulText(
                      value!,
                      style: PondText.button,
                      textAlign: narrow ? TextAlign.start : TextAlign.end,
                    );
              return Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        name,
                        if (detail case final detail?)
                          Text(
                            detail,
                            style: PondText.caption.copyWith(
                              color: PondPalette.inkSecondary,
                            ),
                          ),
                        if (narrow) ?chosen,
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  if (!narrow && chosen != null) ...[
                    chosen,
                    const SizedBox(width: 12),
                  ],
                  const PondArrow(onPaper: true),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// A row of a paper card that is on or off.
class PondSwitchRow extends StatelessWidget {
  const PondSwitchRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.detail,
  });

  final String label;
  final String? detail;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    value: value,
    onChanged: onChanged,
    contentPadding: EdgeInsets.zero,
    activeThumbColor: PondPalette.onAction,
    activeTrackColor: PondPalette.action,
    inactiveThumbColor: PondPalette.inkSecondary,
    inactiveTrackColor: PondPalette.innerPaper,
    trackOutlineColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.selected)
          ? PondPalette.action
          : PondPalette.inkSecondary,
    ),
    title: Text(label, style: PondText.body.copyWith(color: PondPalette.ink)),
    subtitle: detail == null
        ? null
        : Text(
            detail!,
            style: PondText.caption.copyWith(color: PondPalette.inkSecondary),
          ),
  );
}

/// One setting on paper with its few choices side by side, wrapped when they do
/// not fit one line. [note] says where the choice stands.
class PondChipSetting<T> extends StatelessWidget {
  const PondChipSetting({
    super.key,
    required this.label,
    required this.choices,
    required this.selected,
    required this.onSelected,
    this.note,
  });

  final String label;
  final Map<T, String> choices;
  final T? selected;
  final ValueChanged<T> onSelected;
  final Widget? note;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: PondText.body.copyWith(color: PondPalette.ink)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final MapEntry(:key, :value) in choices.entries)
              PondChip(
                label: value,
                selected: key == selected,
                onTap: () => onSelected(key),
              ),
          ],
        ),
        ?note,
      ],
    ),
  );
}

/// A paper card of settings, under its name.
class PondSettingCard extends StatelessWidget {
  const PondSettingCard({
    super.key,
    required this.label,
    required this.children,
  });

  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => PondCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: PondLabel(label)),
        const SizedBox(height: 4),
        ...children,
      ],
    ),
  );
}
