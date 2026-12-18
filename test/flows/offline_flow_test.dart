// Layer F — Offline resources: a V1 journey sends nothing over the network,
// speaks of no synchronisation, and the interface and Hangul fonts come with
// the app.
//
// Since V1-07 every interface font, the Korean ones included, ships in
// assets/google_fonts/ and google_fonts finds it there before any download;
// the account server is gone since V1-04. Requests are recorded by the flow
// app (`flowRequests`): nothing leaves the host. Only Dart HTTP clients are
// seen (google_fonts, `dart:io`): native SDKs talk through platform
// channels, and `main()` is not run by the flow app (its font settings are
// checked in test/unit/core/theme/bundled_fonts_test.dart). The glyphs
// themselves are checked by the golden captures, which use the same files.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: implementation_imports
import 'package:google_fonts/src/google_fonts_family_with_variant.dart';
// ignore: implementation_imports
import 'package:google_fonts/src/google_fonts_variant.dart';
import 'package:ponderin/core/widget_keys.dart';

import '../helpers/flow_app.dart';

void main() {
  testWidgets('a V1 journey without network sends no request at all', (
    tester,
  ) async {
    await launchFlowApp(tester);
    await _journey(tester, onScreen: (_) async {});
    final requests = [...flowRequests];
    await _close(tester);

    // OFF-05: V1-04 removed the account server (no Supabase, no profile, no
    // `record_study_day`) and V1-07 ships the fonts. Native SDKs are not seen
    // here: `main()` no longer configures RevenueCat nor initialises
    // Supabase when accounts are off (AppConfig.accountsEnabled).
    expect(requests, isEmpty);
  });

  testWidgets('without network the banner still speaks of synchronisation '
      '(known defect)', (tester) async {
    final seen = <Set<String>>[];
    await launchFlowApp(tester);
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

  testWidgets('the interface fonts ship with the app and are never '
      'downloaded', (tester) async {
    final used = <String>{};
    await launchFlowApp(tester);
    await _journey(
      tester,
      onScreen: (tester) async => used.addAll(_fontFamilies(tester)),
    );
    final bundled = await _bundledFamilies(tester, used);
    final fontHosts = {for (final url in flowRequests) url.host};
    await _close(tester);

    // OFF-06: every family painted on the journey is in the app's assets.
    expect(used, containsAll(['SpaceGrotesk_regular', 'SpaceMono_700']));
    expect(used.difference(bundled), isEmpty);
    expect(fontHosts, isEmpty);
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

  testWidgets('the Hangul font ships with the app', (tester) async {
    await launchFlowApp(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    await openNewFlowList(tester, _list);
    await addFlowWord(tester, 'pomme', '사과');
    final hangul = _fontFamilies(tester, containing: '사과');
    final bundled = await _bundledFamilies(tester, hangul);
    final requests = [...flowRequests];
    await _close(tester);

    // OFF-07: the Korean word's family ships with the app, so a phone
    // without a Korean system font still draws its glyphs.
    expect(hangul, isNotEmpty);
    expect(
      hangul,
      everyElement(
        anyOf(startsWith('NotoSansKR_'), startsWith('NotoSerifKR_')),
      ),
    );
    expect(hangul.difference(bundled), isEmpty);
    expect(requests, isEmpty);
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
