import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/languages.dart';
import '../../core/theme/pond_palette.dart';
import '../../core/theme/pond_text.dart';

/// A text on paper that may hold Korean. Its Hangul is in the Korean serif and
/// never under 20, whatever the size of the words around it (charter, "Type").
/// With the interface in Korean, that is the language the reader reads in: it
/// keeps the style of the other texts.
class HangulText extends StatelessWidget {
  const HangulText(
    this.text, {
    super.key,
    required this.style,
    this.color = PondPalette.ink,
    this.spokenLabel,
    this.textAlign,
    this.maxLines,
  });

  final String text;
  final TextStyle style;
  final Color color;

  /// Read by a screen reader in place of [text].
  final String? spokenLabel;
  final TextAlign? textAlign;

  /// Beyond them, the end of the text is replaced by an ellipsis.
  final int? maxLines;

  static const _letters = '[가-힣ㄱ-ㆎᄀ-ᇿ]+';
  static final _hangul = RegExp('$_letters(?:[ /,.?!]+$_letters)*[.?!]?');

  static bool hasHangul(String text) => _hangul.hasMatch(text);

  @override
  Widget build(BuildContext context) {
    if (uiLocaleCode(context) == 'ko') {
      return Text(
        text,
        semanticsLabel: spokenLabel,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: maxLines == null ? null : TextOverflow.ellipsis,
        style: style.copyWith(color: color),
      );
    }
    final korean = PondText.koreanTitle;
    final hangul = korean.copyWith(
      fontSize: math.max(korean.fontSize!, style.fontSize!),
    );
    final spans = <TextSpan>[];
    text.splitMapJoin(
      _hangul,
      onMatch: (match) {
        spans.add(TextSpan(text: match[0], style: hangul));
        return '';
      },
      onNonMatch: (other) {
        spans.add(TextSpan(text: other));
        return '';
      },
    );
    return Text.rich(
      TextSpan(children: spans),
      semanticsLabel: spokenLabel,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      style: style.copyWith(color: color),
    );
  }
}
