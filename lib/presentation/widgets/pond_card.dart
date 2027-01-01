import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../core/theme/pond_palette.dart';
import '../../core/theme/pond_radii.dart';
import '../../core/theme/pond_text.dart';
import 'hangul_text.dart';
import 'pond_water.dart';
import 'scroll_affordance.dart';

/// Whether texts that need [needed] pixels side by side at the normal text size
/// have less than that in [width] at the size of the learner. They then go one
/// under the other, so that no word is cut.
bool isTooNarrow(
  BuildContext context,
  double width, {
  required double needed,
}) => width < needed * MediaQuery.textScalerOf(context).scale(16) / 16;

/// The headline of a name chosen by the learner: smaller with large text, so
/// that a long word is not cut on a small phone.
TextStyle nameHeadline(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(16) >= 24
    ? PondText.title
    : PondText.headline;

/// The look of a paper card or sheet laid on the water.
BoxDecoration pondPaper(Color paper) => BoxDecoration(
  color: paper,
  borderRadius: const BorderRadius.all(PondRadii.card),
  border: Border.all(color: PondPalette.ink.withValues(alpha: .12)),
  boxShadow: const [
    BoxShadow(color: Color(0x33000000), blurRadius: 12, offset: Offset(0, 4)),
  ],
);

/// The elements of a screen on the pond (docs/design/charte-etang.md, "Five
/// layout rules"). Every one that can be tapped sends the rings of the water,
/// is at least 48 dp high and can be reached with a keyboard.
///
/// A paper card. The large card of a screen, and only it, is [tilted].
class PondCard extends StatelessWidget {
  const PondCard({super.key, required this.child, this.tilted = false});

  final Widget child;
  final bool tilted;

  static const _tilt = -0.6 / 360;

  @override
  Widget build(BuildContext context) {
    final card = PondTouch(
      child: DecoratedBox(
        decoration: pondPaper(PondPalette.of(context).paper),
        child: Material(
          type: MaterialType.transparency,
          child: Padding(padding: const EdgeInsets.all(16), child: child),
        ),
      ),
    );
    return tilted
        ? RotationTransition(
            turns: const AlwaysStoppedAnimation(_tilt),
            child: card,
          )
        : card;
  }
}

/// A quiet card: an outline on the water, no paper.
class PondQuietCard extends StatelessWidget {
  const PondQuietCard({super.key, required this.child, required this.onTap});

  final Widget child;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final onWater = PondPalette.of(context).onWater;
    return PondTouch(
      child: Material(
        type: MaterialType.transparency,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.all(PondRadii.card),
          side: BorderSide(color: onWater.withValues(alpha: .4)),
        ),
        clipBehavior: Clip.antiAlias,
        child: PondInk(
          color: onWater,
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.all(16), child: child),
        ),
      ),
    );
  }
}

/// A plain row on the water.
class PondRow extends StatelessWidget {
  const PondRow({super.key, required this.child, required this.onTap});

  final Widget child;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => PondTouch(
    child: Material(
      type: MaterialType.transparency,
      child: PondInk(
        color: PondPalette.of(context).onWater,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: child,
        ),
      ),
    ),
  );
}

/// An area that answers a tap, with the marks of touch and keyboard focus in
/// the [color] of the text around it.
class PondInk extends StatelessWidget {
  const PondInk({
    super.key,
    required this.color,
    required this.onTap,
    required this.child,
  });

  final Color color;

  /// Null: the area is closed for now.
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onTap != null,
    child: InkWell(
      onTap: onTap,
      borderRadius: const BorderRadius.all(PondRadii.button),
      focusColor: color.withValues(alpha: .18),
      hoverColor: color.withValues(alpha: .06),
      highlightColor: color.withValues(alpha: .08),
      splashColor: color.withValues(alpha: .08),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: child,
      ),
    ),
  );
}

/// The round arrow at the end of a card or row that opens something.
class PondArrow extends StatelessWidget {
  const PondArrow({super.key, this.onPaper = false});

  final bool onPaper;

  @override
  Widget build(BuildContext context) {
    final color = onPaper ? PondPalette.link : PondPalette.of(context).label;
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: color, width: 1.5),
      ),
      child: Icon(Icons.chevron_right_rounded, size: 20, color: color),
    );
  }
}

/// The name of a part of a card, in small capitals.
class PondLabel extends StatelessWidget {
  const PondLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: PondText.label.copyWith(color: PondPalette.action));
}

/// The one main button of a screen.
class PondMainButton extends StatelessWidget {
  const PondMainButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.autofocus = false,
    this.large = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool autofocus;

  /// To be found and read from afar, hands-free.
  final bool large;

  @override
  Widget build(BuildContext context) => PondTouch(
    child: FilledButton(
      autofocus: autofocus,
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: PondPalette.action,
        foregroundColor: PondPalette.onAction,
        disabledBackgroundColor: PondPalette.innerPaper,
        disabledForegroundColor: PondPalette.inkSecondary,
        minimumSize: Size.fromHeight(large ? 88 : 52),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(PondRadii.button),
        ),
        textStyle: large
            ? PondText.button.copyWith(fontSize: PondText.title.fontSize)
            : PondText.button,
      ),
      child: switch (icon) {
        null => Text(label, textAlign: TextAlign.center),
        final icon => Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 20),
            const SizedBox(width: 8),
            Flexible(child: Text(label, textAlign: TextAlign.center)),
          ],
        ),
      },
    ),
  );
}

/// Another button of a screen: an outline on the water, in [color].
class PondOutlineButton extends StatelessWidget {
  const PondOutlineButton({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.onPressed,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => PondTouch(
    child: OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color, width: 1.5),
        minimumSize: const Size.fromHeight(52),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(PondRadii.button),
        ),
        textStyle: PondText.button,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon case final icon?) ...[
            Icon(icon, size: 20),
            const SizedBox(width: 8),
          ],
          Flexible(child: Text(label, textAlign: TextAlign.center)),
        ],
      ),
    ),
  );
}

/// Two buttons side by side, or one under the other when their texts, which
/// need [needed] pixels at the normal size, have less.
class PondButtonPair extends StatelessWidget {
  const PondButtonPair({
    super.key,
    required this.first,
    required this.second,
    this.needed = 240,
  });

  final Widget first;
  final Widget second;
  final double needed;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        isTooNarrow(context, constraints.maxWidth, needed: needed)
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [first, const SizedBox(height: 8), second],
          )
        : Row(
            children: [
              Expanded(child: first),
              const SizedBox(width: 12),
              Expanded(child: second),
            ],
          ),
  );
}

/// An underlined word that can be tapped, on paper or [onWater].
class PondLink extends StatelessWidget {
  const PondLink({
    super.key,
    required this.label,
    required this.onPressed,
    this.onWater = false,
  });

  final String label;
  final VoidCallback onPressed;
  final bool onWater;

  @override
  Widget build(BuildContext context) {
    final color = onWater ? PondPalette.of(context).onWater : PondPalette.link;
    return PondTouch(
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: color,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 4),
          textStyle: PondText.button.copyWith(
            decoration: TextDecoration.underline,
          ),
        ),
        child: Text(label),
      ),
    );
  }
}

/// A reading that is not there: [loading], or failed and read again with
/// [onRetry], under the key [retryKey].
class PondReading extends StatelessWidget {
  const PondReading({
    super.key,
    required this.loading,
    required this.message,
    required this.onRetry,
    this.retryKey,
    this.onWater = false,
  });

  final bool loading;
  final String message;
  final VoidCallback onRetry;
  final Key? retryKey;
  final bool onWater;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        liveRegion: true,
        child: Text(
          message,
          style: PondText.body.copyWith(
            color: onWater
                ? PondPalette.of(context).onWater
                : PondPalette.inkSecondary,
          ),
        ),
      ),
      if (!loading)
        PondLink(
          key: retryKey,
          label: 'common.retry'.tr(),
          onPressed: onRetry,
          onWater: onWater,
        ),
    ],
  );
}

/// One choice among several, on paper: a round mark, a name, a hint. Without
/// [onTap] it cannot be chosen, and its [hint] says why.
class PondChoice extends StatelessWidget {
  const PondChoice({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.hint,
    this.spokenLabel,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final String? hint;

  /// Read by a screen reader in place of [label].
  final String? spokenLabel;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: PondInk(
        color: PondPalette.ink,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 24,
                color: selected ? PondPalette.action : PondPalette.inkSecondary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    HangulText(
                      label,
                      spokenLabel: spokenLabel,
                      style: PondText.button,
                      color: onTap == null
                          ? PondPalette.inkSecondary
                          : PondPalette.ink,
                    ),
                    if (hint case final hint?)
                      Text(
                        hint,
                        style: PondText.caption.copyWith(
                          color: PondPalette.inkSecondary,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// One short choice among several side by side, on paper: filled when
/// [selected].
class PondChip extends StatelessWidget {
  const PondChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: Material(
        color: selected ? PondPalette.ink : Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(PondRadii.button),
          side: BorderSide(color: PondPalette.inkSecondary),
        ),
        child: PondInk(
          color: selected ? PondPalette.innerPaper : PondPalette.ink,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(
                label,
                style: PondText.button.copyWith(
                  color: selected ? PondPalette.innerPaper : PondPalette.ink,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _SheetHeader extends StatelessWidget {
  const _SheetHeader({required this.title, this.style});

  final String title;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final heading = Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Semantics(
        header: true,
        child: HangulText(title, style: style ?? PondText.headline),
      ),
    );
    final close = IconButton(
      tooltip: 'common.close'.tr(),
      color: PondPalette.ink,
      onPressed: () => Navigator.pop(context),
      icon: const Icon(Icons.close_rounded),
    );
    // A large title takes the whole width: beside the button, its long words
    // would be cut on a small phone.
    return MediaQuery.textScalerOf(context).scale(16) >= 24
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(alignment: AlignmentDirectional.centerEnd, child: close),
              heading,
            ],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: heading),
              close,
            ],
          );
  }
}

/// Opens a sheet of paper over the pond. Its content scrolls. [titleStyle]
/// replaces the serif of the titles, for a sentence in Korean.
Future<T?> showPondSheet<T>(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
  TextStyle? titleStyle,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  backgroundColor: PondPalette.of(context).paper,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: PondRadii.sheet),
  ),
  builder: (context) => SafeArea(
    top: false,
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .85,
      ),
      child: ScrollAffordance(
        hint: 'v3.scroll_hint'.tr(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SheetHeader(title: title, style: titleStyle),
            const SizedBox(height: 8),
            builder(context),
          ],
        ),
      ),
    ),
  ),
);
