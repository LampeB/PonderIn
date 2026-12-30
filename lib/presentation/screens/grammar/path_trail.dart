import 'dart:math' as math;

import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';

import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/widget_keys.dart';
import '../../widgets/pond_water.dart';

/// What the leaf of a lesson shows. Each state has its own shape, colour is
/// never the only sign:
/// - [learnt]: a filled leaf with a tick;
/// - [started]: a filled leaf with its number;
/// - [ready], open but not started: a plain outline with its number;
/// - [closed]: a dashed outline with its number.
enum PadState { learnt, started, ready, closed }

/// One lesson of a [PathTrail].
class PathStep {
  const PathStep({
    required this.key,
    required this.id,
    required this.state,
    required this.open,
    required this.onTap,
    required this.card,
  });

  /// On the row of the pad and its card.
  final GlobalKey key;
  final String id;
  final PadState state;

  /// [card] is shown beside the pad.
  final bool open;
  final VoidCallback onTap;
  final Widget card;
}

/// The winding path of the lily pads of one level.
class PathTrail extends StatelessWidget {
  const PathTrail({super.key, required this.steps, required this.label});

  final List<PathStep> steps;

  /// The name a screen reader gives to the pad at an index.
  final String Function(int index) label;

  static const _pad = _LilyPad.size;
  static const _gap = 8.0;
  static const _between = 24.0;

  /// The narrowest card beside a pad, at the default text size. Narrower, the
  /// card goes under its pad.
  static const _minCard = 180.0;

  static double _center(int index, double width) =>
      ([.11, .24, .89, .76][index % 4] * width).clamp(
        _pad / 2,
        width - _pad / 2,
      );

  @override
  Widget build(BuildContext context) {
    final minCard = _minCard * MediaQuery.textScalerOf(context).scale(16) / 16;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, step) in steps.indexed)
              KeyedSubtree(
                key: step.key,
                child: CustomPaint(
                  painter: i + 1 == steps.length
                      ? null
                      : _TrailPainter(
                          from: _center(i, width),
                          to: _center(i + 1, width),
                          color: PondPalette.of(context).onWater,
                        ),
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: _between),
                    child: _step(i, step, width, minCard),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _step(int index, PathStep step, double width, double minCard) {
    final center = _center(index, width);
    final onLeft = center < width / 2;
    final outside = (onLeft ? center : width - center) - _pad / 2;
    final pad = _LilyPad(
      key: ValueKey(WidgetKeys.pathPad(step.id)),
      number: index + 1,
      label: label(index),
      state: step.state,
      open: step.open,
      onTap: step.onTap,
    );
    final beside = step.open && width - outside - _pad - _gap >= minCard;
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      textDirection: onLeft ? TextDirection.ltr : TextDirection.rtl,
      children: [
        SizedBox(width: outside),
        pad,
        if (beside) ...[
          const SizedBox(width: _gap),
          Expanded(child: step.card),
        ],
      ],
    );
    // The same widgets open or closed: the pad keeps the focus when touched.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row,
        if (step.open && !beside) ...[const SizedBox(height: _gap), step.card],
      ],
    );
  }
}

class _LilyPad extends StatelessWidget {
  const _LilyPad({
    super.key,
    required this.number,
    required this.label,
    required this.state,
    required this.open,
    required this.onTap,
  });

  static const size = 64.0;

  final int number;
  final String label;
  final PadState state;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = PondPalette.of(context);
    final filled = state == PadState.learnt || state == PadState.started;
    final mark = filled ? PondPalette.ink : palette.onWater;
    final stateName = switch (state) {
      PadState.learnt => 'grammar.status_mastered',
      PadState.started => 'path.started',
      PadState.ready => 'grammar.status_unlocked',
      PadState.closed => 'grammar.status_locked',
    }.tr();
    return Semantics(
      button: true,
      selected: open,
      label: '$label. $stateName',
      child: PondTouch(
        child: PondSway(
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              customBorder: const CircleBorder(),
              focusColor: palette.onWater.withValues(alpha: .3),
              child: CustomPaint(
                painter: _LeafPainter(
                  number: number,
                  state: state,
                  open: open,
                  palette: palette,
                ),
                child: SizedBox.square(
                  dimension: size,
                  child: Center(
                    child: state == PadState.learnt
                        ? Icon(Icons.check_rounded, color: mark)
                        : ExcludeSemantics(
                            child: Text(
                              '$number',
                              style: PondText.button.copyWith(color: mark),
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A round leaf with its notch, turned a different way at each [number].
class _LeafPainter extends CustomPainter {
  const _LeafPainter({
    required this.number,
    required this.state,
    required this.open,
    required this.palette,
  });

  final int number;
  final PadState state;
  final bool open;
  final PondPalette palette;

  static const _radius = 25.0;
  static const _notch = .5;

  /// Far enough from the centre to leave the number alone.
  static const _notchTip = 15.0;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final start = const [.9, 2.4, 4.1, 5.6][(number - 1) % 4] + _notch / 2;
    final leaf = Path()
      ..moveTo(
        center.dx + _notchTip * math.cos(start - _notch / 2),
        center.dy + _notchTip * math.sin(start - _notch / 2),
      )
      ..arcTo(
        Rect.fromCircle(center: center, radius: _radius),
        start,
        2 * math.pi - _notch,
        false,
      )
      ..close();
    final fill = switch (state) {
      PadState.learnt => PondPalette.leafLearnt,
      PadState.started => PondPalette.leafCurrent,
      PadState.ready || PadState.closed => null,
    };
    if (fill != null) canvas.drawPath(leaf, Paint()..color = fill);
    canvas.drawPath(
      state == PadState.closed ? _dashed(leaf, 4, 4) : leaf,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = state == PadState.ready ? 2.5 : 1.5
        ..color = palette.onWater,
    );
    if (open) {
      canvas.drawCircle(
        center,
        size.width / 2 - 1.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = palette.label,
      );
    }
  }

  @override
  bool shouldRepaint(_LeafPainter old) =>
      old.number != number ||
      old.state != state ||
      old.open != open ||
      old.palette != palette;
}

/// The dotted line from the centre of a pad to that of the next one, drawn
/// under the cards.
class _TrailPainter extends CustomPainter {
  const _TrailPainter({
    required this.from,
    required this.to,
    required this.color,
  });

  final double from, to;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const pad = _LilyPad.size / 2;
    // From the edge of a leaf to the edge of the next: an outline leaf lets
    // the water show, not the line.
    final path = Path()
      ..moveTo(from, 2 * pad)
      ..cubicTo(from, size.height, to, pad, to, size.height);
    canvas.drawPath(
      _dashed(path, 2, 7),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..color = color.withValues(alpha: .4),
    );
  }

  @override
  bool shouldRepaint(_TrailPainter old) =>
      old.from != from || old.to != to || old.color != color;
}

Path _dashed(Path path, double dash, double gap) {
  final dashes = Path();
  for (final line in path.computeMetrics()) {
    for (var at = 0.0; at < line.length; at += dash + gap) {
      dashes.addPath(line.extractPath(at, at + dash), Offset.zero);
    }
  }
  return dashes;
}
