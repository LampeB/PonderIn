// The settings `main()` applies so the interface fonts work with no network
// (V1-07, behaviours OFF-05 to OFF-07): no download, the fonts' licence in
// the licence page, and a startup that never fails on the Hangul fallback.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ponderin/core/theme/bundled_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() => GoogleFonts.config.allowRuntimeFetching = true);

  test('the app never downloads a font and shows the fonts licence', () async {
    await configureBundledFonts();

    expect(GoogleFonts.config.allowRuntimeFetching, isFalse);
    final licences = await LicenseRegistry.licenses
        .where((entry) => entry.packages.contains('google_fonts'))
        .toList();
    expect(licences, isNotEmpty);
    expect(
      licences.last.paragraphs.map((p) => p.text).join('\n'),
      contains('SIL OPEN FONT LICENSE Version 1.1'),
    );
  });

  test('loads the bundled Korean font as the Hangul fallback', () async {
    final bundle = _RecordingBundle();
    final logged = <String>[];
    final print = debugPrint;
    debugPrint = (message, {wrapWidth}) => logged.add(message ?? '');
    try {
      await configureBundledFonts(bundle: bundle);
    } finally {
      debugPrint = print;
    }
    expect(bundle.loaded, contains(hangulFallbackFont));
    expect(logged.where((line) => line.startsWith('[fonts]')), isEmpty);
  });

  test('a missing Hangul fallback never stops the app from starting', () async {
    await expectLater(configureBundledFonts(bundle: _EmptyBundle()), completes);
    expect(GoogleFonts.config.allowRuntimeFetching, isFalse);
  });

  test('every font file the app uses ships in its assets', () async {
    final assets = (await AssetManifest.loadFromAssetBundle(
      rootBundle,
    )).listAssets();
    // The weights the interface draws (the flow tests' font requests of
    // 13 December 2026, see docs/design/bundled-fonts.md).
    const used = [
      'Figtree-Regular', 'Figtree-Medium', 'Figtree-SemiBold', //
      'Figtree-Bold', 'Figtree-ExtraBold', 'SpaceGrotesk-Regular',
      'SpaceGrotesk-SemiBold', 'SpaceGrotesk-Bold', 'SpaceMono-Regular',
      'SpaceMono-Bold', 'DMSerifDisplay-Regular', 'NotoSansKR-Medium',
      'NotoSansKR-SemiBold', 'NotoSansKR-Bold', 'NotoSerifKR-SemiBold',
    ];
    expect(assets, containsAll(['$bundledFontsFolder/OFL.txt']));
    for (final font in used) {
      expect(assets, contains('$bundledFontsFolder/$font.ttf'));
    }
    expect(assets, contains(hangulFallbackFont));
    // Nothing else lands in the folder: each file ships in every install.
    expect(
      Directory(
        bundledFontsFolder,
      ).listSync().map((f) => f.uri.pathSegments.last),
      unorderedEquals([...used.map((f) => '$f.ttf'), 'OFL.txt']),
    );
  });
}

/// The app's assets, recording each file loaded.
class _RecordingBundle extends CachingAssetBundle {
  final loaded = <String>[];

  @override
  Future<ByteData> load(String key) {
    loaded.add(key);
    return rootBundle.load(key);
  }
}

class _EmptyBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) =>
      Future.error(FlutterError('no asset $key'));
}
