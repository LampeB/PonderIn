// Layer W — the pond background of the charter (docs/design/charte-etang.md,
// "Water and ripples"): the water of each theme, still at rest, and two rings
// under the cards when the learner touches something.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/theme/app_theme.dart';
import 'package:ponderin/core/theme/pond_palette.dart';
import 'package:ponderin/presentation/widgets/pond_water.dart';

// Built once: a new ThemeData would start the theme's own transition.
final _dark = AppTheme.dark, _light = AppTheme.light;

const _pond = Key('pond');
const _card = Key('card');
const _button = Key('button');

/// A pond of 400 × 600 in the corner of the screen, with a paper card of
/// 120 × 80 centred on (200, 300).
Widget _app({
  bool dark = true,
  bool reduceMotion = false,
  bool visible = true,
  bool ripples = true,
  bool deep = false,
  VoidCallback? onTap,
  Widget? cardChild,
  ValueListenable<double>? voice,
}) => MaterialApp(
  theme: dark ? _dark : _light,
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: TickerMode(
      enabled: visible,
      child: Align(
        alignment: Alignment.topLeft,
        child: RepaintBoundary(
          key: _pond,
          child: SizedBox(
            width: 400,
            height: 600,
            child: PondRipples(
              enabled: ripples,
              child: PondWater(
                deep: deep,
                child: Center(
                  child: _spoken(
                    voice,
                    GestureDetector(
                      onTap: onTap,
                      child: Container(
                        key: _card,
                        width: 120,
                        height: 80,
                        color: PondPalette.dark.paper,
                        child: cardChild,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  ),
);

Widget _spoken(ValueListenable<double>? voice, Widget card) => voice == null
    ? PondTouch(child: card)
    : PondVoice(level: voice, child: card);

/// The layer of the rings, above that of the water.
Finder get _rings => find
    .descendant(of: find.byType(PondWater), matching: find.byType(CustomPaint))
    .at(1);

void _expectRings(int count) =>
    expect(_rings, paintsExactlyCountTimes(#drawCircle, count));

/// The colours of the pond as drawn, one pixel per logical pixel.
Future<Color Function(int x, int y)> _pixels(WidgetTester tester) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_pond),
  );
  final (width, bytes) = (await tester.runAsync<(int, ByteData)>(() async {
    final image = await boundary.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final width = image.width;
    image.dispose();
    return (width, data!);
  }))!;
  return (x, y) {
    final i = (y * width + x) * 4;
    return Color.fromARGB(
      255,
      bytes.getUint8(i),
      bytes.getUint8(i + 1),
      bytes.getUint8(i + 2),
    );
  };
}

double _contrast(Color a, Color b) {
  final (la, lb) = (a.computeLuminance() + .05, b.computeLuminance() + .05);
  return math.max(la, lb) / math.min(la, lb);
}

Matcher _near(Color color) => predicate<Color>(
  (seen) =>
      (seen.r - color.r).abs() < .02 &&
      (seen.g - color.g).abs() < .02 &&
      (seen.b - color.b).abs() < .02,
  'about $color',
);

void main() {
  for (final (name, dark, palette) in [
    ('dark', true, PondPalette.dark),
    ('light', false, PondPalette.light),
  ]) {
    testWidgets('the $name theme fills the screen with its own water', (
      tester,
    ) async {
      await tester.pumpWidget(_app(dark: dark));
      final pixel = await _pixels(tester);
      // Light centre at 35 % and 22 %, darkest at the farthest corner.
      expect(pixel(140, 132), _near(palette.water.first));
      expect(pixel(399, 599), _near(palette.water.last));
    });

    testWidgets('the water of Dive gets darker from top to bottom in the '
        '$name theme', (tester) async {
      await tester.pumpWidget(_app(dark: dark, deep: true));
      final pixel = await _pixels(tester);
      for (final (i, stop) in PondPalette.diveStops.indexed) {
        final y = (stop * 599).round();
        expect(pixel(0, y), _near(palette.diveWater[i]), reason: '$stop');
        expect(pixel(399, y), _near(palette.diveWater[i]));
        expect(
          _contrast(palette.onWater, pixel(0, y)),
          greaterThanOrEqualTo(4.5),
        );
      }
      expect(
        pixel(0, 599).computeLuminance(),
        lessThan(pixel(0, 0).computeLuminance()),
      );
    });

    testWidgets('text stays readable over a $name ring', (tester) async {
      await tester.pumpWidget(_app(dark: dark));
      final still = await _pixels(tester);
      // On the lightest water, then on the darkest.
      for (final (x, y) in [(140, 132), (390, 590)]) {
        await tester.tapAt(Offset(x.toDouble(), y.toDouble()));
        await tester.pump();
        var changed = 0;
        for (var step = 0; step < 12; step++) {
          await tester.pump(const Duration(milliseconds: 200));
          final pixel = await _pixels(tester);
          for (var x = 0; x < 400; x++) {
            if (pixel(x, y) != still(x, y)) changed++;
            expect(
              _contrast(palette.onWater, pixel(x, y)),
              greaterThanOrEqualTo(4.5),
            );
          }
        }
        expect(changed, greaterThan(0), reason: 'no ring crossed the line');
        await tester.pump(const Duration(seconds: 5));
      }
    });
  }

  testWidgets('nothing moves until the learner touches the screen', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.pump(const Duration(seconds: 30));
    _expectRings(0);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('touching a card sends two rings from its centre, at its size, '
      'then the water is still again', (tester) async {
    await tester.pumpWidget(_app());
    // Near a corner of the card: the rings still start from its centre.
    await tester.tapAt(
      tester.getTopLeft(find.byKey(_card)) + const Offset(3, 3),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    _expectRings(1);
    expect(
      _rings,
      paints..something((method, arguments) {
        if (method != #drawCircle) return false;
        final radius = arguments[1] as double;
        return arguments[0] == const Offset(200, 300) &&
            radius >= 60 &&
            radius < 75;
      }),
    );
    await tester.pump(const Duration(milliseconds: 700));
    _expectRings(1);
    await tester.pump(const Duration(milliseconds: 200));
    _expectRings(2);
    await tester.pump(const Duration(milliseconds: 2900));
    _expectRings(2);
    await tester.pump(const Duration(milliseconds: 300));
    _expectRings(1);
    await tester.pump(const Duration(milliseconds: 800));
    _expectRings(0);
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('the rings pass under the cards', (tester) async {
    await tester.pumpWidget(_app());
    // On the water, 100 px left of the card's centre: its ring crosses the card.
    await tester.tapAt(const Offset(100, 300));
    await tester.pump();
    for (var step = 0; step < 8; step++) {
      await tester.pump(const Duration(milliseconds: 500));
      final pixel = await _pixels(tester);
      for (var x = 141; x < 259; x++) {
        expect(pixel(x, 300), _near(PondPalette.dark.paper));
      }
    }
  });

  testWidgets('touching the water itself sends the rings from the finger', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.tapAt(const Offset(50, 60));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    _expectRings(1);
    expect(
      _rings,
      paints..something(
        (method, arguments) =>
            method == #drawCircle && arguments[0] == const Offset(50, 60),
      ),
    );
  });

  testWidgets('a button inside a card sends its own rings, not those of the '
      'card, and still works', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      _app(
        cardChild: Align(
          alignment: Alignment.topLeft,
          child: PondTouch(
            child: GestureDetector(
              onTap: () => taps++,
              child: Container(
                key: _button,
                width: 40,
                height: 20,
                color: PondPalette.action,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(_button));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(taps, 1);
    _expectRings(1);
    expect(
      _rings,
      paints..something(
        (method, arguments) =>
            method == #drawCircle &&
            arguments[0] == tester.getCenter(find.byKey(_button)),
      ),
    );
  });

  testWidgets('many quick touches never cover the water with rings', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    for (var i = 0; i < 6; i++) {
      await tester.tapAt(Offset(50 + i * 10, 60));
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.pump(const Duration(milliseconds: 500));
    _expectRings(4);
  });

  testWidgets('reduced motion: no ring, and one that runs stops at once', (
    tester,
  ) async {
    await tester.pumpWidget(_app(reduceMotion: true));
    await tester.tap(find.byKey(_card));
    await tester.pump(const Duration(milliseconds: 100));
    _expectRings(0);
    expect(tester.binding.hasScheduledFrame, isFalse);

    await tester.pumpWidget(_app());
    await tester.tap(find.byKey(_card));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    _expectRings(1);
    await tester.pumpWidget(_app(reduceMotion: true));
    _expectRings(0);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('ripples turned off: no ring, and one that runs stops at '
      'once', (tester) async {
    await tester.pumpWidget(_app());
    await tester.tap(find.byKey(_card));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    _expectRings(1);
    await tester.pumpWidget(_app(ripples: false));
    _expectRings(0);
    await tester.tap(find.byKey(_card));
    await tester.pump(const Duration(milliseconds: 100));
    _expectRings(0);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('a lily pad near a touch sways as the ring passes, then lies '
      'still; never with reduced motion', (tester) async {
    Widget pond({bool reduceMotion = false}) => MaterialApp(
      theme: _dark,
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduceMotion),
        child: const Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 400,
            height: 600,
            child: PondWater(
              child: Stack(
                children: [
                  // 60 px and 300 px from the touch.
                  Positioned(left: 130, top: 270, child: _Pad('near')),
                  Positioned(left: 70, top: 510, child: _Pad('far')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    // Its top left corner moves when it turns.
    double turn(String name) =>
        tester.getTopLeft(find.byKey(ValueKey(name))).dy;
    Future<double> widest(String name, double still) async {
      var most = 0.0;
      for (var i = 0; i < 50; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        most = math.max(most, (turn(name) - still).abs());
      }
      return most;
    }

    await tester.pumpWidget(pond());
    final (near, far) = (turn('near'), turn('far'));
    await tester.tapAt(const Offset(100, 300));
    await tester.pump();
    expect(await widest('near', near), inInclusiveRange(.5, 6));
    expect(turn('near'), near);
    await tester.tapAt(const Offset(100, 300));
    await tester.pump();
    expect(await widest('far', far), 0);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.binding.hasScheduledFrame, isFalse);

    await tester.pumpWidget(pond(reduceMotion: true));
    await tester.tapAt(const Offset(100, 300));
    await tester.pump();
    expect(await widest('near', near), 0);
  });

  testWidgets('a hidden screen or an app in the background draws no ring', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.tap(find.byKey(_card));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await tester.pumpWidget(_app(visible: false));
    expect(tester.binding.transientCallbackCount, 0);

    // Back on the screen long after: the rings do not start again.
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpWidget(_app());
    await tester.pump();
    await tester.pump();
    _expectRings(0);

    await tester.tap(find.byKey(_card));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('a voice sends waves from its element, stronger when it is '
      'louder, and the water is still again after it', (tester) async {
    final voice = ValueNotifier(0.0);
    addTearDown(voice.dispose);
    await tester.pumpWidget(_app(voice: voice));
    await tester.pump(const Duration(seconds: 1));
    _expectRings(0);

    double stroke() {
      late double width;
      expect(
        _rings,
        paints..something((method, arguments) {
          if (method != #drawCircle) return false;
          expect(arguments[0], const Offset(200, 300));
          expect(arguments[1] as double, greaterThanOrEqualTo(60));
          width = (arguments[2] as Paint).strokeWidth;
          return true;
        }),
      );
      return width;
    }

    voice.value = .2;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    _expectRings(1);
    final quiet = stroke();
    voice.value = 0;
    await tester.pumpAndSettle();
    _expectRings(0);

    voice.value = 1;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    _expectRings(1);
    expect(stroke(), greaterThan(quiet));

    voice.value = 0;
    await tester.pumpAndSettle();
    _expectRings(0);
  });

  testWidgets('a voice that stays as loud keeps sending waves', (tester) async {
    final voice = ValueNotifier(0.0);
    addTearDown(voice.dispose);
    await tester.pumpWidget(_app(voice: voice));
    voice.value = 1;
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    _expectRings(3);
    voice.value = 0;
    await tester.pumpAndSettle();
    _expectRings(0);
  });

  testWidgets('a long voice sends one wave after the other, never a full '
      'water', (tester) async {
    final voice = ValueNotifier(0.0);
    addTearDown(voice.dispose);
    await tester.pumpWidget(_app(voice: voice));
    var most = 0;
    for (var i = 0; i < 100; i++) {
      voice.value = i.isEven ? .6 : .8;
      await tester.pump(const Duration(milliseconds: 40));
      var count = 0;
      while (count < 20) {
        try {
          _expectRings(count);
          break;
        } on TestFailure {
          count++;
        }
      }
      most = math.max(most, count);
    }
    expect(most, inInclusiveRange(3, 8));
    voice.value = 0;
    await tester.pumpAndSettle();
  });

  for (final (name, reduceMotion, ripples) in [
    ('reduced motion', true, true),
    ('ripples turned off', false, false),
  ]) {
    testWidgets('$name: a voice sends no wave', (tester) async {
      final voice = ValueNotifier(0.0);
      addTearDown(voice.dispose);
      await tester.pumpWidget(
        _app(voice: voice, reduceMotion: reduceMotion, ripples: ripples),
      );
      voice.value = 1;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      _expectRings(0);
    });
  }

  testWidgets('text stays readable over the waves of a voice', (tester) async {
    for (final (dark, palette) in [
      (true, PondPalette.dark),
      (false, PondPalette.light),
    ]) {
      final voice = ValueNotifier(0.0);
      addTearDown(voice.dispose);
      await tester.pumpWidget(_app(dark: dark, voice: voice));
      for (var i = 0; i < 20; i++) {
        voice.value = i.isEven ? 1 : .9;
        await tester.pump(const Duration(milliseconds: 100));
      }
      final pixel = await _pixels(tester);
      final seen = <Color>{};
      for (var y = 345; y < 600; y++) {
        seen.add(pixel(200, y));
        expect(
          _contrast(palette.onWater, pixel(200, y)),
          greaterThanOrEqualTo(4.5),
        );
      }
      expect(seen.length, greaterThan(3), reason: 'no wave crossed the line');
      voice.value = 0;
      await tester.pumpAndSettle();
    }
  });

  testWidgets('a card that sends rings works on a screen without water', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: PondTouch(
          child: GestureDetector(
            onTap: () => taps++,
            child: const ColoredBox(color: Colors.white, key: _card),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(_card));
    expect(taps, 1);
  });
}

class _Pad extends StatelessWidget {
  const _Pad(this.name);

  final String name;

  @override
  Widget build(BuildContext context) =>
      PondSway(child: SizedBox.square(key: ValueKey(name), dimension: 60));
}
