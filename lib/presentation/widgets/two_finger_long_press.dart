import 'dart:async';

import 'package:flutter/gestures.dart' show GestureBinding;
import 'package:flutter/widgets.dart';

/// Calls [onTriggered] when exactly two fingers stay down for [hold] without
/// either moving more than [slop]. Anything else (a pinch, a two-finger
/// scroll, a third finger, a lift) cancels it.
///
/// It listens to raw pointer events and never joins the gesture arena, so the
/// taps, scrolls and swipes of the screens below keep working unchanged. When
/// it triggers, it cancels both pointers, so the tap they started on the
/// screen below never lands. A long press below (about 0.5 s) still fires
/// first: the test tools screen then opens on top of it.
class TwoFingerLongPress extends StatefulWidget {
  const TwoFingerLongPress({
    super.key,
    required this.onTriggered,
    required this.child,
    this.hold = const Duration(milliseconds: 1500),
    this.slop = 20,
  });

  final VoidCallback onTriggered;
  final Widget child;
  final Duration hold;
  final double slop;

  @override
  State<TwoFingerLongPress> createState() => _TwoFingerLongPressState();
}

class _TwoFingerLongPressState extends State<TwoFingerLongPress> {
  final _starts = <int, Offset>{};
  Timer? _timer;

  void _down(PointerDownEvent event) {
    _starts[event.pointer] = event.position;
    _timer?.cancel();
    _timer = _starts.length == 2 ? Timer(widget.hold, _fire) : null;
  }

  void _move(PointerMoveEvent event) {
    final start = _starts[event.pointer];
    if (start != null && (event.position - start).distance > widget.slop) {
      _cancel();
    }
  }

  void _up(PointerEvent event) {
    _starts.remove(event.pointer);
    _cancel();
  }

  void _cancel() {
    _timer?.cancel();
    _timer = null;
  }

  void _fire() {
    _timer = null;
    if (!mounted || _starts.length != 2) return;
    final pointers = _starts.keys.toList();
    _starts.clear();
    for (final pointer in pointers) {
      GestureBinding.instance.cancelPointer(pointer);
    }
    widget.onTriggered();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: _down,
    onPointerMove: _move,
    onPointerUp: _up,
    onPointerCancel: _up,
    child: widget.child,
  );
}
