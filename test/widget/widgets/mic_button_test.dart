import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/theme/app_theme.dart';
import 'package:ponderin/core/theme/pond_palette.dart';
import 'package:ponderin/presentation/widgets/mic_button.dart';

void main() {
  Future<void> pumpMic(
    WidgetTester tester, {
    required bool listening,
    required VoidCallback onTap,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Center(
        child: MicButton(
          label: 'Activer le microphone',
          key: const Key('mic'),
          isListening: listening,
          onTap: onTap,
        ),
      ),
    ),
  );

  List<BoxShadow> halos(WidgetTester tester) =>
      (tester
                  .widget<DecoratedBox>(
                    find
                        .descendant(
                          of: find.byKey(const Key('mic')),
                          matching: find.byType(DecoratedBox),
                        )
                        .first,
                  )
                  .decoration
              as BoxDecoration)
          .boxShadow!;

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
    expect(halos(tester), isEmpty);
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
    expect(halos(tester), hasLength(2));
    expect(tester.getRect(find.byType(IconButton)), place);
    await tester.tap(find.byKey(const Key('mic')));
    expect(taps, 0);
    // No animation is left running: the pond is still at rest.
    await tester.pumpAndSettle();
  });
}
