// Layer F — Interface language: the learner picks English or Korean in the
// settings, then goes through the main V1 screens (each tab, the daily path,
// a new list with its words, a flashcard session to its summary). No French
// interface text is left on any of them, and nothing overflows: an overflow
// is a Flutter error, which fails the test. Each screen is checked at each
// position of its vertical lists, top to bottom.
//
// French text is recognised from assets/translations/fr.json: every French
// string that the chosen language translates differently, found anywhere in
// a painted text, a tooltip or a screen-reader label. Learning content (the
// French words of a French → Korean list) is not interface text, nor are the
// starter list names, which are named once, in the interface language of the
// first launch, and editable by the learner since, nor the settings' DEV
// section of debug builds. Texts written in the code instead of the
// translation files are not seen here (UI-02), nor are snackbars and dialogs.
import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_kr/core/ponderin_localization.dart';
import 'package:vocab_kr/core/widget_keys.dart';

import '../helpers/flow_app.dart';

void main() {
  testWidgets(
    'English chosen in the settings leaves no French interface text and no overflow',
    (tester) => _walk(tester, 'en', 'English'),
  );
  testWidgets(
    'Korean chosen in the settings leaves no French interface text and no overflow',
    (tester) => _walk(tester, 'ko', '한국어'),
  );
  testWidgets('the flow app has the interface languages and the French '
      'fallback of the app', (tester) async {
    await launchFlowApp(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    final flow = tester.widget<EasyLocalization>(find.byType(EasyLocalization));
    // The app's configuration, as PonderinLocalization builds it.
    final shipped =
        const PonderinLocalization(
              child: SizedBox(),
            ).build(tester.element(find.byType(EasyLocalization)))
            as EasyLocalization;
    expect(flow.supportedLocales, shipped.supportedLocales);
    expect(flow.fallbackLocale, shipped.fallbackLocale);
    expect(flow.useFallbackTranslations, shipped.useFallbackTranslations);
    expect(shipped.useFallbackTranslations, isTrue);
    await closeFlowApp(tester);
  });
}

/// Switches the interface to [language] in the settings, then goes through
/// the main screens and a flashcard session to its summary.
Future<void> _walk(WidgetTester tester, String language, String autonym) async {
  final french = _FrenchInterface(language);
  await launchFlowApp(tester);
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
  // Before the switch, the check does see the French interface.
  expect(french.on(tester), isNotEmpty);

  await tapFlow(tester, byFlowKey(WidgetKeys.navTab('profile')));
  await tapFlow(tester, byFlowKey(WidgetKeys.profileTileSettings));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenSettings));
  await tester.scrollUntilVisible(
    find.text("Langue de l'application"),
    300,
    scrollable: find
        .descendant(
          of: byFlowKey(WidgetKeys.screenSettings),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tapFlow(tester, find.text("Langue de l'application"));
  await tapFlow(tester, find.text(autonym));
  // The picker stays open so another language can be tried: its close button
  // already speaks the new language (recette V1, A9).
  final close = byFlowKey(WidgetKeys.settingsLanguageClose);
  expect(
    find.descendant(
      of: close,
      matching: find.text(_tr(language, 'common.close')),
    ),
    findsOneWidget,
  );
  await tapFlow(tester, close);
  await settleFlow(tester);
  expect(
    Localizations.localeOf(
      tester.element(byFlowKey(WidgetKeys.screenSettings)),
    ).languageCode,
    language,
  );
  expect(find.text(_tr(language, 'settings.language_label')), findsWidgets);
  await french.expectNone(tester, 'settings');

  // Each tab.
  for (final tab in ['profile', 'stats', 'grammar', 'lists', 'home']) {
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab(tab)));
    await settleFlow(tester);
    await french.expectNone(tester, 'tab $tab');
  }

  // The daily path.
  await tapFlow(tester, byFlowKey(WidgetKeys.homeDailyPath));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenDailyPath));
  await settleFlow(tester);
  await french.expectNone(tester, 'daily path');
  await tester.binding.handlePopRoute();
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));

  // A new list, its words, and a flashcard session to its summary.
  await openNewFlowList(tester, 'Au marché');
  await french.expectNone(tester, 'new list');
  await addFlowWord(tester, 'pomme', '사과');
  await addFlowWord(tester, 'poire', '배');
  await french.expectNone(tester, 'list with words');
  await tapFlow(tester, find.text(_tr(language, 'course.free_practice')));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));
  await french.expectNone(tester, 'card front');
  await tester.tap(byFlowKey(WidgetKeys.cartesCard));
  await tester.pump(const Duration(milliseconds: 600));
  await settleFlow(tester, rounds: 2);
  await french.expectNone(tester, 'card back and grades');
  await answerFlashcards(tester);
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
  await settleFlow(tester);
  await french.expectNone(tester, 'session summary');
  await tapFlow(tester, byFlowKey(WidgetKeys.summaryDone));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
  await french.expectNone(tester, 'list after the session');
  await closeFlowApp(tester);
}

Map<String, String> _translations(String language) =>
    (jsonDecode(File('assets/translations/$language.json').readAsStringSync())
            as Map<String, dynamic>)
        .map((key, value) => MapEntry(key, value as String));

String _tr(String language, String key) => _translations(language)[key]!;

/// The French interface strings that [language] translates differently, as
/// patterns: a `{…}` placeholder stands for any text. A pattern is searched
/// anywhere in a text, between word boundaries, so that a French string
/// joined in the code with a number or another string is seen too.
class _FrenchInterface {
  _FrenchInterface(String language) {
    final translated = _translations(language);
    for (final MapEntry(key: key, value: text) in _translations('fr').entries) {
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
    }
  }

  final _patterns = <String, RegExp>{};

  /// The settings' DEV section, shown in debug builds only and deliberately
  /// not translated (settings_screen.dart).
  static const _debugOnly = {
    'Grammaire : tout débloquer',
    'Ignore les prérequis (test uniquement)',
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
    for (final element in find.byType(Semantics).evaluate()) {
      final properties = (element.widget as Semantics).properties;
      for (final text in [
        properties.label,
        properties.hint,
        properties.tooltip,
      ]) {
        if (text != null) yield text;
      }
    }
  }

  /// Each text on screen that holds French interface text, with the
  /// translation key it comes from.
  List<String> on(WidgetTester tester) => [
    for (final text in _texts(tester).toSet())
      if (!_debugOnly.contains(text))
        for (final MapEntry(key: key, value: pattern) in _patterns.entries)
          if (pattern.hasMatch(text)) '$key: $text',
  ];

  /// Checks the screen at each position of each of its vertical scrollables,
  /// top to bottom (a list builds only what is near the viewport), then puts
  /// them back where they were.
  Future<void> expectNone(WidgetTester tester, String where) async {
    final found = <String>{...on(tester)};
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
  }
}
