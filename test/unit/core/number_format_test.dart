// STAT-08 (V1-13): counts and percentages follow the interface language,
// in each of the 7 shipped languages.
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/number_format.dart';

void main() {
  const expected = {
    'fr': ('1\u202f500', '25\u00a0%'),
    'de': ('1.500', '25\u00a0%'),
    'es': ('1.500', '25\u00a0%'),
    'en': ('1,500', '25%'),
    'it': ('1.500', '25%'),
    'ja': ('1,500', '25%'),
    'ko': ('1,500', '25%'),
  };

  for (final MapEntry(key: locale, value: (count, percent))
      in expected.entries) {
    testWidgets('a count and a percentage in the $locale interface', (
      tester,
    ) async {
      final previousLocale = Intl.defaultLocale;
      Intl.defaultLocale = locale;
      addTearDown(() => Intl.defaultLocale = previousLocale);
      late BuildContext context;
      await tester.pumpWidget(
        Builder(
          builder: (built) {
            context = built;
            return const SizedBox();
          },
        ),
      );
      expect(formatCount(context, 1500), count);
      expect(formatPercent(context, 25), percent);
    });
  }
}
