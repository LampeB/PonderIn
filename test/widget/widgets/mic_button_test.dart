import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/theme/app_theme.dart';
import 'package:ponderin/core/theme/pond_palette.dart';
import 'package:ponderin/presentation/widgets/mic_button.dart';

void main() {
  Future<void> pumpMic(
    WidgetTester tester, {
    required bool listening,
    bool analyzing = false,
    bool reduceMotion = false,
    ValueListenable<double>? level,
    VoidCallback? onTap,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduceMotion),
        child: Center(
          child: MicButton(
            label: 'Activer le microphone',
            key: const Key('mic'),
            isListening: listening,
            isAnalyzing: analyzing,
            level: level,
            onTap: onTap ?? () {},
          ),
        ),
      ),
    ),
  );

  final halos = find
      .descendant(
        of: find.byKey(const Key('mic')),
        matching: find.byType(CustomPaint),
      )
      .first;

  // The button is drawn there too.
  void expectHalos(int count) =>
      expect(halos, paintsExactlyCountTimes(#drawPath, count + 1));

  double width(WidgetTester tester) =>
      tester.getRect(find.byType(IconButton)).width;

  Color? background(WidgetTester tester) => tester
      .widget<IconButton>(find.byType(IconButton))
      .style!
      .backgroundColor!
      .resolve({});

  testWidgets('the ready microphone is large, plain and takes a tap', (
    tester,
  ) async {
    var taps = 0;
    await pumpMic(tester, listening: false, onTap: () => taps++);
    expect(find.byIcon(Icons.mic_none), findsOneWidget);
    expect(tester.getSize(find.byType(IconButton)), const Size(96, 96));
    expect(background(tester), PondPalette.action);
    expectHalos(0);
    await tester.tap(find.byKey(const Key('mic')));
    expect(taps, 1);
  });

  testWidgets('the listening microphone has still halos and takes no tap', (
    tester,
  ) async {
    var taps = 0;
    await pumpMic(tester, listening: false, onTap: () => taps++);
    final place = tester.getRect(find.byType(IconButton));
    await pumpMic(tester, listening: true, onTap: () => taps++);
    expect(find.byIcon(Icons.mic), findsOneWidget);
    expectHalos(2);
    expect(tester.getRect(find.byType(IconButton)), place);
    await tester.tap(find.byKey(const Key('mic')));
    expect(taps, 0);
    // No animation is left running: the pond is still at rest.
    await tester.pumpAndSettle();
  });

  testWidgets('the listening microphone swells with the voice, then lies still '
      'again', (tester) async {
    final level = ValueNotifier(0.0);
    addTearDown(level.dispose);
    await pumpMic(tester, listening: true, level: level);
    final rest = width(tester);
    final place = tester.getSize(find.byKey(const Key('mic')));

    level.value = .5;
    await tester.pumpAndSettle();
    final spoken = width(tester);
    expect(spoken, greaterThan(rest));
    level.value = 1;
    await tester.pumpAndSettle();
    expect(width(tester), greaterThan(spoken));
    // What is around it does not move.
    expect(tester.getSize(find.byKey(const Key('mic'))), place);

    level.value = 0;
    await tester.pumpAndSettle();
    expect(width(tester), rest);
  });

  testWidgets('a voice measured at every frame still moves the microphone', (
    tester,
  ) async {
    final level = ValueNotifier(0.0);
    addTearDown(level.dispose);
    await pumpMic(tester, listening: true, level: level);
    for (var i = 0; i < 30; i++) {
      level.value = i.isEven ? .8 : .9;
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(width(tester), greaterThan(102));
    level.value = 0;
    await tester.pumpAndSettle();
  });

  testWidgets('a microphone that does not listen ignores the voice', (
    tester,
  ) async {
    final level = ValueNotifier(1.0);
    addTearDown(level.dispose);
    await pumpMic(tester, listening: false, level: level);
    await tester.pumpAndSettle();
    expect(width(tester), 96);
  });

  testWidgets('reduced motion: the halos get stronger, the microphone does not '
      'move', (tester) async {
    final level = ValueNotifier(0.0);
    addTearDown(level.dispose);
    await pumpMic(tester, listening: true, level: level, reduceMotion: true);
    final color = PondPalette.light.label;
    expect(
      halos,
      paints
        ..path(color: color.withValues(alpha: .15))
        ..path(color: color.withValues(alpha: .35)),
    );
    level.value = 1;
    await tester.pumpAndSettle();
    expect(width(tester), 96);
    expect(
      halos,
      paints
        ..path(color: color.withValues(alpha: .3))
        ..path(color: color.withValues(alpha: .7)),
    );
  });

  testWidgets('while the answer is analysed, a ring turns around the '
      'microphone, which takes no tap', (tester) async {
    var taps = 0;
    final level = ValueNotifier(1.0);
    addTearDown(level.dispose);
    await pumpMic(
      tester,
      listening: true,
      analyzing: true,
      level: level,
      onTap: () => taps++,
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byIcon(Icons.hourglass_top_rounded), findsOneWidget);
    expect(find.byIcon(Icons.mic), findsNothing);
    expectHalos(0);
    expect(width(tester), 96);
    await tester.tap(find.byKey(const Key('mic')));
    expect(taps, 0);

    // Under reduced motion the ring is full and still.
    await pumpMic(tester, listening: true, analyzing: true, reduceMotion: true);
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
}
