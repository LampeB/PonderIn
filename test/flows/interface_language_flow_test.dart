// Layer F — Interface language: the learner picks English or Korean in the
// settings, then goes through the main V1 screens (each tab, the daily path,
// a new list with its words, a flashcard session to its summary). No French
// interface text is left on any of them, and nothing overflows: an overflow
// is a Flutter error, which fails the test.
//
// French text is recognised from assets/translations/fr.json: every French
// string that the chosen language translates differently. Learning content
// (the French words of a French → Korean list) is not interface text, nor
// are the starter list names, which are named once, in the interface
// language of the first launch, and editable by the learner since. Texts
// written in the code instead of the translation files are not seen here
// (UI-02).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
  // The picker stays open so another language can be tried: close it.
  await tester.tapAt(const Offset(8, 8));
  await settleFlow(tester);
  expect(
    Localizations.localeOf(
      tester.element(byFlowKey(WidgetKeys.screenSettings)),
    ).languageCode,
    language,
  );
  expect(find.text(_tr(language, 'settings.language_label')), findsWidgets);
  french.expectNone(tester, 'settings');

  // Each tab.
  for (final tab in ['profile', 'stats', 'grammar', 'lists', 'home']) {
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab(tab)));
    await settleFlow(tester);
    french.expectNone(tester, 'tab $tab');
  }

  // The daily path.
  await tapFlow(tester, byFlowKey(WidgetKeys.homeDailyPath));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenDailyPath));
  await settleFlow(tester);
  french.expectNone(tester, 'daily path');
  await tester.binding.handlePopRoute();
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));

  // A new list, its words, and a flashcard session to its summary.
  await openNewFlowList(tester, 'Au marché');
  french.expectNone(tester, 'new list');
  await addFlowWord(tester, 'pomme', '사과');
  await addFlowWord(tester, 'poire', '배');
  french.expectNone(tester, 'list with words');
  await tapFlow(tester, find.text(_tr(language, 'course.free_practice')));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));
  french.expectNone(tester, 'card front');
  await tester.tap(byFlowKey(WidgetKeys.cartesCard));
  await tester.pump(const Duration(milliseconds: 600));
  await settleFlow(tester, rounds: 2);
  french.expectNone(tester, 'card back and grades');
  await answerFlashcards(tester);
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
  await settleFlow(tester);
  french.expectNone(tester, 'session summary');
  await tapFlow(tester, byFlowKey(WidgetKeys.summaryDone));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
  french.expectNone(tester, 'list after the session');
  await closeFlowApp(tester);
}

Map<String, String> _translations(String language) =>
    (jsonDecode(File('assets/translations/$language.json').readAsStringSync())
            as Map<String, dynamic>)
        .map((key, value) => MapEntry(key, value as String));

String _tr(String language, String key) => _translations(language)[key]!;

/// The French interface strings that [language] translates differently, as
/// patterns: a `{…}` placeholder stands for any text.
class _FrenchInterface {
  _FrenchInterface(String language) {
    final translated = _translations(language);
    for (final MapEntry(key: key, value: text) in _translations('fr').entries) {
      // Starter list names are learner data, named once in the interface
      // language of their creation and editable since: not interface text.
      if (key.startsWith('seed.') || translated[key] == text) continue;
      final literals = text.split(RegExp(r'\{[^}]*\}'));
      // A string made of placeholders only (a date, a count) matches anything.
      if (literals
              .join()
              .replaceAll(RegExp(r'[^\p{L}]', unicode: true), '')
              .length <
          3) {
        continue;
      }
      final pattern = literals.map(RegExp.escape).join('.+');
      _patterns[key] = RegExp('^$pattern\$', dotAll: true);
    }
  }

  final _patterns = <String, RegExp>{};

  /// Each visible text on screen that is French interface text, with the
  /// translation key it comes from.
  List<String> on(WidgetTester tester) => [
    for (final element in find.byType(RichText).evaluate())
      for (final MapEntry(key: key, value: pattern) in _patterns.entries)
        if (pattern.hasMatch(
          (element.widget as RichText).text.toPlainText().trim(),
        ))
          '$key: ${(element.widget as RichText).text.toPlainText()}',
  ];

  void expectNone(WidgetTester tester, String where) =>
      expect(on(tester), isEmpty, reason: 'French interface text on $where');
}
