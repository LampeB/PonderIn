import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/theme/v3_colors.dart';

/// Type of the V3 study screens, until they move to the pond charter's
/// `PondText`.
abstract final class V3Text {
  static TextStyle title(double size, {Color color = V3Colors.ink}) =>
      GoogleFonts.dmSerifDisplay(fontSize: size, height: 1.06, color: color);

  static TextStyle body(
    double size, {
    FontWeight weight = FontWeight.w400,
    Color color = V3Colors.ink,
    double? height,
  }) => GoogleFonts.spaceGrotesk(
    fontSize: size,
    fontWeight: weight,
    height: height ?? 1.4,
    color: color,
  );

  static TextStyle mono(
    double size, {
    FontWeight weight = FontWeight.w700,
    Color color = V3Colors.inkMeta,
  }) => GoogleFonts.spaceMono(
    fontSize: size,
    fontWeight: weight,
    letterSpacing: 1.4,
    height: 1.2,
    color: color,
  );

  static TextStyle korean(
    double size, {
    FontWeight weight = FontWeight.w600,
    Color color = V3Colors.ink,
  }) => GoogleFonts.notoSerifKr(
    fontSize: size,
    fontWeight: weight,
    height: 1.25,
    color: color,
  );
}

/// Corner radii, kept by the pond charter.
abstract final class V3Radii {
  static const sheet = Radius.circular(20);
  static const card = Radius.circular(18);
  static const block = Radius.circular(14);
  static const button = Radius.circular(12);
}
