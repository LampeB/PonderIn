import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../core/theme/pond_palette.dart';
import 'pond_water.dart';

/// The large microphone of the "Aloud" mode. While it listens, it cannot be
/// pressed and two halos surround it. They are still in silence, and the whole
/// swells like a membrane with the voice. Once the learner has answered, a ring
/// turns around it until the verdict.
class MicButton extends StatefulWidget {
  const MicButton({
    super.key,
    required this.label,
    required this.isListening,
    required this.onTap,
    this.isAnalyzing = false,
    this.level,
  });

  final String label;

  /// The learner has asked for the microphone, and has no verdict yet.
  final bool isListening;

  /// The answer is said, its verdict is on its way.
  final bool isAnalyzing;

  /// How loud the learner speaks, from 0 to 1.
  final ValueListenable<double>? level;
  final VoidCallback onTap;

  @override
  State<MicButton> createState() => _MicButtonState();
}

class _MicButtonState extends State<MicButton>
    with SingleTickerProviderStateMixin {
  static const _size = 96.0;

  /// The room of the halos at their widest, kept when there is none.
  static const _room = 28.0;

  /// How much the button grows with the loudest voice.
  static const _growth = .1;

  /// How fast the membrane joins the voice: two thirds of the way in this time.
  static const _inertia = Duration(milliseconds: 60);

  /// The level shown: it runs after [_level], without its jumps.
  final _push = ValueNotifier(0.0);
  double _level = 0;
  Duration _lastTick = Duration.zero;

  /// Runs only while the membrane moves.
  late final Ticker _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_move);
    widget.level?.addListener(_follow);
    _follow();
  }

  @override
  void didUpdateWidget(MicButton old) {
    super.didUpdateWidget(old);
    old.level?.removeListener(_follow);
    widget.level?.addListener(_follow);
    _follow();
  }

  @override
  void dispose() {
    widget.level?.removeListener(_follow);
    _ticker.dispose();
    _push.dispose();
    super.dispose();
  }

  void _follow() {
    final listens = widget.isListening && !widget.isAnalyzing;
    _level = listens ? widget.level?.value ?? 0.0 : 0.0;
    if (_level == _push.value || _ticker.isActive) return;
    _lastTick = Duration.zero;
    _ticker.start();
  }

  void _move(Duration elapsed) {
    final time = (elapsed - _lastTick).inMicroseconds;
    _lastTick = elapsed;
    final left =
        (_level - _push.value) * math.exp(-time / _inertia.inMicroseconds);
    final arrived = left.abs() < .01;
    _push.value = arrived ? _level : _level - left;
    if (arrived) _ticker.stop();
  }

  @override
  Widget build(BuildContext context) {
    final color = PondPalette.of(context).label;
    final still = MediaQuery.disableAnimationsOf(context);
    final analyzing = widget.isListening && widget.isAnalyzing;
    return CustomPaint(
      painter: widget.isListening && !analyzing
          ? _Halos(_push, color, still: still)
          : null,
      child: Padding(
        padding: const EdgeInsets.all(_room),
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            if (analyzing)
              Positioned.fill(
                left: -10,
                top: -10,
                right: -10,
                bottom: -10,
                child: CircularProgressIndicator(
                  value: still ? 1 : null,
                  strokeWidth: 4,
                  color: color,
                ),
              ),
            AnimatedBuilder(
              animation: _push,
              builder: (_, child) => Transform.scale(
                scale: still ? 1 : 1 + _growth * _push.value,
                child: child,
              ),
              child: PondTouch(
                child: SizedBox.square(
                  dimension: _size,
                  child: IconButton.filled(
                    tooltip: widget.label,
                    iconSize: 40,
                    style: const ButtonStyle(
                      backgroundColor: WidgetStatePropertyAll(
                        PondPalette.action,
                      ),
                      foregroundColor: WidgetStatePropertyAll(
                        PondPalette.onAction,
                      ),
                    ),
                    onPressed: widget.isListening ? null : widget.onTap,
                    icon: Icon(
                      analyzing
                          ? Icons.hourglass_top_rounded
                          : widget.isListening
                          ? Icons.mic
                          : Icons.mic_none,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Two discs under the microphone. In silence they are round and still; a voice
/// widens them and folds their edge, like the skin of a drum. Under reduced
/// motion they only get stronger.
class _Halos extends CustomPainter {
  _Halos(this.push, this.color, {required this.still}) : super(repaint: push);

  final ValueListenable<double> push;
  final Color color;
  final bool still;

  static const _folds = 9;

  @override
  void paint(Canvas canvas, Size size) {
    final voice = push.value;
    final center = size.center(Offset.zero);
    for (final (width, alpha, turn) in [
      (18.0, .15, 0.0),
      (9.0, .35, math.pi),
    ]) {
      final swell = still ? 0.0 : voice;
      canvas.drawPath(
        _edge(
          center,
          _MicButtonState._size / 2 + width + 6 * swell,
          4 * swell,
          turn + 2 * math.pi * swell,
        ),
        Paint()
          ..color = color.withValues(
            alpha: still ? alpha * (1 + voice) : alpha,
          ),
      );
    }
  }

  static Path _edge(Offset center, double radius, double fold, double turn) {
    if (fold == 0) {
      return Path()..addOval(Rect.fromCircle(center: center, radius: radius));
    }
    return Path()..addPolygon([
      for (var degree = 0; degree < 360; degree += 3)
        center +
            Offset.fromDirection(
              degree * math.pi / 180,
              radius + fold * math.sin(_folds * degree * math.pi / 180 + turn),
            ),
    ], true);
  }

  @override
  bool shouldRepaint(_Halos old) =>
      old.push != push || old.color != color || old.still != still;
}
