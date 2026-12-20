import 'package:flutter/material.dart';

/// Solid-fill card surface — white/95% on light, white/8% on dark.
/// No blur: BackdropFilter was removed for scroll and transition performance.
/// [onDark] defaults to null = auto-detect from the ambient theme.
/// With [onTap], the card is a button: announced as one by screen readers,
/// reachable with the keyboard's Tab key, and showing the ink of a tap or of
/// the focus over its fill (V1-11).
class FrostedBox extends StatelessWidget {
  const FrostedBox({
    super.key,
    required this.child,
    this.borderRadius,
    this.padding,
    this.borderOpacity = 0.18,
    this.onDark,
    this.onTap,
  });

  final Widget child;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;
  final double borderOpacity;
  final bool? onDark;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final effectiveDark =
        onDark ?? (Theme.of(context).brightness == Brightness.dark);
    final radius = borderRadius ?? BorderRadius.circular(16);
    final fill = effectiveDark
        ? const Color(0x14FFFFFF) // white / 8 %
        : const Color(0xF2FFFFFF); // white / 95 %
    final border = effectiveDark
        ? Color.fromRGBO(255, 255, 255, borderOpacity)
        : Color.fromRGBO(43, 38, 34, borderOpacity); // ink

    final decoration = BoxDecoration(
      color: fill,
      borderRadius: radius,
      border: Border.all(color: border, width: 1),
    );
    final tap = onTap;
    if (tap == null) {
      return Container(padding: padding, decoration: decoration, child: child);
    }
    // Ink paints the fill on the Material, so the splash and the focus
    // highlight show over it.
    return Semantics(
      button: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: tap,
          borderRadius: radius,
          child: Ink(padding: padding, decoration: decoration, child: child),
        ),
      ),
    );
  }
}

/// Pill-shaped chip / button label.
class FrostedPill extends StatelessWidget {
  const FrostedPill({
    super.key,
    required this.child,
    this.onDark,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
  });

  final Widget child;
  final bool? onDark;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return FrostedBox(
      borderRadius: BorderRadius.circular(999),
      padding: padding,
      onDark: onDark,
      child: child,
    );
  }
}
