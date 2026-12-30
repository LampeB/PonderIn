import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../../core/theme/pond_palette.dart';

/// The pond behind a screen (docs/design/charte-etang.md, "Water and
/// ripples"): the water of the current theme, still at rest. A touch sends two
/// thin rings under [child], from the centre of the [PondTouch] element that
/// was touched. Anywhere else (the water, an element without [PondTouch], the
/// start of a scroll), they start from the finger.
///
/// [child] lets the water show: a Scaffold there needs a transparent
/// background.
///
/// No ring under reduced motion. A hidden screen or an app in the background
/// asks for no frame.
class PondWater extends StatefulWidget {
  const PondWater({super.key, required this.child});

  final Widget child;

  @override
  State<PondWater> createState() => _PondWaterState();
}

class _PondWaterState extends State<PondWater> with TickerProviderStateMixin {
  /// A third touch while two are still running sends nothing.
  static const _maxTouches = 2;

  final _touches = <_Touch>[];

  /// The touch already handled: an element and the water around it both
  /// receive it, the innermost first.
  int? _lastPointer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) _clear();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  void _clear() {
    for (final touch in _touches) {
      touch.time.dispose();
    }
    _touches.clear();
  }

  void _send(PointerDownEvent event, RenderBox element) {
    final box = context.findRenderObject()! as RenderBox;
    _start(
      event.pointer,
      MatrixUtils.transformRect(
        element.getTransformTo(box),
        Offset.zero & element.size,
      ),
    );
  }

  void _start(int pointer, Rect from) {
    if (pointer == _lastPointer) return;
    _lastPointer = pointer;
    if (MediaQuery.disableAnimationsOf(context) ||
        _touches.length == _maxTouches) {
      return;
    }
    final touch = _Touch(
      from,
      AnimationController(vsync: this, duration: _Touch.duration),
    );
    setState(() => _touches.add(touch));
    touch.time.forward().then((_) {
      setState(() => _touches.remove(touch));
      touch.time.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = PondPalette.of(context);
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (event) =>
          _start(event.pointer, event.localPosition & Size.zero),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Two layers: the water is not drawn again while the rings move.
          RepaintBoundary(child: CustomPaint(painter: _WaterPainter(palette))),
          RepaintBoundary(
            child: CustomPaint(
              painter: _RingsPainter(palette.onWater, [..._touches]),
            ),
          ),
          widget.child,
        ],
      ),
    );
  }
}

/// An element of the pond that answers a touch: the rings start from its
/// centre, at its size. Without a [PondWater] above it, it does nothing.
class PondTouch extends StatelessWidget {
  const PondTouch({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (event) => context
        .findAncestorStateOfType<_PondWaterState>()
        ?._send(event, context.findRenderObject()! as RenderBox),
    child: child,
  );
}

/// The two rings of one touch.
class _Touch {
  _Touch(this.from, this.time);

  static const _ring = Duration(seconds: 4);
  static const _secondAfter = Duration(milliseconds: 900);
  static final duration = _ring + _secondAfter;

  /// The touched element, in the coordinates of the water.
  final Rect from;
  final AnimationController time;

  /// Progress, from 0 to 1, of the rings on the water now.
  Iterable<double> get rings sync* {
    final now = duration * time.value;
    for (final start in [Duration.zero, _secondAfter]) {
      final progress = (now - start).inMicroseconds / _ring.inMicroseconds;
      if (progress > 0 && progress < 1) yield progress;
    }
  }
}

class _WaterPainter extends CustomPainter {
  const _WaterPainter(this.palette);

  final PondPalette palette;

  /// Radius of the gradient, as a share of the screen's width and height.
  static const _radius = 0.95;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width, size.height)
      ..drawRect(
        const Rect.fromLTWH(0, 0, 1, 1),
        Paint()
          ..shader = ui.Gradient.radial(
            PondPalette.waterCenter.alongSize(const Size(1, 1)),
            _radius,
            palette.water,
            PondPalette.waterStops,
          ),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_WaterPainter old) => old.palette != palette;
}

class _RingsPainter extends CustomPainter {
  _RingsPainter(this.color, this.touches)
    : super(repaint: Listenable.merge([for (final t in touches) t.time]));

  final Color color;
  final List<_Touch> touches;

  /// How far a ring goes beyond the element it starts from.
  static const _reach = 85.0;

  /// The strongest a ring gets, early on. It keeps the text on water above 4.5
  /// to 1 while a ring passes behind.
  static const _peak = 0.22;
  static const _peakAt = 0.15;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final touch in touches) {
      for (final progress in touch.rings) {
        final strength = progress < _peakAt
            ? progress / _peakAt
            : (1 - progress) / (1 - _peakAt);
        canvas.drawCircle(
          touch.from.center,
          touch.from.longestSide / 2 +
              _reach * Curves.easeOut.transform(progress),
          paint..color = color.withValues(alpha: _peak * strength),
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RingsPainter old) =>
      old.color != color || !listEquals(old.touches, touches);
}
