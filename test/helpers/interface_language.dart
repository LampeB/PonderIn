// The French interface text left on screen after the learner chose another
// interface language (layer F, SETG-03, SETG-04, UI-03, UI-04).
//
// French text is recognised from assets/translations/fr.json: every French
// string that the chosen language translates differently, found anywhere in
// a painted text, a tooltip or a screen-reader label. Learning content (the
// French words of a French → Korean list) is not interface text, nor are the
// starter list names, which are named once, in the interface language of the
// first launch, and editable by the learner since, nor the settings' DEV
// section of debug builds, nor a language named in its own language
// (`Languages.autonym`: "Français" in a pair or language picker reads the same
// in every interface, on purpose). Texts written in the code instead of the
// translation files are not seen here (UI-02).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/languages.dart';
import 'package:ponderin/presentation/screens/pond/pond_pads.dart';

/// The interface strings of [language], by translation key.
Map<String, String> interfaceTranslations(String language) =>
    (jsonDecode(File('assets/translations/$language.json').readAsStringSync())
            as Map<String, dynamic>)
        .map((key, value) => MapEntry(key, value as String));

/// The [language] interface text of [key].
String interfaceText(String language, String key) =>
    interfaceTranslations(language)[key]!;

/// The French interface strings that [language] translates differently, as
/// patterns: a `{…}` placeholder stands for any text. A pattern is searched
/// anywhere in a text, between word boundaries, so that a French string
/// joined in the code with a number or another string is seen too.
class FrenchInterface {
  FrenchInterface(String language) {
    final translated = interfaceTranslations(language);
    for (final MapEntry(key: key, value: text) in interfaceTranslations(
      'fr',
    ).entries) {
      // Starter list names are learner data, named once in the interface
      // language of their creation and editable since: not interface text.
      if (key.startsWith('seed.') || translated[key] == text) continue;
      final literals = text.trim().split(RegExp(r'\{[^}]*\}'));
      // A string made of placeholders only (a date, a count) matches anything.
      if (literals
              .join()
              .replaceAll(RegExp(r'[^\p{L}]', unicode: true), '')
              .length <
          3) {
        continue;
      }
      final pattern = literals.map(RegExp.escape).join('.+?');
      _patterns[key] = RegExp(
        '(?<![\\p{L}\\p{N}])$pattern(?![\\p{L}\\p{N}])',
        dotAll: true,
        unicode: true,
      );
      // The same string in the chosen language: proof that the screen
      // speaks it, not only that it stopped speaking French.
      final chosen = translated[key];
      if (chosen != null && !chosen.contains('{')) {
        _chosen.add(chosen.trim());
      }
    }
  }

  final _patterns = <String, RegExp>{};
  final _chosen = <String>{};

  /// The settings' DEV section, shown in STT diagnostics builds only and
  /// deliberately not translated (settings_screen.dart).
  static const _debugOnly = {
    'Laboratoire STT',
    'Enregistre des mots pour mesurer la reconnaissance',
  };

  /// The interface texts of the screen as built: painted texts, tooltips,
  /// and the labels a screen reader announces.
  Iterable<String> _texts(WidgetTester tester) sync* {
    for (final element in find.byType(RichText).evaluate()) {
      yield (element.widget as RichText).text.toPlainText();
    }
    for (final element in find.byType(Tooltip).evaluate()) {
      final message = (element.widget as Tooltip).message;
      if (message != null) yield message;
    }
    // The label of a leaf of the Pond is a word and its translation, which are
    // learning content, then the state of the word, which is interface text.
    final leaves = {
      for (final element in find.byType(PondPad).evaluate())
        (element.widget as PondPad).label,
    };
    for (final element in find.byType(Semantics).evaluate()) {
      final properties = (element.widget as Semantics).properties;
      for (final text in [
        properties.label,
        properties.hint,
        properties.tooltip,
      ]) {
        if (text == null) continue;
        yield leaves.contains(text) ? text.split('. ').last : text;
      }
    }
  }

  /// Each text on screen that holds French interface text, with the
  /// translation key it comes from.
  List<String> on(WidgetTester tester) => [
    for (final text in _texts(tester).toSet())
      if (!_debugOnly.contains(text))
        for (final MapEntry(key: key, value: pattern) in _patterns.entries)
          if (pattern.hasMatch(_withoutAutonyms(text))) '$key: $text',
  ];

  /// The language names written in their own language, as the pickers show
  /// them whatever the interface language.
  static final _autonyms = RegExp(
    [
      for (final code in Languages.supported)
        '(?<![\\p{L}])${RegExp.escape(Languages.autonym(code))}(?![\\p{L}])',
    ].join('|'),
    unicode: true,
  );

  static String _withoutAutonyms(String text) => text.replaceAll(_autonyms, '');

  /// Checks the screen at each position of each of its vertical scrollables,
  /// top to bottom (a list builds only what is near the viewport), then puts
  /// them back where they were.
  Future<void> expectNone(WidgetTester tester, String where) async {
    final found = <String>{...on(tester)};
    var speaks = _speaks(tester);
    final scrollables = [
      for (final element in find.byType(Scrollable).evaluate())
        if ((element as StatefulElement).state case final ScrollableState state
            when axisDirectionToAxis(state.axisDirection) == Axis.vertical &&
                state.position.hasContentDimensions &&
                state.position.maxScrollExtent > 0)
          state,
    ];
    for (final state in scrollables) {
      if (!state.mounted) continue;
      final position = state.position;
      final start = position.pixels;
      var offset = position.minScrollExtent;
      while (true) {
        position.jumpTo(offset);
        await tester.pump();
        found.addAll(on(tester));
        speaks = speaks || _speaks(tester);
        if (!state.mounted || offset >= position.maxScrollExtent) break;
        offset = (offset + position.viewportDimension * 0.8).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        );
      }
      if (state.mounted) {
        position.jumpTo(start);
        await tester.pump();
      }
    }
    expect(found, isEmpty, reason: 'French interface text on $where');
    expect(speaks, isTrue, reason: 'no text of the chosen language on $where');
  }

  /// Whether a text on screen is one of the chosen language's interface
  /// strings that French says otherwise.
  bool _speaks(WidgetTester tester) =>
      _texts(tester).any((text) => _chosen.contains(text.trim()));
}
