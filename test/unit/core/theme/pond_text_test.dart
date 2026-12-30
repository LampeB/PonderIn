// The pond charter's type scale (docs/design/charte-etang.md): five sizes,
// Korean never under 18, and only fonts that ship with the app.
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ponderin/core/theme/bundled_fonts.dart';
import 'package:ponderin/core/theme/pond_text.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => GoogleFonts.config.allowRuntimeFetching = false);
  tearDown(() => GoogleFonts.config.allowRuntimeFetching = true);

  Map<String, TextStyle> styles() => {
    'display': PondText.display,
    'headline': PondText.headline,
    'title': PondText.title,
    'body': PondText.body,
    'button': PondText.button,
    'caption': PondText.caption,
    'label': PondText.label,
    'koreanDisplay': PondText.koreanDisplay,
    'koreanHeadline': PondText.koreanHeadline,
    'koreanTitle': PondText.koreanTitle,
  };

  test('every style uses a size of the scale', () {
    final sizes = styles().map((name, style) => MapEntry(name, style.fontSize));
    expect(sizes, {
      'display': 40,
      'headline': 28,
      'title': 20,
      'body': 16,
      'button': 16,
      'caption': 13,
      'label': 13,
      'koreanDisplay': 40,
      'koreanHeadline': 28,
      'koreanTitle': 20,
    });
  });

  test('only the letter of a hangul exercise is larger', () {
    expect(PondText.koreanLetter.fontSize, 96);
    expect(PondText.koreanLetter.fontFamily, PondText.koreanTitle.fontFamily);
  });

  test('every style is drawn with a font file of the app', () async {
    final files = Directory(bundledFontsFolder)
        .listSync()
        .map((file) => file.uri.pathSegments.last.replaceAll('.ttf', ''))
        .map((name) => name.replaceAll('-', '_').toLowerCase())
        .toSet();
    const variants = {'regular': 'regular', '600': 'semibold', '700': 'bold'};
    for (final MapEntry(key: name, value: style) in styles().entries) {
      // google_fonts names a loaded family `Family_variant`.
      final [family, variant] = style.fontFamily!.split('_');
      expect(
        files,
        contains('${family}_${variants[variant]}'.toLowerCase()),
        reason: name,
      );
    }
    await GoogleFonts.pendingFonts();
  });
}
