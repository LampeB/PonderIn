import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/pond_palette.dart';
import '../../widgets/pond_water.dart';

/// The leaves of the Pond (docs/design/charte-etang.md). Colour is never the
/// only sign of the state, each has its own mark:
/// - a known word is a green leaf with a tick, a word to study a plain brown
///   leaf;
/// - a known rule carries an open lotus, a rule to study a closed bud.
enum PadKind { word, rule }

/// One leaf that can be touched. It fills the cell it is given; the leaf lies
/// somewhere in it, always at the same place for the same [index].
class PondPad extends StatelessWidget {
  const PondPad({
    super.key,
    required this.kind,
    required this.known,
    required this.index,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final PadKind kind;
  final bool known;
  final int index;

  /// Read by a screen reader: the name of the leaf and its state.
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = PondPalette.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: PondTouch(
        child: PondSway(
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              customBorder: const CircleBorder(),
              focusColor: palette.onWater.withValues(alpha: .3),
              child: CustomPaint(
                painter: PadPainter(
                  kind: kind,
                  known: known,
                  palette: palette,
                  index: index,
                  selected: selected,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The same leaf, small and still, beside the figure of its state.
class PondPadSign extends StatelessWidget {
  const PondPadSign({super.key, required this.kind, required this.known});

  final PadKind kind;
  final bool known;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size.square(28),
    painter: PadPainter(
      kind: kind,
      known: known,
      palette: PondPalette.of(context),
    ),
  );
}

class PadPainter extends CustomPainter {
  const PadPainter({
    required this.kind,
    required this.known,
    required this.palette,
    this.index,
    this.selected = false,
  });

  final PadKind kind;
  final bool known;
  final PondPalette palette;

  /// Null: a sign, which fills its room without any drift.
  final int? index;
  final bool selected;

  /// Room kept around a leaf for the ring of the one touched last.
  static const _margin = 4.0;

  @override
  void paint(Canvas canvas, Size size) {
    final index = this.index;
    final room = size.shortestSide / 2 - _margin;
    var radius = size.shortestSide / 2 - 1;
    var center = size.center(Offset.zero);
    var turn = -.6;
    if (index != null) {
      // The same drift at each visit.
      final random = math.Random(index * 7919 + kind.index);
      radius = room * (.76 + .2 * random.nextDouble());
      double drift(double side) =>
          (side / 2 - _margin - radius) * (2 * random.nextDouble() - 1);
      center += Offset(drift(size.width), drift(size.height));
      turn = 2 * math.pi * random.nextDouble();
    }
    final leaves = known ? PondPalette.knownLeaves : PondPalette.toStudyLeaves;
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeJoin = StrokeJoin.round
      ..color = palette.onWater;

    canvas
      ..save()
      ..translate(center.dx, center.dy);
    if (selected) {
      canvas.drawCircle(
        Offset.zero,
        radius + _margin - 1.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = palette.label,
      );
    }
    canvas
      ..save()
      ..rotate(turn);
    final leaf = _leaf(radius);
    canvas
      ..drawPath(leaf, Paint()..color = leaves[(index ?? 0) % leaves.length])
      ..drawPath(leaf, edge)
      ..restore();
    switch ((kind, known)) {
      case (PadKind.rule, true):
        _lotus(canvas, radius * .62);
      case (PadKind.rule, false):
        _bud(canvas, radius * .5);
      case (PadKind.word, true):
        _tick(canvas, radius * .4);
      case (PadKind.word, false):
    }
    canvas.restore();
  }

  /// A round leaf with its notch, which stops before the marks of the middle.
  static Path _leaf(double radius) {
    const notch = .5;
    return Path()
      ..moveTo(radius * .55, 0)
      ..arcTo(
        Rect.fromCircle(center: Offset.zero, radius: radius),
        notch / 2,
        2 * math.pi - notch,
        false,
      )
      ..close();
  }

  /// The tick of the lists and of the Path, upright in the middle of the leaf.
  static void _tick(Canvas canvas, double reach) => canvas.drawPath(
    Path()
      ..moveTo(-reach, 0)
      ..lineTo(-reach * .3, reach * .7)
      ..lineTo(reach, -reach * .7),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = PondPalette.ink,
  );

  static final _petal = Paint()..color = PondPalette.lotus;
  static final _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.2
    ..strokeJoin = StrokeJoin.round
    ..color = PondPalette.ink;

  /// A petal of [length], from the origin upwards.
  static Path _petalPath(double length, double width) => Path()
    ..quadraticBezierTo(-width, -length * .55, 0, -length)
    ..quadraticBezierTo(width, -length * .55, 0, 0)
    ..close();

  void _lotus(Canvas canvas, double radius) {
    for (final (count, length, shift) in [(8, 1.0, .0), (6, .62, .5)]) {
      final petal = _petalPath(radius * length, radius * .42 * length);
      for (var i = 0; i < count; i++) {
        canvas
          ..save()
          ..rotate(2 * math.pi * (i + shift) / count)
          ..drawPath(petal, _petal)
          ..drawPath(petal, _line)
          ..restore();
      }
    }
    canvas.drawCircle(
      Offset.zero,
      radius * .16,
      Paint()..color = PondPalette.ink,
    );
  }

  void _bud(Canvas canvas, double radius) {
    canvas
      ..save()
      ..translate(0, radius);
    for (final angle in [-.38, .38, .0]) {
      final petal = _petalPath(radius * 2, radius * (angle == 0 ? .95 : .7));
      canvas
        ..save()
        ..rotate(angle)
        ..drawPath(petal, _petal)
        ..drawPath(petal, _line)
        ..restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(PadPainter old) =>
      old.kind != kind ||
      old.known != known ||
      old.index != index ||
      old.selected != selected ||
      old.palette != palette;
}
