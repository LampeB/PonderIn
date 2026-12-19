// The bundled fonts hold every character the V1 content draws (V1-07,
// behaviour OFF-07): each Hangul character found in the app's assets (the
// six directions' lists, grammar, Level 0 script, translations) and code is
// in each bundled Korean file, and each letter of the V1 interface
// languages (French, English, Korean) is in each bundled Latin file. A
// character missing from a file would show as a box on a phone without a
// system font for it. Read from the font files' character maps, no
// rendering.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/theme/bundled_fonts.dart';

void main() {
  final fonts = {
    for (final file in Directory(bundledFontsFolder).listSync())
      if (file is File && file.path.endsWith('.ttf'))
        file.uri.pathSegments.last: _characterMap(file.readAsBytesSync()),
  };
  final korean = {
    for (final MapEntry(:key, :value) in fonts.entries)
      if (key.contains('KR')) key: value,
  };
  final latin = {
    for (final MapEntry(:key, :value) in fonts.entries)
      if (!key.contains('KR')) key: value,
  };

  test('reads the character map of every bundled font', () {
    expect(korean.keys, hasLength(4));
    expect(latin.keys, hasLength(11));
    expect(korean.values.first, contains('한'.runes.single));
    expect(latin.values.first, contains('é'.runes.single));
    expect(latin.values.first, isNot(contains('한'.runes.single)));
  });

  test('every Hangul character of the content and code is in each Korean '
      'font', () {
    final hangul = <int>{};
    for (final root in ['assets', 'lib']) {
      for (final file in Directory(root).listSync(recursive: true)) {
        if (file is! File || file.path.contains('google_fonts')) continue;
        if (!['.json', '.dart'].any(file.path.endsWith)) continue;
        hangul.addAll(file.readAsStringSync().runes.where(_isHangul));
      }
    }
    // The content holds hundreds of syllables; an empty set would mean the
    // scan read nothing.
    expect(hangul.length, greaterThan(400));
    for (final MapEntry(key: font, value: characters) in korean.entries) {
      final missing = hangul.difference(characters);
      expect(
        missing,
        isEmpty,
        reason:
            '$font lacks ${String.fromCharCodes(missing)}: add them to the '
            'subset (docs/design/bundled-fonts.md)',
      );
    }
  });

  test('every letter of the V1 interface languages is in each Latin font', () {
    final letter = RegExp(r'\p{L}', unicode: true);
    final letters = <int>{};
    for (final language in ['fr', 'en', 'ko']) {
      final text = File(
        'assets/translations/$language.json',
      ).readAsStringSync();
      letters.addAll(
        jsonEncode(jsonDecode(text)).runes.where(
          (rune) =>
              !_isHangul(rune) && letter.hasMatch(String.fromCharCode(rune)),
        ),
      );
    }
    expect(letters, containsAll('aéèàçÉ'.runes));
    for (final MapEntry(key: font, value: characters) in latin.entries) {
      final missing = letters.difference(characters);
      expect(
        missing,
        isEmpty,
        reason: '$font lacks ${String.fromCharCodes(missing)}',
      );
    }
  });
}

bool _isHangul(int rune) =>
    (rune >= 0x1100 && rune <= 0x11FF) ||
    (rune >= 0x3130 && rune <= 0x318F) ||
    (rune >= 0xAC00 && rune <= 0xD7A3);

/// The characters a TrueType file maps to a glyph: its Unicode `cmap`
/// subtables of format 4 (BMP) and 12 (full range).
Set<int> _characterMap(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  final tables = data.getUint16(4);
  int? cmap;
  for (var i = 0; i < tables; i++) {
    final record = 12 + 16 * i;
    if (String.fromCharCodes(bytes, record, record + 4) == 'cmap') {
      cmap = data.getUint32(record + 8);
    }
  }
  if (cmap == null) throw StateError('no cmap table');
  final characters = <int>{};
  final subtables = data.getUint16(cmap + 2);
  for (var i = 0; i < subtables; i++) {
    final offset = cmap + data.getUint32(cmap + 4 + 8 * i + 4);
    switch (data.getUint16(offset)) {
      case 4:
        final segments = data.getUint16(offset + 6) ~/ 2;
        final ends = offset + 14;
        final starts = ends + 2 * segments + 2;
        final deltas = starts + 2 * segments;
        final rangeOffsets = deltas + 2 * segments;
        for (var s = 0; s < segments; s++) {
          final start = data.getUint16(starts + 2 * s);
          final end = data.getUint16(ends + 2 * s);
          final delta = data.getUint16(deltas + 2 * s);
          final rangeOffset = data.getUint16(rangeOffsets + 2 * s);
          for (var c = start; c <= end && c != 0xFFFF; c++) {
            final int glyph;
            if (rangeOffset == 0) {
              glyph = (c + delta) & 0xFFFF;
            } else {
              final at = rangeOffsets + 2 * s + rangeOffset + 2 * (c - start);
              final raw = data.getUint16(at);
              glyph = raw == 0 ? 0 : (raw + delta) & 0xFFFF;
            }
            if (glyph != 0) characters.add(c);
          }
        }
      case 12:
        final groups = data.getUint32(offset + 12);
        for (var g = 0; g < groups; g++) {
          final group = offset + 16 + 12 * g;
          final start = data.getUint32(group);
          final end = data.getUint32(group + 4);
          final glyph = data.getUint32(group + 8);
          for (var c = start; c <= end; c++) {
            if (glyph + (c - start) != 0) characters.add(c);
          }
        }
    }
  }
  return characters;
}
