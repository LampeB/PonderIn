part of 'pond_water.dart';

/// A lily pad that floats on the [PondWater] above it: it sways slightly while
/// a ring passes under it, then lies still again. It never sways under reduced
/// motion, nor from its own touch.
class PondSway extends StatefulWidget {
  const PondSway({super.key, required this.child});

  final Widget child;

  @override
  State<PondSway> createState() => _PondSwayState();
}

class _PondSwayState extends State<PondSway> {
  /// The widest turn, in radians: about 5 degrees.
  static const _widest = 0.09;

  _PondWaterState? _water;
  double _angle = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _water?._moved.removeListener(_follow);
    _water = context.findAncestorStateOfType<_PondWaterState>();
    _water?._moved.addListener(_follow);
    if (MediaQuery.disableAnimationsOf(context)) _angle = 0;
  }

  @override
  void dispose() {
    _water?._moved.removeListener(_follow);
    super.dispose();
  }

  void _follow() {
    final pad = context.findRenderObject()! as RenderBox;
    final center = pad.localToGlobal(
      pad.size.center(Offset.zero),
      ancestor: _water!.context.findRenderObject(),
    );
    final reach = pad.size.longestSide / 2;
    var angle = 0.0;
    for (final touch in _water!._touches) {
      final distance = (center - touch.from.center).distance;
      for (final progress in touch.rings) {
        // From -1, the ring reaches the pad, to 1, it leaves it.
        final passed = (touch.radius(progress) - distance) / reach;
        if (distance > reach && passed.abs() < 1) {
          angle +=
              _widest * _Touch.strength(progress) * math.sin(math.pi * passed);
        }
      }
    }
    if (angle != _angle) setState(() => _angle = angle);
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: Transform.rotate(angle: _angle, child: widget.child),
  );
}

class _Signal extends ChangeNotifier {
  void send() => notifyListeners();
}
