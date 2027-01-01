// Layer F — Every V1 journey in English, then in Korean (SETG-03, SETG-04,
// UI-03, UI-04). interface_language_flow_test.dart switches the language in
// Me and goes through the main screens; this file starts in the
// chosen language (the phone's choice, saved before the first launch) and
// goes through the journeys that walk does not: the preparation of the first
// launch, editing and deleting a word and their dialogs, the write, voice and
// hands-free modes to their summaries, My sessions, the
// reminder settings, a grammar lesson, the Korean Level 0, export and import
// with their messages, and the actions of a list. The subscription screen
// is not a V1 journey (V1-05).
//
// Two last tests go through the V1 screens on a small phone with the text
// size doubled (UI-09): with the fonts the app ships (V1-07), a list page
// keeps room for its words, and no screen overflows, from editing a word
// and the four session modes to import (the profile did until V1-06,
// V1-27).
//
// On each screen: no French interface text, and at least one text of the
// chosen language (test/helpers/interface_language.dart), at each position
// of its vertical lists; an overflow is a Flutter error, which fails the
// test.
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:ponderin/core/stt_simulator.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/presentation/providers/quiz/quiz_provider.dart';
import 'package:ponderin/presentation/screens/quiz/dive_screen.dart';
import 'package:ponderin/presentation/screens/quiz/quiz_screen.dart';
import 'package:ponderin/presentation/screens/pond/pond_pads.dart';
import 'package:ponderin/presentation/widgets/pond_words.dart';

import '../helpers/cut_texts.dart';
import '../helpers/flow_app.dart';
import '../helpers/interface_language.dart';

const _ruleId = 'particules-sujet-objet-i-ga-eul-reul';

void main() {
  for (final language in ['en', 'ko']) {
    testWidgets(
      'every V1 journey in $language from the first launch leaves '
      'no French interface text',
      (tester) => _journeys(tester, language),
    );
  }
  // UI-09, a list page on a small phone (320 × 568) with the system text
  // size doubled. Measured with the fonts the app ships (V1-07): the app
  // bar, the offline banner and the bottom bar leave the body, a single
  // scroll view holding the list's heading and its words, room to show
  // them, and a word can be reached and tapped. (With the test font of
  // `flutter test`, before V1-07, the body was 0 pixels tall.)
  testWidgets('on a small screen with doubled text, a list page still shows '
      'its words', (tester) async {
    await launchFlowApp(tester);
    // The list is made on the default screen: on the small one, the list of
    // lists may show the new list below the fold, unbuilt.
    await openNewFlowList(tester, 'Au marché');
    await addFlowWord(tester, 'pomme', '사과');
    tester.view.physicalSize = const Size(960, 1704); // 320 × 568 at 3x
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await settleFlow(tester);
    final body = find
        .descendant(
          of: byFlowKey(WidgetKeys.screenListDetail),
          matching: find.byType(Scrollable),
        )
        .first;
    expect(tester.getSize(body).height, greaterThan(100));
    // What the learner does: drag the page up until the word shows.
    for (
      var i = 0;
      i < 5 && find.text('사과').hitTestable().evaluate().isEmpty;
      i++
    ) {
      await tester.dragFrom(
        tester.getCenter(byFlowKey(WidgetKeys.screenListDetail)),
        const Offset(0, -300),
      );
      await settleFlow(tester);
    }
    expect(find.text('사과').hitTestable(), findsOneWidget);
    await closeFlowApp(tester);
  });
  // UI-09, the other V1 screens on the same small phone with doubled text:
  // editing a word of the list (edit mode and dialog), the set-up of a
  // session and the write, cards, voice and hands-free sessions to their
  // summaries, export and the import message, each tab, the reminders, the
  // settings, a grammar lesson and the Korean Level 0 (V1-27). Overflows
  // are recorded by screen instead of failing at the first one. Every
  // screen fits, the list page included (test above); the profile
  // overflowed until V1-06 removed its name and subscription card.
  // A word too long for its room does not overflow, it is cut in the middle:
  // looked for in the lesson, the set-up of its exercises, the cards, the
  // written quiz and the summary.
  testWidgets('on a small screen with doubled text, none of the other V1 '
      'screens overflows', (tester) async {
    var screen = 'first launch';
    final overflowing = <String>{};
    final cut = <String>{};
    final report = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('overflowed')) {
        overflowing.add(screen);
      } else {
        report?.call(details);
      }
    };
    try {
      await _smallScreenWalk(tester, (name) => screen = name, cut);
    } finally {
      FlutterError.onError = report;
    }
    expect(screen, 'end', reason: 'the walk reached its last screen');
    expect(overflowing, isEmpty);
    expect(cut, isEmpty);
    await closeFlowApp(tester);
  });
}

/// Goes through the V1 screens other than a list page; [at] names the screen
/// on display, [cut] receives the texts of a lesson with a cut word.
Future<void> _smallScreenWalk(
  WidgetTester tester,
  void Function(String) at,
  Set<String> cut,
) async {
  final folder = (await tester.runAsync(
    () => Directory.systemTemp.createTemp('flow-small-screen-'),
  ))!;
  addTearDown(() => folder.deleteSync(recursive: true));
  final paths = PathProviderPlatform.instance;
  PathProviderPlatform.instance = _TempPath(folder.path);
  addTearDown(() => PathProviderPlatform.instance = paths);
  final picker = FlowFilePicker();
  FilePicker.platform = picker;
  final shared = <MethodCall>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const share = MethodChannel('dev.fluttercommunity.plus/share');
  messenger.setMockMethodCallHandler(share, (call) async {
    shared.add(call);
    return '';
  });
  addTearDown(() => messenger.setMockMethodCallHandler(share, null));
  await launchFlowApp(
    tester,
    preferences: {'dev_grammar_unlock': true},
    // The reminders screen at its longest, with the approximate notice.
    exactAlarms: false,
  );
  // The list is made on the default screen (see the test above), then the
  // screen shrinks: from here on, every screen is on the small one.
  await openNewFlowList(tester, 'Au marché');
  await addFlowWord(tester, 'pomme', '사과');
  tester.view.physicalSize = const Size(960, 1704); // 320 × 568 at 3x
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await settleFlow(tester);

  // Editing a word on the small screen: the edit mode, the edit dialog,
  // and the new text on the page.
  at('list page');
  at('list edit mode');
  await tapFlow(tester, byFlowKey(WidgetKeys.listDetailEdit));
  at('edit word dialog');
  await tapInWordMenu(tester, 'pomme', WidgetKeys.conceptEditIcon);
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.editWordFr));
  await tester.enterText(byFlowKey(WidgetKeys.editWordFr), 'pomme verte');
  await tapFlow(tester, byFlowKey(WidgetKeys.editWordConfirm));
  at('list edit mode');
  await pumpUntilFound(tester, find.text('pomme verte', skipOffstage: false));
  await tapFlow(
    tester,
    find.text(interfaceText('fr', 'list_detail.action_done')),
  );
  at('list page');
  expect(find.text('pomme verte', skipOffstage: false), findsOneWidget);

  // The four session modes, each to its summary.
  await _smallSession(tester, at, QuizMode.typing);
  at('write question');
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.ecrireInput));
  // The first answer is right, the second one wrong: the summary shows both
  // lists of words.
  for (var right = true; ; right = false) {
    cut.addAll(cutTexts(find.byType(QuizScreen)));
    await tester.enterText(
      byFlowKey(WidgetKeys.ecrireInput),
      right ? _answerFor(tester) : 'zzz',
    );
    await tapFlow(tester, byFlowKey(WidgetKeys.ecrireValidate));
    at('write verdict');
    cut.addAll(cutTexts(find.byType(QuizScreen)));
    await tapFlow(tester, byFlowKey(WidgetKeys.feedbackContinue));
    if (byFlowKey(WidgetKeys.ecrireInput).evaluate().isEmpty) break;
    at('write question');
  }
  at('dive');
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
  await tapFlow(tester, byFlowKey(WidgetKeys.summaryDive));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.diveInput));
  cut.addAll(cutTexts(find.byType(DiveScreen)));
  await tester.ensureVisible(byFlowKey(WidgetKeys.diveInput));
  await tester.enterText(byFlowKey(WidgetKeys.diveInput), 'zzz');
  await tapFlow(tester, byFlowKey(WidgetKeys.diveCheck));
  cut.addAll(cutTexts(find.byType(DiveScreen)));
  await tapFlow(tester, byFlowKey(WidgetKeys.diveSurface));
  await _leaveSmallSummary(tester, at, cut);

  await _smallSession(tester, at, QuizMode.flashcard);
  at('card');
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));
  cut.addAll(cutTexts(find.byType(QuizScreen)));
  await tapFlow(tester, byFlowKey(WidgetKeys.cartesCard));
  cut.addAll(cutTexts(find.byType(QuizScreen)));
  await tapFlow(tester, byFlowKey(WidgetKeys.gradeKnew));
  cut.addAll(cutTexts(find.byType(QuizScreen)));
  await answerFlashcards(tester);
  await _leaveSmallSummary(tester, at, cut);

  SttSimulator.mode = SttSimulator.correct;
  addTearDown(() => SttSimulator.mode = '');
  await _smallSession(tester, at, QuizMode.voice);
  at('voice question');
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.micButton));
  cut.addAll(cutTexts(find.byType(QuizScreen)));
  for (var i = 0; i < 20; i++) {
    if (byFlowKey(WidgetKeys.summary).evaluate().isNotEmpty) break;
    if (byFlowKey(WidgetKeys.feedbackContinue).evaluate().isNotEmpty) {
      at('voice verdict');
      cut.addAll(cutTexts(find.byType(QuizScreen)));
      await tapFlow(tester, byFlowKey(WidgetKeys.feedbackContinue));
    } else if (byFlowKey(WidgetKeys.micButton).evaluate().isNotEmpty) {
      at('voice question');
      await tapFlow(tester, byFlowKey(WidgetKeys.micButton));
    } else {
      await settleFlow(tester);
    }
  }
  await _leaveSmallSummary(tester, at, cut);

  await _smallSession(tester, at, QuizMode.handsFree);
  at('hands-free session');
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.hfPause));
  cut.addAll(cutTexts(find.byType(QuizScreen)));
  at('hands-free pause');
  // At once: the simulator answers in less than a second.
  await tester.ensureVisible(byFlowKey(WidgetKeys.hfPause));
  await tester.pump();
  await tester.tap(byFlowKey(WidgetKeys.hfPause));
  await settleFlow(tester);
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.hfResume));
  cut.addAll(cutTexts(find.byType(QuizScreen)));
  await tapFlow(tester, byFlowKey(WidgetKeys.hfResume));
  at('hands-free verdict');
  await pumpUntilFound(
    tester,
    byFlowKey(WidgetKeys.feedbackCorrect),
    attempts: 600,
  );
  cut.addAll(cutTexts(find.byType(QuizScreen)));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary), attempts: 600);
  await _leaveSmallSummary(tester, at, cut);
  SttSimulator.mode = '';

  // Export from the list page, then import the file from the lists screen:
  // the import message shows on the small screen.
  at('list page');
  await tapFlow(tester, byFlowKey(WidgetKeys.listDetailMenu));
  await tapFlow(tester, byFlowKey(WidgetKeys.listDetailExport));
  for (var i = 0; i < 100 && shared.isEmpty; i++) {
    await settleFlow(tester, rounds: 1);
  }
  expect(shared, hasLength(1));
  final exported = ((shared.single.arguments as Map)['paths'] as List).single;
  await tapFlow(tester, byFlowKey(WidgetKeys.listDetailBack));
  at('lists');
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenLists));
  picker.paths.add(exported as String);
  await tapFlow(tester, byFlowKey(WidgetKeys.listsImport));
  at('import message');
  await pumpUntilFound(
    tester,
    find.byType(SnackBar),
    what: 'the import message',
  );
  await tester.pump(const Duration(seconds: 5));
  await settleFlow(tester);

  at('home');
  await tapFlow(tester, byFlowKey(WidgetKeys.navTab('home')));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
  at('lists');
  await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenLists));
  at('my sessions');
  await openFlowSessions(tester);
  at('mastered words');
  await tapFlow(tester, byFlowKey(WidgetKeys.sessionsMastered));
  await tester.binding.handlePopRoute();
  await settleFlow(tester);
  at('a past session');
  await tapFlow(tester, find.byType(PondShareBar).first);
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
  at('profile');
  await tapFlow(tester, byFlowKey(WidgetKeys.navTab('profile')));
  await settleFlow(tester);
  at('reminders');
  await tapFlow(tester, byFlowKey(WidgetKeys.profileTileNotifications));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenNotifications));
  await tester.scrollUntilVisible(
    find.text('Rappels approximatifs'),
    200,
    scrollable: find
        .descendant(
          of: byFlowKey(WidgetKeys.screenNotifications),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  at('profile');
  await tester.binding.handlePopRoute();
  await settleFlow(tester);
  at('stack size');
  await tapFlow(tester, byFlowKey(WidgetKeys.profileStackSize));
  await tester.binding.handlePopRoute();
  await settleFlow(tester);
  at('voice and listening');
  await tapFlow(tester, byFlowKey(WidgetKeys.profileTileVoice));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenVoice));
  at('profile');
  await tester.binding.handlePopRoute();
  await settleFlow(tester);

  at('lessons');
  await tapFlow(tester, byFlowKey(WidgetKeys.navTab('path')));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenPath));
  at('Level 0');
  await tapFlow(tester, byFlowKey(WidgetKeys.pathPad('basic-vowels')));
  at('hangul table');
  await tapFlow(tester, byFlowKey(WidgetKeys.pathHangulTable));
  await tester.binding.handlePopRoute();
  await settleFlow(tester);
  at('hangul exercise');
  await tapFlow(tester, byFlowKey(WidgetKeys.scriptPractice('basic-vowels')));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenScriptPractice));
  for (var i = 0; i < 12; i++) {
    await answerScriptExercise(tester);
    await tapFlow(tester, byFlowKey(WidgetKeys.scriptNext));
  }
  await tapFlow(tester, byFlowKey(WidgetKeys.scriptDone));
  at('grammar lesson');
  await tapFlow(tester, byFlowKey(WidgetKeys.pathPad(_ruleId)));
  await tapFlow(tester, byFlowKey(WidgetKeys.grammarRuleOpenLesson(_ruleId)));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenGrammarLesson));
  at('lesson summary');
  await tapFlow(tester, byFlowKey(WidgetKeys.lessonSummaryOpen));
  cut.addAll(cutTexts(find.byType(BottomSheet)));
  await tester.binding.handlePopRoute();
  await settleFlow(tester);
  at('lesson pages');
  cut.addAll(cutTexts(byFlowKey(WidgetKeys.screenGrammarLesson)));
  while (byFlowKey(WidgetKeys.grammarLessonNext).evaluate().isNotEmpty) {
    await tapFlow(tester, byFlowKey(WidgetKeys.grammarLessonNext));
    cut.addAll(cutTexts(byFlowKey(WidgetKeys.screenGrammarLesson)));
  }
  await tapFlow(tester, byFlowKey(WidgetKeys.lessonCheckChoice(0)));
  cut.addAll(cutTexts(byFlowKey(WidgetKeys.screenGrammarLesson)));
  at('set-up of a lesson');
  await tapFlow(tester, byFlowKey(WidgetKeys.grammarLessonPractice));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenStartSession));
  cut.addAll(cutTexts(byFlowKey(WidgetKeys.screenStartSession)));
  await tapFlow(tester, byFlowKey(WidgetKeys.startSource));
  cut.addAll(cutTexts(find.byType(BottomSheet)));
  await tester.binding.handlePopRoute();
  await settleFlow(tester);
  await tester.binding.handlePopRoute();
  await settleFlow(tester);
  at('lessons');
  await tester.binding.handlePopRoute();
  await settleFlow(tester);

  // The list page itself is the test above: only its menu is used here.
  at('end');
}

/// Opens "Configure a session" from the open list's menu on the small
/// screen and starts [mode] on every card, both directions.
Future<void> _smallSession(
  WidgetTester tester,
  void Function(String) at,
  QuizMode mode,
) async {
  at('list page');
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
  await tapFlow(tester, byFlowKey(WidgetKeys.listDetailMenu));
  await tapFlow(tester, byFlowKey(WidgetKeys.listDetailConfigure));
  at('session set-up');
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenStartSession));
  final setUp = find
      .descendant(
        of: byFlowKey(WidgetKeys.screenStartSession),
        matching: find.byType(Scrollable),
      )
      .first;
  await tester.scrollUntilVisible(
    byFlowKey(WidgetKeys.startQuizType(mode.name)),
    200,
    scrollable: setUp,
  );
  await tapFlow(tester, byFlowKey(WidgetKeys.startQuizType(mode.name)));
  await tapFlow(tester, byFlowKey(WidgetKeys.startDirection('both')));
  final count = byFlowKey(WidgetKeys.startCount(10));
  if (count.evaluate().isNotEmpty) await tapFlow(tester, count);
  await tapFlow(tester, byFlowKey(WidgetKeys.startSessionStart));
}

/// Waits for the summary of the session on display, closes it and comes
/// back to the list page.
Future<void> _leaveSmallSummary(
  WidgetTester tester,
  void Function(String) at,
  Set<String> cut,
) async {
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
  at('summary');
  cut.addAll(cutTexts(byFlowKey(WidgetKeys.summary)));
  await tapFlow(tester, byFlowKey(WidgetKeys.summaryDone));
  await settleFlow(tester);
  at('session set-up');
  if (byFlowKey(WidgetKeys.screenStartSession).evaluate().isNotEmpty) {
    await tester.binding.handlePopRoute();
    await settleFlow(tester);
  }
  at('list page');
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
}

Future<void> _journeys(WidgetTester tester, String language) async {
  final french = FrenchInterface(language);
  String t(String key) => interfaceText(language, key);
  final folder = (await tester.runAsync(
    () => Directory.systemTemp.createTemp('flow-language-'),
  ))!;
  addTearDown(() => folder.deleteSync(recursive: true));
  final paths = PathProviderPlatform.instance;
  PathProviderPlatform.instance = _TempPath(folder.path);
  addTearDown(() => PathProviderPlatform.instance = paths);
  final picker = FlowFilePicker();
  FilePicker.platform = picker;
  final shared = <MethodCall>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const share = MethodChannel('dev.fluttercommunity.plus/share');
  messenger.setMockMethodCallHandler(share, (call) async {
    shared.add(call);
    return '';
  });
  addTearDown(() => messenger.setMockMethodCallHandler(share, null));
  addTearDown(() => SttSimulator.mode = '');

  // The first launch and its preparation, in the language chosen before it.
  await launchFlowApp(
    tester,
    preferences: {'locale': language, 'dev_grammar_unlock': true},
  );
  await pumpUntilFound(
    tester,
    find.text(t('v3.preparing')),
    what: 'the preparation of the first launch',
  );
  await french.expectNone(tester, 'preparation of the first launch');
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
  await settleFlow(tester);
  await french.expectNone(tester, 'home after the first launch');

  // A new list, a word edited and a word whose deletion is cancelled.
  await openNewFlowList(tester, 'Market');
  await addFlowWord(tester, 'pomme', '사과');
  await addFlowWord(tester, 'poire', '배');
  await french.expectNone(tester, 'list with words');
  await tapFlow(tester, byFlowKey(WidgetKeys.listDetailMenu));
  await french.expectNone(tester, 'list menu');
  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await settleFlow(tester);
  await tapFlow(tester, byFlowKey(WidgetKeys.listDetailEdit));
  await french.expectNone(tester, 'list in edit mode');
  await tapInWordMenu(tester, 'pomme', WidgetKeys.conceptEditIcon);
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.editWordFr));
  await french.expectNone(tester, 'edit word dialog');
  await tapFlow(tester, byFlowKey(WidgetKeys.editWordConfirm));
  await tapInWordMenu(tester, 'poire', WidgetKeys.conceptDeleteIcon);
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.deleteWordConfirm));
  await french.expectNone(tester, 'delete word dialog');
  await tapFlow(tester, find.text(t('common.cancel')));
  await tapFlow(tester, find.text(t('list_detail.action_done')));

  // The write mode: a wrong answer, then right ones, to the summary.
  await _configure(tester, french, 'typing');
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.ecrireInput));
  await french.expectNone(tester, 'write question');
  var wrong = true;
  while (byFlowKey(WidgetKeys.ecrireInput).evaluate().isNotEmpty) {
    await tester.enterText(
      byFlowKey(WidgetKeys.ecrireInput),
      wrong ? 'xyz' : _answerFor(tester),
    );
    await tapFlow(tester, byFlowKey(WidgetKeys.ecrireValidate));
    await french.expectNone(tester, wrong ? 'wrong answer' : 'right answer');
    wrong = false;
    await tapFlow(tester, byFlowKey(WidgetKeys.feedbackContinue));
  }
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
  await french.expectNone(tester, 'write summary');
  await tapFlow(tester, byFlowKey(WidgetKeys.summaryDive));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.diveInput));
  await tester.ensureVisible(byFlowKey(WidgetKeys.diveInput));
  await tester.enterText(byFlowKey(WidgetKeys.diveInput), 'xyz');
  await tapFlow(tester, byFlowKey(WidgetKeys.diveCheck));
  await french.expectNone(tester, 'dive');
  await tapFlow(tester, byFlowKey(WidgetKeys.diveSurface));
  await tapFlow(tester, byFlowKey(WidgetKeys.summaryDone));

  // The voice mode, answered by the speech simulator, to its summary.
  SttSimulator.mode = SttSimulator.correct;
  await _configure(tester, french, 'voice');
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.micButton));
  await french.expectNone(tester, 'voice question');
  for (var i = 0; i < 20; i++) {
    if (byFlowKey(WidgetKeys.summary).evaluate().isNotEmpty) break;
    if (byFlowKey(WidgetKeys.feedbackContinue).evaluate().isNotEmpty) {
      await french.expectNone(tester, 'voice verdict');
      await tapFlow(tester, byFlowKey(WidgetKeys.feedbackContinue));
    } else if (byFlowKey(WidgetKeys.micButton).evaluate().isNotEmpty) {
      await tapFlow(tester, byFlowKey(WidgetKeys.micButton));
    } else {
      await settleFlow(tester);
    }
  }
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
  await french.expectNone(tester, 'voice summary');
  await tapFlow(tester, byFlowKey(WidgetKeys.summaryDone));

  // The hands-free mode, to its summary without a touch.
  await _configure(tester, french, 'handsFree');
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.hfPause));
  await french.expectNone(tester, 'hands-free session');
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary), attempts: 600);
  await french.expectNone(tester, 'hands-free summary');
  await tapFlow(tester, byFlowKey(WidgetKeys.summaryDone));
  SttSimulator.mode = '';
  if (byFlowKey(WidgetKeys.screenStartSession).evaluate().isNotEmpty) {
    await tester.binding.handlePopRoute();
    await settleFlow(tester);
  }
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));

  // Export from the list page, then import the file from the lists screen.
  await tapFlow(tester, byFlowKey(WidgetKeys.listDetailMenu));
  await tapFlow(tester, byFlowKey(WidgetKeys.listDetailExport));
  for (var i = 0; i < 100 && shared.isEmpty; i++) {
    await settleFlow(tester, rounds: 1);
  }
  expect(shared, hasLength(1));
  await french.expectNone(tester, 'after the export');
  final exported = ((shared.single.arguments as Map)['paths'] as List).single;
  await tapFlow(tester, byFlowKey(WidgetKeys.listDetailBack));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenLists));
  picker.paths.add(exported as String);
  await tapFlow(tester, byFlowKey(WidgetKeys.listsImport));
  await pumpUntilFound(
    tester,
    find.byType(SnackBar),
    what: 'the import message',
  );
  await french.expectNone(tester, 'import message');
  await tester.pump(const Duration(seconds: 5));
  await settleFlow(tester);

  // The sessions, a past one, and the reminder settings.
  await openFlowSessions(tester);
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenSessions));
  await settleFlow(tester);
  await french.expectNone(tester, 'my sessions');
  await tapFlow(tester, byFlowKey(WidgetKeys.sessionsMastered));
  await french.expectNone(tester, 'mastered words');
  await tester.binding.handlePopRoute();
  await settleFlow(tester);
  await tapFlow(tester, find.byType(PondShareBar).first);
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
  await french.expectNone(tester, 'a past session');
  await tapFlow(tester, byFlowKey(WidgetKeys.navTab('pond')));
  await tapFlow(tester, byFlowKey(WidgetKeys.pondRules));
  await tapFlow(tester, find.byType(PondPad).first);
  await french.expectNone(tester, 'grammar pond');
  await tapFlow(tester, byFlowKey(WidgetKeys.navTab('profile')));
  await tapFlow(tester, byFlowKey(WidgetKeys.profileTileNotifications));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenNotifications));
  await french.expectNone(tester, 'reminder settings');
  await tester.binding.handlePopRoute();
  await settleFlow(tester);

  // A grammar lesson (all lessons unlocked by the test tools' switch). A
  // lesson explains in the language the learner speaks: switch to English →
  // Korean, so that its text is not French learning content.
  await tapFlow(tester, byFlowKey(WidgetKeys.navTab('home')));
  await tapFlow(tester, byFlowKey(WidgetKeys.homePairPicker));
  await french.expectNone(tester, 'pair picker');
  await tapFlow(tester, byFlowKey(WidgetKeys.homePair('en', 'ko')));
  await settleFlow(tester);
  await tapFlow(tester, byFlowKey(WidgetKeys.navTab('path')));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenPath));
  await tapFlow(tester, byFlowKey(WidgetKeys.pathPad(_ruleId)));
  await french.expectNone(tester, 'path');
  await tapFlow(tester, byFlowKey(WidgetKeys.grammarRuleOpenLesson(_ruleId)));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenGrammarLesson));
  await settleFlow(tester);
  await french.expectNone(tester, 'grammar lesson');
  final next = byFlowKey(WidgetKeys.grammarLessonNext);
  for (
    var page = 0;
    page < 12 && byFlowKey(WidgetKeys.grammarLessonPractice).evaluate().isEmpty;
    page++
  ) {
    await tapFlow(tester, next.first);
    await french.expectNone(tester, 'grammar lesson page ${page + 2}');
  }
  await tapFlow(tester, byFlowKey(WidgetKeys.lessonSummaryOpen));
  await french.expectNone(tester, 'lesson summary');
  await tester.binding.handlePopRoute();
  await settleFlow(tester);
  await tapFlow(tester, byFlowKey(WidgetKeys.grammarLessonPractice));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenStartSession));
  await french.expectNone(tester, 'set-up of a lesson');
  await tapFlow(tester, byFlowKey(WidgetKeys.startSource));
  await french.expectNone(tester, 'choice of a lesson');
  await tester.binding.handlePopRoute();
  await settleFlow(tester);
  await tester.binding.handlePopRoute();
  await settleFlow(tester);
  await tester.binding.handlePopRoute();
  await settleFlow(tester);

  // The Korean Level 0, offered to a learner of Korean.
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenPath));
  await tapFlow(tester, byFlowKey(WidgetKeys.pathPad('basic-vowels')));
  await french.expectNone(tester, 'Level 0 group');
  await tapFlow(tester, byFlowKey(WidgetKeys.pathHangulTable));
  await french.expectNone(tester, 'hangul table');
  await tester.binding.handlePopRoute();
  await settleFlow(tester);
  await tapFlow(tester, byFlowKey(WidgetKeys.scriptPractice('basic-vowels')));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenScriptPractice));
  for (var i = 0; i < 12; i++) {
    await french.expectNone(tester, 'hangul exercise ${i + 1}');
    await answerScriptExercise(tester);
    await french.expectNone(tester, 'hangul verdict ${i + 1}');
    await tapFlow(tester, byFlowKey(WidgetKeys.scriptNext));
  }
  await french.expectNone(tester, 'hangul result');
  await closeFlowApp(tester);
}

/// Opens "Configure a session" from the open list's menu and starts [mode]
/// on every card, both directions.
Future<void> _configure(
  WidgetTester tester,
  FrenchInterface french,
  String mode,
) async {
  // A summary closes back to the set-up screen: leave it for the list.
  await settleFlow(tester);
  if (byFlowKey(WidgetKeys.screenStartSession).evaluate().isNotEmpty) {
    await tester.binding.handlePopRoute();
    await settleFlow(tester);
  }
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
  await tapFlow(tester, byFlowKey(WidgetKeys.listDetailMenu));
  await tapFlow(tester, byFlowKey(WidgetKeys.listDetailConfigure));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenStartSession));
  await tapFlow(tester, byFlowKey(WidgetKeys.startQuizType(mode)));
  await tapFlow(tester, byFlowKey(WidgetKeys.startDirection('both')));
  await tapFlow(tester, byFlowKey(WidgetKeys.startCount(10)));
  await french.expectNone(tester, 'configure a $mode session');
  await tapFlow(tester, byFlowKey(WidgetKeys.startSessionStart));
}

/// The word the write mode expects for the card on screen.
String _answerFor(WidgetTester tester) {
  final prompt = find
      .byType(Text)
      .evaluate()
      .map((element) => (element.widget as Text).data)
      .whereType<String>()
      .firstWhere(_pairs.containsKey);
  return _pairs[prompt]!;
}

const _pairs = {
  'pomme verte': '사과',
  'pomme': '사과',
  'poire': '배',
  '사과': 'pomme',
  '배': 'poire',
};

class _TempPath extends PathProviderPlatform {
  _TempPath(this.path);
  final String path;

  @override
  Future<String?> getTemporaryPath() async => path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}
