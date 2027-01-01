import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/theme/app_theme.dart';
import 'package:ponderin/presentation/widgets/scroll_affordance.dart';

void main() {
  testWidgets(
    'cue follows async content and viewport metrics without a gesture',
    (tester) async {
      final sizes = ValueNotifier<(double, double)>((24, 160));
      addTearDown(sizes.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: ValueListenableBuilder(
              valueListenable: sizes,
              builder: (_, value, _) => SizedBox(
                height: value.$2,
                child: ScrollAffordance(
                  hint: 'More below',
                  child: SizedBox(height: value.$1),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      double cue() =>
          tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity;
      expect(cue(), 0);
      sizes.value = (500, 160);
      await tester.pumpAndSettle();
      expect(cue(), 1);
      sizes.value = (500, 600);
      await tester.pumpAndSettle();
      expect(cue(), 0);
    },
  );

  testWidgets('announces when a reading surface continues below the fold', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: SizedBox(
            height: 160,
            child: ScrollAffordance(
              hint: 'More below',
              child: SizedBox(height: 500),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('More below'), findsOneWidget);
    expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsOneWidget);
  });

  testWidgets('cue hides once the reader scrolls by hand, before the end', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: SizedBox(
            height: 160,
            child: ScrollAffordance(
              hint: 'More below',
              child: SizedBox(height: 500, width: 300),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    double cue() =>
        tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity;
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position;
    // A programmatic scroll (a focused field brought into view) keeps it.
    position.jumpTo(40);
    await tester.pumpAndSettle();
    expect(cue(), 1);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(Scrollable)),
    );
    for (var i = 0; i < 6; i++) {
      await gesture.moveBy(const Offset(0, -10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(position.pixels, lessThan(position.maxScrollExtent));
    expect(cue(), 0);
  });
}
