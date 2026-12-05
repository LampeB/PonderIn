import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_kr/presentation/widgets/two_finger_long_press.dart';

void main() {
  late int triggered;
  late int tapped;

  Future<void> pump(WidgetTester tester) async {
    triggered = 0;
    tapped = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: TwoFingerLongPress(
          onTriggered: () => triggered++,
          child: Scaffold(
            body: ListView(
              children: [
                for (var i = 0; i < 40; i++)
                  ListTile(title: Text('row $i'), onTap: () => tapped++),
              ],
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('two fingers held still for 1.5 s trigger once', (tester) async {
    await pump(tester);
    final a = await tester.startGesture(const Offset(100, 100), pointer: 1);
    final b = await tester.startGesture(const Offset(200, 100), pointer: 2);
    await tester.pump(const Duration(milliseconds: 1400));
    expect(triggered, 0);
    await a.moveBy(const Offset(5, 5));
    await tester.pump(const Duration(milliseconds: 200));
    expect(triggered, 1);
    await tester.pump(const Duration(seconds: 3));
    expect(triggered, 1);
    await a.up();
    await b.up();
  });

  testWidgets('one finger, a lift, a pinch or a third finger cancel it', (
    tester,
  ) async {
    await pump(tester);
    final one = await tester.startGesture(const Offset(100, 300), pointer: 1);
    await tester.pump(const Duration(seconds: 2));
    await one.up();

    final a = await tester.startGesture(const Offset(100, 100), pointer: 2);
    final b = await tester.startGesture(const Offset(200, 100), pointer: 3);
    await tester.pump(const Duration(milliseconds: 500));
    await b.up();
    await tester.pump(const Duration(seconds: 2));
    await a.up();

    final c = await tester.startGesture(const Offset(100, 100), pointer: 4);
    final d = await tester.startGesture(const Offset(200, 100), pointer: 5);
    await tester.pump(const Duration(milliseconds: 500));
    await d.moveBy(const Offset(40, 0));
    await tester.pump(const Duration(seconds: 2));
    await c.up();
    await d.up();

    final e = await tester.startGesture(const Offset(100, 100), pointer: 6);
    final f = await tester.startGesture(const Offset(200, 100), pointer: 7);
    final g = await tester.startGesture(const Offset(150, 200), pointer: 8);
    await tester.pump(const Duration(seconds: 2));
    await e.up();
    await f.up();
    await g.up();

    expect(triggered, 0);
  });

  testWidgets('taps and scrolls below keep working', (tester) async {
    await pump(tester);
    await tester.tap(find.text('row 1'));
    expect(tapped, 1);
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(find.text('row 0'), findsNothing);
    expect(triggered, 0);
  });

  testWidgets('a trigger cancels the tap the two fingers started below', (
    tester,
  ) async {
    await pump(tester);
    final center = tester.getCenter(find.text('row 1'));
    final a = await tester.startGesture(center, pointer: 21);
    final b = await tester.startGesture(
      center + const Offset(30, 0),
      pointer: 22,
    );
    await tester.pump(const Duration(milliseconds: 1600));
    expect(triggered, 1);
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
    expect(tapped, 0);
  });
}
