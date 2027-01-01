import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable, listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;

import '../../core/theme/pond_palette.dart';

part 'pond_sway.dart';
part 'pond_voice.dart';

/// Whether the pond answers a touch with rings: the "Ripples" switch of Me.
/// Without one above it, a [PondWater] does.
class PondRipples extends InheritedWidget {
  const PondRipples({super.key, required this.enabled, required super.child});

  final bool enabled;

  /// Never under reduced motion, whatever the switch says.
  static bool of(BuildContext context) =>
      !MediaQuery.disableAnimationsOf(context) &&
      (context.dependOnInheritedWidgetOfExactType<PondRipples>()?.enabled ??
          true);

  @override
  bool updateShouldNotify(PondRipples old) => old.enabled != enabled;
}

/// The pond behind a screen (docs/design/charte-etang.md, "Water and
/// ripples"): the water of the current theme, still at rest. A touch sends two
/// thin rings under [child], from the centre of the [PondTouch] element that
/// was touched. Anywhere else (the water, an element without [PondTouch], the
/// start of a scroll), they start from the finger.
///
/// [child] lets the water show: a Scaffold there needs a transparent
/// background.
///
/// No ring under reduced motion, nor when [PondRipples] is off. A hidden screen or an app in the background
/// asks for no frame.
class PondWater extends StatefulWidget {
  const PondWater({super.key, required this.child, this.deep = false});

  final Widget child;

  /// The darker water of Dive, from the surface down.
  final bool deep;

  @override
  State<PondWater> createState() => _PondWaterState();
}

class _PondWaterState extends State<PondWater> with TickerProviderStateMixin {
  /// A third touch while two are still running sends nothing.
  static const _maxTouches = 2;

  final _touches = <_Touch>[];
  final _waves = <_Wave>[];

  /// Tells the [PondSway] elements that the rings have moved.
  final _moved = _Signal();

  bool _ripples = true;

  /// The touch already handled: an element and the water around it both
  /// receive it, the innermost first.
  int? _lastPointer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ripples = PondRipples.of(context);
    if (!_ripples) _clear();
  }

  @override
  void dispose() {
    _clear();
    _moved.dispose();
    super.dispose();
  }

  void _clear() {
    for (final touch in _touches) {
      touch.time.dispose();
    }
    _touches.clear();
    for (final wave in _waves) {
      wave.time.dispose();
    }
    _waves.clear();
  }

  Rect _place(RenderBox element) => MatrixUtils.transformRect(
    element.getTransformTo(context.findRenderObject()),
    Offset.zero & element.size,
  );

  void _speak(RenderBox element, double level) {
    if (!_ripples || (_waves.isNotEmpty && !_waves.last.hasLeft)) return;
    final wave = _Wave(
      _place(element),
      level,
      AnimationController(vsync: this, duration: _Wave.duration),
    );
    setState(() => _waves.add(wave));
    wave.time.forward().then((_) {
      setState(() => _waves.remove(wave));
      wave.time.dispose();
    });
  }

  void _send(PointerDownEvent event, RenderBox element) =>
      _start(event.pointer, _place(element));

  void _start(int pointer, Rect from) {
    if (pointer == _lastPointer) return;
    _lastPointer = pointer;
    if (!_ripples || _touches.length == _maxTouches) return;
    final touch = _Touch(
      from,
      AnimationController(vsync: this, duration: _Touch.duration),
    );
    touch.time.addListener(_moved.send);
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
          RepaintBoundary(
            child: CustomPaint(painter: _WaterPainter(palette, widget.deep)),
          ),
          RepaintBoundary(
            child: CustomPaint(
              painter: _RingsPainter(
                palette.onWater,
                [..._touches],
                [..._waves],
              ),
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

  /// How far a ring goes beyond the element it starts from.
  static const _reach = 85.0;

  /// A ring is at its strongest early on.
  static const _peakAt = 0.15;

  double radius(double progress) =>
      from.longestSide / 2 + _reach * Curves.easeOut.transform(progress);

  /// From 0 to 1, and back to 0 at the end of the ring.
  static double strength(double progress) =>
      progress < _peakAt ? progress / _peakAt : (1 - progress) / (1 - _peakAt);
}

class _WaterPainter extends CustomPainter {
  const _WaterPainter(this.palette, this.deep);

  final PondPalette palette;
  final bool deep;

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
          ..shader = deep
              ? ui.Gradient.linear(
                  Offset.zero,
                  const Offset(0, 1),
                  palette.diveWater,
                  PondPalette.diveStops,
                )
              : ui.Gradient.radial(
                  PondPalette.waterCenter.alongSize(const Size(1, 1)),
                  _radius,
                  palette.water,
                  PondPalette.waterStops,
                ),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_WaterPainter old) =>
      old.palette != palette || old.deep != deep;
}

class _RingsPainter extends CustomPainter {
  _RingsPainter(this.color, this.touches, this.waves)
    : super(
        repaint: Listenable.merge([
          for (final touch in touches) touch.time,
          for (final wave in waves) wave.time,
        ]),
      );

  final Color color;
  final List<_Touch> touches;
  final List<_Wave> waves;

  /// The strongest a ring gets. It keeps the text on water above 4.5 to 1 while
  /// a ring passes behind.
  static const _peak = 0.22;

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
        canvas.drawCircle(
          touch.from.center,
          touch.radius(progress),
          paint
            ..color = color.withValues(
              alpha: _peak * _Touch.strength(progress),
            ),
        );
      }
    }
    for (final wave in waves) {
      canvas.drawCircle(
        wave.from.center,
        wave.radius,
        paint
          ..strokeWidth = wave.width
          ..color = color.withValues(alpha: _peak * wave.strength),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RingsPainter old) =>
      old.color != color ||
      !listEquals(old.touches, touches) ||
      !listEquals(old.waves, waves);
}
