import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// The type scale of the pond charter (docs/design/charte-etang.md): 13, 16,
/// 20, 28 and 40, and nothing in between.
///
/// The styles carry no colour: the surface gives it, from `PondPalette`.
/// Korean starts at 20, so that a lesson or a quiz never shows it under 18.
abstract final class PondText {
  static TextStyle get display => _serif(40);
  static TextStyle get headline => _serif(28);
  static TextStyle get title => _serif(20);

  static TextStyle get body => _sans(16, FontWeight.w400);
  static TextStyle get button => _sans(16, FontWeight.w600);
  static TextStyle get caption => _sans(13, FontWeight.w400);

  /// Small label and tab. The text itself is given in capitals.
  static TextStyle get label => GoogleFonts.spaceMono(
    fontSize: 13,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.4,
    height: 1.2,
  );

  /// The one letter of a hangul exercise, beyond the scale.
  static TextStyle get koreanLetter => _korean(96);

  static TextStyle get koreanDisplay => _korean(40);
  static TextStyle get koreanHeadline => _korean(28);
  static TextStyle get koreanTitle => _korean(20);

  static TextStyle _serif(double size) =>
      GoogleFonts.dmSerifDisplay(fontSize: size, height: 1.1);

  static TextStyle _sans(double size, FontWeight weight) =>
      GoogleFonts.spaceGrotesk(fontSize: size, fontWeight: weight, height: 1.4);

  static TextStyle _korean(double size) => GoogleFonts.notoSerifKr(
    fontSize: size,
    fontWeight: FontWeight.w600,
    height: 1.25,
  );
}
