import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

/// Where the interface fonts ship with the app (V1-07, behaviours OFF-05 to
/// OFF-07). `google_fonts` finds each file there by its name
/// (`Family-Variant.ttf`) and loads it from the app's assets, never from
/// fonts.gstatic.com.
const bundledFontsFolder = 'assets/google_fonts';

/// The font a phone draws Hangul with when the interface font has none: a
/// language name (한국어) or a Korean word written in a Latin font.
const hangulFallbackFont = '$bundledFontsFolder/NotoSansKR-Medium.ttf';

/// The `google_fonts` families of the interface that have no Hangul glyph.
/// Each style falls back on its family's name, which takes the Korean font.
const latinInterfaceFamilies = [
  'Figtree',
  'SpaceGrotesk',
  'SpaceMono',
  'DMSerifDisplay',
];

/// Makes the interface fonts work with no network from the first launch:
/// a font missing from the assets is never downloaded (an error, then the
/// system font), the fonts' licence shows in the licence page, and Hangul
/// written in a Latin interface font uses the bundled Korean font instead of
/// boxes on a phone without one.
///
/// Called once by `main()`. A failed fallback load is logged and leaves the
/// system font: it never stops the app from starting.
Future<void> configureBundledFonts({AssetBundle? bundle}) async {
  final assets = bundle ?? rootBundle;
  GoogleFonts.config.allowRuntimeFetching = false;
  LicenseRegistry.addLicense(() async* {
    final licence = await assets.loadString('$bundledFontsFolder/OFL.txt');
    yield LicenseEntryWithLineBreaks(const ['google_fonts'], licence);
  });
  try {
    final korean = assets.load(hangulFallbackFont);
    for (final family in latinInterfaceFamilies) {
      await (FontLoader(family)..addFont(korean)).load();
    }
  } catch (error) {
    debugPrint('[fonts] Hangul fallback not loaded: $error');
  }
}
