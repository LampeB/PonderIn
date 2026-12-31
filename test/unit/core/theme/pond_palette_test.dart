// The pond charter's colours (docs/design/charte-etang.md) keep text readable
// on every surface they are meant for, in both themes: 4.5 to 1 on the least
// favourable stop of the water.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/theme/app_theme.dart';
import 'package:ponderin/core/theme/pond_palette.dart';

double _contrast(Color a, Color b) {
  final lighter = a.computeLuminance() + 0.05;
  final darker = b.computeLuminance() + 0.05;
  return lighter > darker ? lighter / darker : darker / lighter;
}

double _worst(Color mark, List<Color> surfaces) => surfaces
    .map((surface) => _contrast(mark, surface))
    .reduce((a, b) => a < b ? a : b);

void main() {
  test('the measure is the one of WCAG', () {
    expect(_contrast(Colors.white, Colors.black), closeTo(21, 0.01));
    expect(
      _contrast(const Color(0xFF777777), Colors.white),
      closeTo(4.48, .01),
    );
  });

  for (final (name, palette) in [
    ('dark', PondPalette.dark),
    ('light', PondPalette.light),
  ]) {
    group('$name palette', () {
      final texts = <String, (Color, List<Color>)>{
        'text on water': (palette.onWater, palette.water),
        'label on water': (palette.label, palette.water),
        'known on water': (palette.known, palette.water),
        'to study on water': (palette.toStudy, palette.water),
        'text on the Dive water': (palette.onWater, palette.diveWater),
        'selected tab': (palette.label, [palette.tabBar]),
        'other tabs': (palette.onWater, [palette.tabBar]),
        for (final (text, color) in [
          ('text', PondPalette.ink),
          ('secondary text', PondPalette.inkSecondary),
          ('small label', PondPalette.action),
          ('link', PondPalette.link),
          ('known', PondPalette.knownOnPaper),
          ('to study', PondPalette.toStudyOnPaper),
        ])
          '$text on paper and inner paper': (
            color,
            [palette.paper, PondPalette.innerPaper],
          ),
        for (final (state, correct, color) in [
          ('known', true, PondPalette.knownOnPaper),
          ('to study', false, PondPalette.toStudyOnPaper),
        ]) ...{
          '$state on the card of its spoken verdict': (
            color,
            [palette.verdictPaper(correct: correct)],
          ),
          'text on the $state card of a spoken verdict': (
            PondPalette.ink,
            [palette.verdictPaper(correct: correct)],
          ),
        },
        'pond on display, on its button': (palette.tabBar, [palette.onWater]),
        'text on the main button': (PondPalette.onAction, [PondPalette.action]),
        'mark on a filled leaf of the Path': (
          PondPalette.ink,
          [PondPalette.leafLearnt, PondPalette.leafCurrent],
        ),
      };
      for (final MapEntry(key: pair, value: (color, surfaces))
          in texts.entries) {
        test('$pair reads at 4.5 to 1', () {
          expect(_worst(color, surfaces), greaterThanOrEqualTo(4.5));
        });
      }

      // Shapes: 3 to 1 is enough.
      for (final (shape, color, surfaces) in [
        ('the edge of a leaf on water', palette.onWater, palette.water),
        ('the ring of the leaf touched last', palette.label, palette.water),
        ('the tick of a known word', PondPalette.ink, PondPalette.knownLeaves),
        ('the lotus and its outline', PondPalette.lotus, [PondPalette.ink]),
      ]) {
        test('$shape shows at 3 to 1', () {
          expect(_worst(color, surfaces), greaterThanOrEqualTo(3));
        });
      }

      test('the theme gives this palette to the screens', () {
        final theme = palette == PondPalette.dark
            ? AppTheme.dark
            : AppTheme.light;
        expect(theme.extension<PondPalette>(), same(palette));
      });
    });
  }

  testWidgets('a screen reads the palette of the current theme', (
    tester,
  ) async {
    late PondPalette seen;
    Widget app(ThemeMode mode) => MaterialApp(
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: mode,
      home: Builder(
        builder: (context) {
          seen = PondPalette.of(context);
          return const SizedBox();
        },
      ),
    );
    await tester.pumpWidget(app(ThemeMode.light));
    expect(seen.paper, PondPalette.light.paper);
    await tester.pumpWidget(app(ThemeMode.dark));
    await tester.pumpAndSettle();
    expect(seen.paper, PondPalette.dark.paper);
    expect(seen.water, PondPalette.dark.water);
  });

  test('a theme change blends every colour', () {
    final half = PondPalette.light.lerp(PondPalette.dark, 0.5);
    Color mid(Color a, Color b) => Color.lerp(a, b, 0.5)!;
    const light = PondPalette.light, dark = PondPalette.dark;
    expect(half.water, [
      for (var i = 0; i < 3; i++) mid(light.water[i], dark.water[i]),
    ]);
    expect(half.diveWater, [
      for (var i = 0; i < 3; i++) mid(light.diveWater[i], dark.diveWater[i]),
    ]);
    expect(half.onWater, mid(light.onWater, dark.onWater));
    expect(half.label, mid(light.label, dark.label));
    expect(half.known, mid(light.known, dark.known));
    expect(half.toStudy, mid(light.toStudy, dark.toStudy));
    expect(half.paper, mid(light.paper, dark.paper));
    expect(half.tabBar, mid(light.tabBar, dark.tabBar));
    expect(light.lerp(null, 0.5), same(light));
  });
}
