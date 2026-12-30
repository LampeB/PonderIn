import 'package:flutter/material.dart';

/// The V3 "Sentier de cartes" palette, the only one of the V3 screens.
///
/// Each screen keeps it until its PR of the pond charter
/// (docs/design/charte-etang.md) moves it to `PondPalette`; the last one
/// removes this class. No new use.
abstract final class V3Colors {
  static const app = Color(0xFF262A24);
  static const block = Color(0xFF313A2F);
  static const block2 = Color(0xFF333B31);
  static const chip = Color(0xFF3D4539);
  static const chip2 = Color(0xFF45503F);
  static const ruleDark = Color(0xFF4E5A4A);

  static const paper = Color(0xFFFBF7EC);
  static const paper2 = Color(0xFFF3EDE0);
  static const paper3 = Color(0xFFEFE8D6);
  static const edgeWarm1 = Color(0xFFDED5BE);
  static const edgeWarm2 = Color(0xFFC8BFA8);

  /// Edges of the study card, then of the two cards under it.
  static const edge1 = Color(0xFFEAE3D2);
  static const edge2 = Color(0xFFCFC9B8);
  static const edge3 = Color(0xFFB3AE9E);
  static const ruleStrong = Color(0xFFD3CBB6);

  static const ink = Color(0xFF23231D);
  static const ink60 = Color(0xFF5C5749);
  static const inkMeta = Color(0xFF5E5A4C);
  static const light = Color(0xFFF1EDE2);
  static const light70 = Color(0xFFC9D0C6);
  static const light60 = Color(0xFFAFB9AD);

  static const terra = Color(0xFF9B4F13);
  static const terraInk = Color(0xFF8B3F0D);
  static const amber = Color(0xFFEBC08C);
  static const moss = Color(0xFF6E7A66);

  /// Blended into a flashcard as the learner drags; never a full-screen
  /// verdict.
  static const cardKnownTint = Color(0xFF6F9A72);
  static const cardAgainTint = Color(0xFFC46B63);
}
