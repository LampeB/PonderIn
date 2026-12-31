import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../../core/theme/pond_palette.dart';
import 'pond_card.dart';
import 'pond_water.dart';

/// The stack of cards of a quiz (docs/design/charte-etang.md, "Screens"). Each
/// card lies a little askew and keeps its place when the one above leaves.
///
/// The caller turns, grades and changes the cards: this widget only draws them.
class PondCardStack extends StatelessWidget {
  const PondCardStack({
    super.key,
    required this.index,
    required this.total,
    required this.child,
    this.drag = 0,
    this.leaving,
  });

  /// Place in the session of the card on top, from 0.
  final int index;
  final int total;

  /// What the card on top shows, on an opaque background of its own.
  final Widget child;

  /// How far the finger has moved the card, from -1 to 1 card width.
  final double drag;

  /// Side to which the card on top leaves: -1 left, 1 right.
  final int? leaving;

  /// Tilt in degrees, then offset, of the cards of a session.
  static const _places = [
    (-1.4, Offset(-2, 1)),
    (2.2, Offset(4, -3)),
    (-2.6, Offset(-4, 4)),
    (1.2, Offset(3, 3)),
    (-.8, Offset(-5, -2)),
    (2.7, Offset(1, -4)),
    (-2, Offset(5, 2)),
  ];
  static const _cardsUnder = 3;

  /// How long a card takes to leave.
  static Duration leaveTime(BuildContext context) => Duration(
    milliseconds: MediaQuery.disableAnimationsOf(context) ? 200 : 460,
  );

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final last = math.min(index + _cardsUnder, total - 1);
    return Stack(
      clipBehavior: Clip.none,
      fit: StackFit.expand,
      children: [
        for (var i = last; i > index; i--)
          _placed(
            i,
            DecoratedBox(decoration: pondPaper(PondPalette.of(context).paper)),
          ),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return TweenAnimationBuilder<double>(
              key: ValueKey(index),
              tween: Tween(end: leaving == null ? 0 : 1),
              duration: leaveTime(context),
              curve: still ? Curves.linear : Curves.easeInCubic,
              builder: (context, gone, child) {
                final side = leaving ?? 0;
                // Under reduced motion the card fades where it is.
                final moved = still ? 0.0 : gone;
                return Opacity(
                  opacity: still ? 1 - gone : 1,
                  child: _placed(
                    index,
                    child!,
                    offset: Offset(
                      lerpDouble(drag, side * 1.4, moved)! * width,
                      -30 * moved,
                    ),
                    turn: lerpDouble(drag * 4, side * 18, moved)!,
                  ),
                );
              },
              child: PondTouch(
                child: DecoratedBox(
                  decoration: pondPaper(PondPalette.of(context).paper),
                  child: child,
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _placed(
    int i,
    Widget child, {
    Offset offset = Offset.zero,
    double turn = 0,
  }) {
    final (tilt, place) = _places[i % _places.length];
    return Transform.translate(
      offset: place + offset,
      child: Transform.rotate(
        angle: (tilt + turn) * math.pi / 180,
        child: child,
      ),
    );
  }
}
