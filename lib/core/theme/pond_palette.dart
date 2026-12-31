import 'package:flutter/material.dart';

/// The colours of the pond charter (docs/design/charte-etang.md), for both
/// themes. Each PR of the series moves its screens from [V3Colors] to it.
///
/// Every pair the charter allows is measured in
/// `test/unit/core/theme/pond_palette_test.dart`. On the Dive water only
/// [onWater] is readable: labels and state colours go on paper there.
@immutable
class PondPalette extends ThemeExtension<PondPalette> {
  const PondPalette._({
    required this.water,
    required this.diveWater,
    required this.onWater,
    required this.label,
    required this.known,
    required this.toStudy,
    required this.paper,
    required this.tabBar,
  });

  static const dark = PondPalette._(
    water: [Color(0xFF234A42), Color(0xFF1C3A33), Color(0xFF14241F)],
    diveWater: [Color(0xFF1F5E54), Color(0xFF123F3A), Color(0xFF071F1D)],
    onWater: Color(0xFFF7F2DF),
    label: Color(0xFFE8B07A),
    known: Color(0xFFB5D88F),
    toStudy: Color(0xFFE2C08F),
    paper: Color(0xFFF3EBDD),
    tabBar: Color(0xFF121D19),
  );

  static const light = PondPalette._(
    water: [Color(0xFFDCEBE5), Color(0xFFC6DED5), Color(0xFFB3D1C6)],
    diveWater: [Color(0xFFC6DED5), Color(0xFFB0CEC3), Color(0xFF86B0A2)],
    onWater: Color(0xFF173A33),
    label: Color(0xFF7A3509),
    known: Color(0xFF345D25),
    toStudy: Color(0xFF6E4A20),
    paper: Color(0xFFFBF7EF),
    tabBar: Color(0xFFFBF7EF),
  );

  /// The palette of the current theme.
  static PondPalette of(BuildContext context) =>
      Theme.of(context).extension<PondPalette>()!;

  /// Colours of the radial gradient of the pond, from its light centre at
  /// [waterCenter], at [waterStops].
  final List<Color> water;
  static const waterStops = [0.0, 0.55, 1.0];

  /// 35 % from the left and 22 % from the top.
  static const waterCenter = Alignment(-0.3, -0.56);

  /// Colours of the Dive water, from top to bottom, at [diveStops]. The charter
  /// gives two for the light theme: the middle one lies on their gradient.
  final List<Color> diveWater;
  static const diveStops = [0.0, 0.35, 1.0];

  /// Text on water, tabs that are not selected, and the pale ripples.
  final Color onWater;

  /// Small label and round arrow on water, and the selected tab.
  final Color label;

  /// Text of the "known" and "to study" states on water.
  final Color known, toStudy;

  /// Cards. The texts on paper are the same in both themes, see below.
  final Color paper;

  final Color tabBar;

  /// A card once its spoken answer is checked: its paper, tinted by the leaves
  /// of the state. Only [ink] and the colour of the state are read on it.
  Color verdictPaper({required bool correct}) => Color.lerp(
    paper,
    (correct ? knownLeaves : toStudyLeaves).first,
    verdictTint,
  )!;
  static const verdictTint = .28;

  /// Examples and the listen button, on a card.
  static const innerPaper = Color(0xFFEAE0CE);
  static const ink = Color(0xFF2A2620);
  static const inkSecondary = Color(0xFF5C564B);

  /// The one main button of a screen, and small labels on paper.
  static const action = Color(0xFF9A4A14);
  static const onAction = Color(0xFFFFFFFF);
  static const link = Color(0xFF8B3F0D);

  /// Text of the memory states on paper.
  static const knownOnPaper = Color(0xFF345D25);
  static const toStudyOnPaper = Color(0xFF6E4A20);

  /// Leaves of the Path: a lesson, not a memory state. Marks on them are
  /// drawn in [ink].
  static const leafLearnt = Color(0xFF709E5E);
  static const leafCurrent = Color(0xFF86AC61);

  /// Leaves of the Pond. Nothing is written on them, and their colour is never
  /// the only sign of the state.
  static const knownLeaves = [
    Color(0xFF5E8A4E),
    Color(0xFF709E5E),
    Color(0xFF86AC61),
  ];
  static const toStudyLeaves = [
    Color(0xFF8B6A43),
    Color(0xFF9C7A4E),
    Color(0xFF7A5A38),
  ];

  /// Flowers of the grammar pond only, never an action.
  static const lotus = Color(0xFFEFB5AA);

  /// The palettes are constants: nothing changes one colour alone.
  @override
  PondPalette copyWith() => this;

  @override
  PondPalette lerp(PondPalette? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    List<Color> mixAll(List<Color> a, List<Color> b) => [
      for (final (i, color) in a.indexed) mix(color, b[i]),
    ];
    return PondPalette._(
      water: mixAll(water, other.water),
      diveWater: mixAll(diveWater, other.diveWater),
      onWater: mix(onWater, other.onWater),
      label: mix(label, other.label),
      known: mix(known, other.known),
      toStudy: mix(toStudy, other.toStudy),
      paper: mix(paper, other.paper),
      tabBar: mix(tabBar, other.tabBar),
    );
  }
}
