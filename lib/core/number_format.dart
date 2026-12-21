import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/widgets.dart';

import 'languages.dart' show uiLocaleCode;

/// A whole number in the interface language's format (digit grouping:
/// "1,500" in English, "1 500" in French).
String formatCount(BuildContext context, num value) =>
    NumberFormat.decimalPattern(uiLocaleCode(context)).format(value);

/// A percentage given in points (25 → "25%" in English, "25 %" in French,
/// with the no-break space the language uses before the sign).
String formatPercent(BuildContext context, int points) =>
    NumberFormat.percentPattern(uiLocaleCode(context)).format(points / 100);
