import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/widgets.dart';

import 'languages.dart' show uiLocaleCode;

/// A whole number in the interface language's format, its CLDR pattern:
/// "1,500" in English, Japanese and Korean, "1\u202f500" (narrow no-break
/// space) in French, "1.500" in German, Spanish and Italian.
String formatCount(BuildContext context, num value) =>
    NumberFormat.decimalPattern(uiLocaleCode(context)).format(value);

/// A percentage given in points, as the interface language writes it:
/// "25%" in English, Italian, Japanese and Korean, "25\u00a0%" (no-break
/// space) in French, German and Spanish.
String formatPercent(BuildContext context, int points) =>
    NumberFormat.percentPattern(uiLocaleCode(context)).format(points / 100);
