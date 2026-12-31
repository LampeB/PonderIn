import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:ponderin/core/theme/pond_text.dart';
import 'package:ponderin/presentation/widgets/hangul_text.dart';

/// Korean inside a text of the pond (docs/design/charte-etang.md, "Type").
void main() {
  Future<Map<String, TextStyle?>> styles(
    WidgetTester tester,
    String locale,
    String text,
  ) async {
    final previous = Intl.defaultLocale;
    Intl.defaultLocale = locale;
    addTearDown(() => Intl.defaultLocale = previous);
    await tester.pumpWidget(
      MaterialApp(home: HangulText(text, style: PondText.body)),
    );
    final found = <String, TextStyle?>{};
    void visit(InlineSpan span, TextStyle? style) {
      if (span is! TextSpan) return;
      final own = style?.merge(span.style) ?? span.style;
      if (span.text case final text?) found[text] = own;
      for (final child in span.children ?? const <InlineSpan>[]) {
        visit(child, own);
      }
    }

    visit(tester.widget<RichText>(find.byType(RichText)).text, null);
    return found;
  }

  testWidgets('only the Korean of a text takes the Korean style', (
    tester,
  ) async {
    final found = await styles(tester, 'fr', 'Après 물, on dit 은.');
    expect(found['Après ']!.fontSize, PondText.body.fontSize);
    expect(found['물']!.fontSize, PondText.koreanTitle.fontSize);
    expect(found['물']!.fontFamily, PondText.koreanTitle.fontFamily);
    expect(found['은.']!.fontSize, PondText.koreanTitle.fontSize);
  });

  testWidgets('with the interface in Korean, the text keeps its style', (
    tester,
  ) async {
    final found = await styles(tester, 'ko', '카드 뒤집기');
    expect(found['카드 뒤집기']!.fontSize, PondText.body.fontSize);
    expect(found['카드 뒤집기']!.fontFamily, PondText.body.fontFamily);
  });
}
