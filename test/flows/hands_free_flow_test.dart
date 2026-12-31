// Layer F — Hands-free and review modes: with cards due, the learner opens
// Prepare a session, picks a mode, and the review starts in that mode. In hands
// free, the whole session runs to its summary without touching the screen,
// with the speech simulator answering every card correctly and the device
// voice recorded instead of played.
//
// It proves what only the whole app shows: the mode chosen from Today
// (HOME-05, HOME-06) and the session in the progress history (HF-22). The
// rest (reading in each language, grading, chaining to the summary) is a
// revalidation of
// widget tests that use the real listening path (quiz_screen_test), not a
// proof of its own.
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/stt_simulator.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/presentation/providers/quiz/quiz_provider.dart';
import 'package:ponderin/presentation/screens/quiz/quiz_screen.dart';

import '../helpers/flow_app.dart';

final _hangul = RegExp('[가-힣]');

void main() {
  testWidgets('a hands-free review chosen from Today runs to its '
      'summary without a touch and shows in the history', (tester) async {
    final app = await launchFlowApp(tester);
    await _openModesWithCardsDue(tester, app);
    SttSimulator.mode = SttSimulator.correct;
    addTearDown(() => SttSimulator.mode = '');
    final spokenBefore = app.audio.spoken.length;

    // HOME-05: the chosen mode is the one the session runs in.
    await tapFlow(tester, find.text('Mains libres'));
    await tapFlow(tester, byFlowKey(WidgetKeys.startSessionStart));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.hfPause));
    expect(_quizMode(tester), QuizMode.handsFree);

    // Revalidation of HF-01 and HF-06: no tap from here; each verdict moves to the next card
    // until the summary.
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary), attempts: 600);
    final session = (await app.db.select(app.db.quizSessionsTable).get())
        .singleWhere((s) => s.mode == QuizMode.handsFree.name);
    expect(session.cardCount, greaterThan(1));
    expect(session.correctCount, session.cardCount);
    expect(
      find.text('${session.cardCount} / ${session.cardCount} corrects'),
      findsOneWidget,
    );

    // Revalidation of HF-02: each card's word was read once, in its own language.
    final spoken = app.audio.spoken.skip(spokenBefore).toList();
    expect(spoken, hasLength(session.cardCount));
    for (final (word, lang) in spoken) {
      expect(lang, _hangul.hasMatch(word) ? 'ko' : 'fr', reason: word);
    }
    // Both directions were asked, so both languages were read.
    expect(spoken.map((s) => s.$2).toSet(), {'fr', 'ko'});

    // Revalidation of HF-05: every right answer is stored with the "good" rating.
    final events = await (app.db.select(
      app.db.reviewEventsTable,
    )..where((e) => e.mode.equals(QuizMode.handsFree.name))).get();
    expect(events, hasLength(session.cardCount));
    expect(events.map((e) => (e.correct, e.rating)).toSet(), {(true, 'good')});

    // HF-22: the hands-free session is in the progress history.
    await tapFlow(tester, byFlowKey(WidgetKeys.summaryDone));
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('stats')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenStats));
    expect(find.text('SESSIONS RÉCENTES'), findsOneWidget);
    expect(find.byIcon(Icons.headphones_rounded), findsOneWidget);
    final tile = find.ancestor(
      of: find.byIcon(Icons.headphones_rounded),
      matching: find.byWidgetPredicate(
        (widget) => widget.runtimeType.toString() == '_SessionTile',
      ),
    );
    expect(
      find.descendant(
        of: tile,
        matching: find.textContaining('${session.cardCount} cartes'),
      ),
      findsOneWidget,
    );
    await closeFlowApp(tester);
  });

  // HOME-06: the other three modes.
  for (final (label, mode, shown) in [
    ('Répondre à voix haute', QuizMode.voice, WidgetKeys.micButton),
    ('Écrire la réponse', QuizMode.typing, WidgetKeys.ecrireInput),
    ('Cartes à retourner', QuizMode.flashcard, WidgetKeys.cartesCard),
  ]) {
    testWidgets('choosing "$label" after "Changer" starts the review in '
        'that mode', (tester) async {
      final app = await launchFlowApp(tester);
      await _openModesWithCardsDue(tester, app);
      SttSimulator.mode = SttSimulator.correct;
      addTearDown(() => SttSimulator.mode = '');

      await tapFlow(tester, find.text(label));
      await tapFlow(tester, byFlowKey(WidgetKeys.startSessionStart));
      await pumpUntilFound(tester, byFlowKey(shown));
      expect(_quizMode(tester), mode);
      await closeFlowApp(tester);
    });
  }
}

QuizMode _quizMode(WidgetTester tester) =>
    tester.widget<QuizScreen>(find.byType(QuizScreen)).args.mode;

/// Studies a starter list once, lets every card fall due (as if a day had
/// passed), and opens its preparation from Today.
Future<void> _openModesWithCardsDue(WidgetTester tester, FlowApp app) async {
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
  await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
  await scrollListsTo(tester, find.text('Salutations & politesse'));
  await tapFlow(tester, find.text('Salutations & politesse'));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
  await tapFlow(tester, byFlowKey(WidgetKeys.listStudy));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));
  await answerFlashcards(tester);
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
  await tapFlow(tester, byFlowKey(WidgetKeys.summaryDone));

  final yesterday = DateTime.now().subtract(const Duration(days: 1));
  await whileFlowSettles(
    tester,
    app.db
        .update(app.db.variantProgressTable)
        .write(VariantProgressTableCompanion(nextReview: Value(yesterday))),
  );
  await tapFlow(tester, byFlowKey(WidgetKeys.navTab('home')));
  await pumpUntilFound(tester, find.textContaining('cartes à revoir'));
  await tapFlow(tester, byFlowKey(WidgetKeys.todayChange));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenStartSession));
}
