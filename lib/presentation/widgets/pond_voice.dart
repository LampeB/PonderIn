part of 'pond_water.dart';

/// An element the learner speaks to: while [level] says that a voice is heard,
/// waves leave it on the [PondWater] above, wider and stronger when the voice is
/// louder. Silence sends nothing. Like the rings of a touch, they pass under
/// the cards and stop with [PondRipples].
class PondVoice extends StatefulWidget {
  const PondVoice({super.key, required this.level, required this.child});

  /// From 0, silence, to 1.
  final ValueListenable<double> level;
  final Widget child;

  @override
  State<PondVoice> createState() => _PondVoiceState();
}

class _PondVoiceState extends State<PondVoice> {
  @override
  void initState() {
    super.initState();
    widget.level.addListener(_hear);
  }

  @override
  void didUpdateWidget(PondVoice old) {
    super.didUpdateWidget(old);
    old.level.removeListener(_hear);
    widget.level.addListener(_hear);
  }

  @override
  void dispose() {
    widget.level.removeListener(_hear);
    super.dispose();
  }

  void _hear() {
    final level = widget.level.value;
    if (level <= 0) return;
    context.findAncestorStateOfType<_PondWaterState>()?._speak(
      context.findRenderObject()! as RenderBox,
      level,
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// One wave of a voice.
class _Wave {
  _Wave(this.from, this.level, this.time);

  static const duration = Duration(milliseconds: 1800);

  /// The next wave waits for this one to have left: they never cross, since
  /// they share their centre and their speed.
  static const _gap = Duration(milliseconds: 280);

  /// How far a wave goes beyond its element.
  static const _reach = 150.0;

  /// The element, in the coordinates of the water.
  final Rect from;
  final double level;
  final AnimationController time;

  bool get hasLeft => duration * time.value >= _gap;

  double get radius =>
      from.longestSide / 2 + _reach * Curves.easeOut.transform(time.value);

  double get width => 1.5 + 2.5 * level;

  double get strength => _Touch.strength(time.value) * (.5 + .5 * level);
}
