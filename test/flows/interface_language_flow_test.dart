// Layer F — Interface language: the learner picks English or Korean in the
// settings, then goes through the main V1 screens (each tab, Prepare a session,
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
// translation files are not seen here (UI-02). This walk opens no dialog nor
// snackbar: interface_language_journeys_flow_test.dart checks them.
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/ponderin_localization.dart';
import 'package:ponderin/core/widget_keys.dart';

import '../helpers/flow_app.dart';
import '../helpers/interface_language.dart';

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
    // The app's configuration, as PonderInLocalization builds it.
    final shipped =
        const PonderInLocalization(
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
  final french = FrenchInterface(language);
  await launchFlowApp(tester);
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
  // Before the switch, the check does see the French interface.
  expect(french.on(tester), isNotEmpty);

  await tapFlow(tester, byFlowKey(WidgetKeys.navTab('profile')));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenProfile));
  await tapFlow(tester, byFlowKey(WidgetKeys.profileLanguage));
  await tapFlow(tester, find.text(autonym));
  // The picker stays open so another language can be tried: its close button
  // already speaks the new language (recette V1, A9).
  final close = byFlowKey(WidgetKeys.settingsLanguageClose);
  expect(
    find.descendant(
      of: close,
      matching: find.text(interfaceText(language, 'common.close')),
    ),
    findsOneWidget,
  );
  await tapFlow(tester, close);
  await settleFlow(tester);
  expect(
    Localizations.localeOf(
      tester.element(byFlowKey(WidgetKeys.screenProfile)),
    ).languageCode,
    language,
  );
  expect(
    find.text(interfaceText(language, 'settings.language_label')),
    findsWidgets,
  );
  await french.expectNone(tester, 'me');
  await tapFlow(tester, byFlowKey(WidgetKeys.profileStackSize));
  await french.expectNone(tester, 'stack size');
  await tester.binding.handlePopRoute();
  await settleFlow(tester);
  await tapFlow(tester, byFlowKey(WidgetKeys.profileTileVoice));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenVoice));
  await french.expectNone(tester, 'voice and listening');
  await tester.binding.handlePopRoute();
  await settleFlow(tester);

  // Each tab.
  for (final tab in ['profile', 'pond', 'path', 'lists', 'home']) {
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab(tab)));
    await settleFlow(tester);
    await french.expectNone(tester, 'tab $tab');
  }

  // The preparation of a session, and what it can study.
  await tapFlow(tester, byFlowKey(WidgetKeys.todayOther));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenStartSession));
  await settleFlow(tester);
  await french.expectNone(tester, 'prepare a session');
  await tapFlow(tester, byFlowKey(WidgetKeys.startSource));
  await settleFlow(tester);
  await french.expectNone(tester, 'what to study');
  await tester.binding.handlePopRoute();
  await settleFlow(tester);
  await tester.binding.handlePopRoute();
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));

  // A new list, its words, and a flashcard session to its summary.
  await openNewFlowList(tester, 'Au marché');
  await french.expectNone(tester, 'new list');
  await addFlowWord(tester, 'pomme', '사과');
  await addFlowWord(tester, 'poire', '배');
  await french.expectNone(tester, 'list with words');
  await tapFlow(tester, byFlowKey(WidgetKeys.listStudy));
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
