// Layer F — Offline resources: a V1 journey sends nothing over the network,
// speaks of no synchronisation, and the interface and Hangul fonts come with
// the app.
//
// Known defects, recorded and not fixed here (V1-04, V1-07): the app still
// calls the account's server at start-up and after a session, and every
// interface font is a google_fonts family downloaded at first display, the
// Korean one included; no font file ships with the app. Requests are
// recorded by the flow app (`flowRequests`): nothing leaves the host. Only
// Dart HTTP clients are seen (Supabase, google_fonts, `dart:io`): native
// SDKs talk through platform channels, and `main()` (RevenueCat's
// configuration) is not run by the flow app. The glyphs themselves are
// checked by the golden captures (lot F) once the fonts ship.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: implementation_imports
import 'package:google_fonts/src/google_fonts_family_with_variant.dart';
// ignore: implementation_imports
import 'package:google_fonts/src/google_fonts_variant.dart';
import 'package:vocab_kr/core/widget_keys.dart';

import '../helpers/flow_app.dart';

void main() {
  testWidgets('a V1 journey without network still sends requests to the '
      'account server and for fonts (known defect)', (tester) async {
    await launchFlowApp(tester, network: false);
    await _journey(tester, onScreen: (_) async {});
    final hosts = {for (final url in flowRequests) url.host};
    final serverPaths = {
      for (final url in flowRequests)
        if (url.host == 'offline.example.test') url.path,
    };
    await _close(tester);

    // OFF-05, current behaviour. When V1-04 and V1-07 land, this test must
    // expect no request at all: `expect(flowRequests, isEmpty)`. That alone
    // will not prove the real start-up (`main()`: Supabase's own settings,
    // RevenueCat), which the flow app does not run: check it with V1-04.
    expect(hosts, {'offline.example.test', 'fonts.gstatic.com'});
    expect(
      serverPaths,
      containsAll(['/rest/v1/profiles', '/rest/v1/rpc/record_study_day']),
    );
  });

  testWidgets('without network the banner still speaks of synchronisation '
      '(known defect)', (tester) async {
    final seen = <Set<String>>[];
    await launchFlowApp(tester, network: false);
    await _journey(
      tester,
      onScreen: (tester) async {
        final onThisScreen = <String>{};
        for (final element in find.byType(RichText).evaluate()) {
          final text = (element.widget as RichText).text.toPlainText();
          if (text.toLowerCase().contains('synchronis')) {
            onThisScreen.add(text);
          }
        }
        seen.add(onThisScreen);
      },
    );
    await _close(tester);
    // OFF-11, current behaviour: the offline banner is the only text that
    // mentions synchronisation. It shows on home, on the new list and on the
    // list after the session, not on the session card nor on its summary.
    // With V1-06 the banner goes and every screen must be empty.
    const banner = {
      'Pas de connexion — les changements se synchroniseront en ligne.',
    };
    expect(seen, [banner, banner, isEmpty, isEmpty, banner]);
  });

  testWidgets('the interface fonts do not ship with the app and are '
      'downloaded at first display (known defect)', (tester) async {
    final used = <String>{};
    await launchFlowApp(tester, network: false);
    await _journey(
      tester,
      onScreen: (tester) async => used.addAll(_fontFamilies(tester)),
    );
    final bundled = await _bundledFamilies(tester, used);
    final fontHosts = {for (final url in flowRequests) url.host};
    await _close(tester);

    // OFF-06, current behaviour: only the icon font ships. When V1-07
    // lands, this test must expect `used.difference(bundled)` to be empty.
    expect(used, containsAll(['SpaceGrotesk_regular', 'SpaceMono_700']));
    expect(bundled, {'MaterialIcons'});
    expect(used.difference(bundled), isNotEmpty);
    expect(fontHosts, contains('fonts.gstatic.com'));
  });

  test('a google_fonts family ships only with its own weight and style', () {
    const assets = [
      'assets/fonts/NotoSansKR-Thin.ttf',
      'fonts/SpaceMono-Bold.otf',
    ];
    expect(_shipsGoogleFont('NotoSansKR_500', assets), isFalse);
    expect(_shipsGoogleFont('NotoSansKR_100', assets), isTrue);
    expect(_shipsGoogleFont('SpaceMono_700', assets), isTrue);
    expect(_shipsGoogleFont('SpaceMono_700italic', assets), isFalse);
  });

  testWidgets('the Hangul font does not ship with the app (known defect)', (
    tester,
  ) async {
    await launchFlowApp(tester, network: false);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    await openNewFlowList(tester, _list);
    await addFlowWord(tester, 'pomme', '사과');
    final hangul = _fontFamilies(tester, containing: '사과');
    final bundled = await _bundledFamilies(tester, hangul);
    await _close(tester);

    // OFF-07, current behaviour: the Korean word's family is downloaded,
    // so a phone without a Korean system font shows boxes until it is.
    // When V1-07 lands, this test must expect every family to be bundled.
    expect(hangul, isNotEmpty);
    expect(hangul.intersection(bundled), isEmpty);
  });
}

const _list = 'Au marché';

/// Home, a new list with two words, a flashcard session to its summary and
/// the list after it; [onScreen] runs on each screen.
Future<void> _journey(
  WidgetTester tester, {
  required Future<void> Function(WidgetTester) onScreen,
}) async {
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
  await settleFlow(tester);
  await onScreen(tester);
  await openNewFlowList(tester, _list);
  await addFlowWord(tester, 'pomme', '사과');
  await addFlowWord(tester, 'poire', '배');
  await onScreen(tester);
  await tapFlow(tester, find.text('Pratique libre'));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));
  await onScreen(tester);
  await answerFlashcards(tester);
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
  await settleFlow(tester);
  await onScreen(tester);
  await tapFlow(tester, byFlowKey(WidgetKeys.summaryDone));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
  await settleFlow(tester);
  await onScreen(tester);
}

Future<void> _close(WidgetTester tester) async {
  await closeFlowApp(tester);
  // The failed server requests leave timers behind: let them fire.
  await tester.pump(const Duration(minutes: 5));
}

/// The font families of the painted texts on screen, or of those holding
/// [containing].
Set<String> _fontFamilies(WidgetTester tester, {String? containing}) => {
  for (final element in find.byType(RichText).evaluate())
    if (containing == null ||
        (element.widget as RichText).text.toPlainText().contains(containing))
      ..._spanFamilies((element.widget as RichText).text),
};

Set<String> _spanFamilies(InlineSpan root) {
  final families = <String>{};
  root.visitChildren((span) {
    final family = span.style?.fontFamily;
    if (family != null && span.toPlainText().trim().isNotEmpty) {
      families.add(family);
    }
    return true;
  });
  return families;
}

/// Which of [families] ship with the app: declared in the font manifest,
/// or a google_fonts family (`Name_variant`) whose file is among the assets,
/// found as google_fonts finds it before any download (a path ending with
/// `Name-Variant`, `.ttf` or `.otf`).
Future<Set<String>> _bundledFamilies(
  WidgetTester tester,
  Set<String> families,
) async {
  final (manifest, assets) = (await tester.runAsync(() async {
    final fonts = await rootBundle.loadString('FontManifest.json');
    final assets = await AssetManifest.loadFromAssetBundle(rootBundle);
    return (fonts, assets.listAssets());
  }))!;
  final declared = {
    for (final entry in jsonDecode(manifest) as List)
      (entry as Map<String, dynamic>)['family'] as String,
  };
  return {
    for (final family in families)
      if (declared.contains(family) || _shipsGoogleFont(family, assets)) family,
  };
}

bool _shipsGoogleFont(String family, List<String> assets) {
  final split = family.lastIndexOf('_');
  if (split < 0) return false;
  final prefix = GoogleFontsFamilyWithVariant(
    family: family.substring(0, split),
    googleFontsVariant: GoogleFontsVariant.fromString(
      family.substring(split + 1),
    ),
  ).toApiFilenamePrefix();
  return assets.any(
    (asset) => ['.ttf', '.otf'].any(
      (extension) =>
          asset.endsWith(extension) &&
          asset.substring(0, asset.length - extension.length).endsWith(prefix),
    ),
  );
}
