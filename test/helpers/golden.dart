// Shared helpers for the Golden layer (test/golden/): the flow app of
// test/flows/ (`launchFlowApp`), with the interface fonts the app ships in
// assets/google_fonts/ (V1-07), captured at three screen sizes in the light
// and the dark theme.
//
// Linux is the only reference: the captures are written on Linux (the
// "Golden captures" workflow started by hand with "update", or a Linux machine), and the golden tests run only
// when asked for (`flutter test --tags golden`), see dart_test.yaml.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:ponderin/core/theme/bundled_fonts.dart';
import 'package:ponderin/core/widget_keys.dart';

import 'flow_app.dart';

/// The tag of every golden test, left out of a plain `flutter test`.
const goldenTag = 'golden';

/// The three screen sizes of every capture, in logical pixels, captured at a
/// device pixel ratio of 2.
enum GoldenSize {
  /// The smallest phone the app supports (iPhone SE, first generation).
  small(Size(320, 568)),

  /// A common phone.
  phone(Size(393, 852)),

  /// A tablet held upright.
  tablet(Size(800, 1280));

  const GoldenSize(this.logical);

  final Size logical;
}

/// A capture keeps one colour level out of this many on each channel. The
/// water of the pond is a gradient: with all its shades, a PNG weighs over
/// three times more.
const _colourStep = 8;

/// One golden test: the screen size and the theme it captures.
class GoldenCamera {
  GoldenCamera(this.tester, this.size, this.theme);

  final WidgetTester tester;
  final GoldenSize size;
  final ThemeMode theme;

  /// Launches the flow app in this camera's theme and screen size, up to
  /// its home screen.
  /// [preferences] are the saved preferences of the launch, as in
  /// [launchFlowApp].
  /// With [resized] false, the app keeps the flow app's default phone until
  /// [resize] is called: on the small screen, a step such as finding a new
  /// list among the starter lists needs the room.
  Future<FlowApp> launch({
    Map<String, Object> preferences = const {},
    bool resized = true,
    File? databaseFile,
  }) async {
    final app = await launchFlowApp(
      tester,
      preferences: {...preferences, 'settings_theme_mode': theme.name},
      databaseFile: databaseFile,
    );
    if (resized) resize();
    await _home(app);
    return app;
  }

  /// Launches a new install, which stops at the first launch screen.
  /// [storage] can run out during the journey, as in [launchFlowApp].
  Future<FlowApp> firstLaunch({FlowStorage? storage}) async {
    final app = await launchFlowApp(
      tester,
      profileId: null,
      preferences: {'settings_theme_mode': theme.name},
      storage: storage,
    );
    resize();
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenFirstLaunch));
    return app;
  }

  /// Closes [app] and opens it again on the same database file and saved
  /// preferences ([relaunchFlowApp]), in this camera's screen size.
  Future<FlowApp> relaunch(FlowApp app) async {
    final again = await relaunchFlowApp(tester, app);
    resize();
    await _home(again);
    return again;
  }

  Future<void> _home(FlowApp app) async {
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    // The starter lists are seeded with the clock of the moment, in seconds:
    // when seeding crosses a second, the latest of them (the home screen's
    // list of the day) changes from run to run. One time for all of them
    // keeps the order of the seed.
    await whileFlowSettles(
      tester,
      app.db.customUpdate(
        'UPDATE vocabulary_lists SET updated_at = '
        '(SELECT MIN(updated_at) FROM vocabulary_lists)',
        updates: {app.db.vocabularyListsTable},
      ),
    );
  }

  /// Sets this camera's screen size again, after a step that changed it.
  void resize() {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = size.logical * 2;
    // "Reduce motion", as a learner can ask the phone: the pond's endless
    // ripples stop, so a capture does not depend on the frame it is taken.
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }

  /// Compares the whole screen with the capture
  /// `test/golden/goldens/<screen>/<size>_<theme>.png`, once the app is
  /// ready and settled and its fonts are loaded. [screen] starts with the
  /// number of its feature in the behaviour catalogue
  /// (docs/tests/behaviours.md), as `04-home`. [ready] finds what the
  /// screen shows once its data is loaded (a list name, a count): the
  /// capture waits for it, and for every loading text and spinner to go.
  /// [loadingBehind]: the screen under a sheet or dialog shows a loading
  /// text on purpose (Prepare a session stops reading its counts while
  /// another route covers it), so loading texts do not hold the capture;
  /// [ready] still does.
  Future<void> shot(
    String screen, {
    required Finder ready,
    bool loadingBehind = false,
  }) async {
    await pumpUntilFound(tester, ready, what: '$screen ready: $ready');
    // A blinking text cursor never settles: the capture shows the field
    // with what is typed, without the focus.
    FocusManager.instance.primaryFocus?.unfocus();
    final image = await _settle(screen, ready, loadingBehind);
    addTearDown(image.dispose);
    final downloads = [
      for (final request in flowRequests)
        if (request.host == 'fonts.gstatic.com') request,
    ];
    expect(
      downloads,
      isEmpty,
      reason: 'every font of $screen ships with the app',
    );
    await expectLater(
      image,
      matchesGoldenFile('goldens/$screen/${size.name}_${theme.name}.png'),
    );
  }

  /// Waits until the screen is ready and stops changing: [ready] still
  /// found, no loading text or spinner of the app on screen, and three
  /// identical images in a row (the app's real work, Drift, asset loads and
  /// fonts, ends after a varying number of frames). Returns that image, with
  /// fewer colours ([_fewerColours]).
  Future<ui.Image> _settle(
    String screen,
    Finder ready,
    bool loadingBehind,
  ) async {
    final root = find.byType(EasyLocalization);
    final loading = find.byWidgetPredicate(
      (widget) =>
          (widget is ProgressIndicator && widget.value == null) ||
          (widget is Text && _loadingTexts.contains(widget.data)),
    );
    List<int>? previous;
    var same = 0;
    for (var round = 0; round < 40; round++) {
      await settleFlow(tester, rounds: 3);
      await tester.runAsync(GoogleFonts.pendingFonts);
      await tester.pump();
      if (ready.evaluate().isEmpty ||
          (!loadingBehind && loading.evaluate().isNotEmpty)) {
        previous = null;
        same = 0;
        continue;
      }
      final (pixels, width, height) = (await tester.runAsync(() async {
        final image = await captureImage(root.evaluate().single);
        final data = await image.toByteData();
        final (width, height) = (image.width, image.height);
        image.dispose();
        return (data!.buffer.asUint8List(), width, height);
      }))!;
      same = previous != null && listEquals(previous, pixels) ? same + 1 : 0;
      if (same == 2) {
        return (await tester.runAsync(
          () => _fewerColours(pixels, width, height),
        ))!;
      }
      previous = pixels;
    }
    fail(
      '$screen never settled in 40 rounds: still loading, $ready gone, or '
      'an endless animation',
    );
  }
}

/// The image of [pixels] (RGBA, opaque) with each red, green and blue level
/// rounded to the nearest multiple of [_colourStep].
Future<ui.Image> _fewerColours(Uint8List pixels, int width, int height) {
  final rounded = Uint8List.fromList(pixels);
  for (var i = 0; i < rounded.length; i++) {
    if (i % 4 == 3) continue; // opacity
    final level = (rounded[i] + _colourStep ~/ 2) ~/ _colourStep * _colourStep;
    rounded[i] = level > 255 ? 255 : level;
  }
  final image = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    rounded,
    width,
    height,
    ui.PixelFormat.rgba8888,
    image.complete,
  );
  return image.future;
}

/// The app's loading texts in every interface language (translation keys
/// ending in `_loading` or holding `.loading_`, error texts left out): a
/// capture never shows one.
final Set<String> _loadingTexts = () {
  final texts = <String>{};
  void walk(Map<String, dynamic> node, String path) {
    for (final MapEntry(:key, :value) in node.entries) {
      final name = path.isEmpty ? key : '$path.$key';
      if (value is Map<String, dynamic>) {
        walk(value, name);
      } else if (value is String &&
          (name.endsWith('_loading') || name.contains('.loading_')) &&
          !name.contains('error')) {
        texts.add(value);
      }
    }
  }

  for (final file in Directory('assets/translations').listSync()) {
    if (file is File && file.path.endsWith('.json')) {
      walk(jsonDecode(file.readAsStringSync()) as Map<String, dynamic>, '');
    }
  }
  return texts;
}();

/// Loads the fonts the app bundles (its FontManifest.json: the Material and
/// Cupertino icons), which `flutter test` leaves out: without them every
/// icon is a box. Loaded once for the test process.
Future<void> _loadBundledFonts() async {
  if (_bundledFontsLoaded) return;
  final manifest =
      jsonDecode(await rootBundle.loadString('FontManifest.json'))
          as List<Object?>;
  for (final family in manifest.cast<Map<String, Object?>>()) {
    final loader = FontLoader(family['family']! as String);
    for (final font
        in (family['fonts']! as List<Object?>).cast<Map<String, Object?>>()) {
      loader.addFont(rootBundle.load(font['asset']! as String));
    }
    await loader.load();
  }
  // A phone draws a character its font lacks with a system font: Hangul in
  // a Latin interface font (a language name, a word the learner typed). The
  // app loads its bundled Korean font under each Latin family's name, as
  // `main()` does. Emoji have no such font in the captures: they show as
  // boxes (docs/tests/writing-tests.md, "Golden layer").
  await configureBundledFonts();
  _bundledFontsLoaded = true;
}

var _bundledFontsLoaded = false;

/// Declares six golden tests, one per screen size and theme, each one
/// running [journey] with its [GoldenCamera]. Called in a `group` that names
/// the journey, so the behaviour catalogue can cite it
/// (`golden/<file>#<group title>`).
void goldenJourney(Future<void> Function(GoldenCamera camera) journey) {
  for (final size in GoldenSize.values) {
    for (final theme in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('${size.name}, ${theme.name}', (tester) async {
        GoogleFonts.config.allowRuntimeFetching = false;
        addTearDown(() => GoogleFonts.config.allowRuntimeFetching = true);
        await tester.runAsync(_loadBundledFonts);
        await journey(GoldenCamera(tester, size, theme));
        await closeFlowApp(tester);
      }, tags: goldenTag);
    }
  }
}
