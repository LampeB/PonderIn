// Layer F — Changing words: the learner types words with Hangul, accents and
// apostrophes, rewrites a word they already studied, deletes another, and the
// next sessions and the home screen follow those changes.
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/presentation/providers/quiz/quiz_provider.dart';

import '../helpers/flow_app.dart';

void main() {
  testWidgets('words typed with Hangul, accents and apostrophes are saved and '
      'shown exactly as typed', (tester) async {
    final app = await launchFlowApp(tester);
    await openNewFlowList(tester, 'Écritures');

    // Precomposed (NFC) text, as phone keyboards type it, including both
    // the straight and the typographic apostrophe.
    const pairs = [
      ("l'été à Séoul", '서울의 여름'),
      ('aujourd’hui', '오늘'),
      ('œuf, Noël, garçon', '달걀, 크리스마스, 소년'),
    ];
    for (final (french, korean) in pairs) {
      await addFlowWord(tester, french, korean);
    }

    final words = await _liveWords(app, 'Écritures');
    for (final (french, korean) in pairs) {
      expect(words, containsPair(french, 'fr'));
      expect(words, containsPair(korean, 'ko'));
      expect(find.text(french), findsOneWidget);
      expect(find.text(korean), findsOneWidget);
    }
    await closeFlowApp(tester);
  });

  testWidgets('a word pasted in decomposed form is saved composed and '
      'accepts the same word typed composed', (tester) async {
    final app = await launchFlowApp(tester);
    await openNewFlowList(tester, 'Collé');
    // "été" as some sources paste it: each e followed by a combining accent.
    const pasted = 'e\u0301te\u0301';
    await addFlowWord(tester, pasted, '여름');
    // WORD-04 (ADR of 4 December): words are saved in NFC.
    final words = (await _liveWords(app, 'Collé')).keys;
    expect(words, contains('été'));
    expect(words, isNot(contains(pasted)));
    expect(find.text('été'), findsOneWidget);
    await _startTyping(tester, QuizDirectionChoice.koToFr);
    final asked = <String>[];
    // V1-09: typed answers compare after Unicode normalisation.
    await _answerTyped(tester, asked, (_) => ('été', true), words: {'여름'});
    expect(asked.toSet(), {'여름'});
    await closeFlowApp(tester);
  });

  testWidgets('a rewritten word shows its new form in the next session and '
      'its old form is no longer accepted', (tester) async {
    final app = await launchFlowApp(tester);
    await openNewFlowList(tester, 'Au marché');
    await addFlowWord(tester, 'pomme', '사과');
    await addFlowWord(tester, 'poire', '배');
    await _studyOnce(tester);

    await tapFlow(tester, byFlowKey(WidgetKeys.listDetailMenu));
    await tapFlow(tester, byFlowKey(WidgetKeys.listDetailEditItem));
    await tapFlow(tester, byFlowKey(WidgetKeys.conceptEditIcon('pomme')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.editWordFr));
    await tester.enterText(byFlowKey(WidgetKeys.editWordFr), 'pomme verte');
    await tapFlow(tester, byFlowKey(WidgetKeys.editWordConfirm));
    await pumpUntilFound(tester, find.text('pomme verte'));
    await tapFlow(tester, find.text('Terminer'));
    expect((await _liveWords(app, 'Au marché')).keys, isNot(contains('pomme')));

    // WORD-07: asked for the French of 사과, the old form is refused, then
    // the new one is accepted when the card comes back.
    await _startTyping(tester, QuizDirectionChoice.koToFr);
    var oldFormTried = false;
    final asked = <String>[];
    await _answerTyped(tester, asked, (prompt) {
      if (prompt == '사과' && !oldFormTried) {
        oldFormTried = true;
        return ('pomme', false);
      }
      return ({'사과': 'pomme verte', '배': 'poire'}[prompt]!, true);
    });
    expect(oldFormTried, isTrue);
    // A session of ten cards comes back to each word: 사과 was asked again.
    expect(asked.where((p) => p == '사과').length, greaterThan(1));
    await tapFlow(tester, byFlowKey(WidgetKeys.summaryDone));

    // WORD-06: shown the French side, the card reads the new form. The
    // summary goes back to the session setup, kept on this list.
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenStartSession));
    await tapFlow(tester, byFlowKey(WidgetKeys.startSection(3)));
    await tapFlow(tester, byFlowKey(WidgetKeys.startDirection('frToKo')));
    await tapFlow(tester, byFlowKey(WidgetKeys.startCount(10)));
    await tapFlow(tester, byFlowKey(WidgetKeys.startSessionStart));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.ecrireInput));
    asked.clear();
    await _answerTyped(
      tester,
      asked,
      (prompt) => ({'pomme verte': '사과', 'poire': '배'}[prompt]!, true),
    );
    // WORD-08: the rewritten pair starts from zero, so it comes back as a new
    // card, while "poire", studied and not due yet, stays out.
    expect(asked.toSet(), {'pomme verte'});
    await closeFlowApp(tester);
  });

  // WORD-08: Thomas's rule (ADR of 4 December) is that a rewritten word
  // counts as deleted then added: the old form's progress is removed and the
  // new pair starts from zero, both ways; the other words keep theirs.
  testWidgets('a rewritten word starts again from zero', (tester) async {
    final app = await launchFlowApp(tester);
    await openNewFlowList(tester, 'Au marché');
    await addFlowWord(tester, 'pomme', '사과');
    await addFlowWord(tester, 'poire', '배');
    await _studyOnce(tester);
    final before = await _reviewsByWord(app, 'Au marché');
    expect(before['pomme'], greaterThan(0));
    expect(before['poire'], greaterThan(0));

    await tapFlow(tester, byFlowKey(WidgetKeys.listDetailMenu));
    await tapFlow(tester, byFlowKey(WidgetKeys.listDetailEditItem));
    await tapFlow(tester, byFlowKey(WidgetKeys.conceptEditIcon('pomme')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.editWordFr));
    await tester.enterText(byFlowKey(WidgetKeys.editWordFr), 'pomme verte');
    await tapFlow(tester, byFlowKey(WidgetKeys.editWordConfirm));
    await pumpUntilFound(tester, find.text('pomme verte'));
    await tapFlow(tester, find.text('Terminer'));
    await settleFlow(tester);

    final after = await _reviewsByWord(app, 'Au marché');
    expect(after.containsKey('pomme'), isFalse);
    expect(after.containsKey('pomme verte'), isFalse);
    expect(after.containsKey('사과'), isFalse);
    expect(after['poire'], before['poire']);
    expect(after['배'], before['배']);
    await closeFlowApp(tester);
  });

  testWidgets('a deleted word leaves the next session and the home count of '
      'cards to review', (tester) async {
    final app = await launchFlowApp(tester);
    await openNewFlowList(tester, 'Au marché');
    await addFlowWord(tester, 'pomme', '사과');
    await addFlowWord(tester, 'poire', '배');
    await _studyOnce(tester);

    await tapFlow(tester, byFlowKey(WidgetKeys.listDetailMenu));
    await tapFlow(tester, byFlowKey(WidgetKeys.listDetailEditItem));
    await tapFlow(tester, byFlowKey(WidgetKeys.conceptDeleteIcon('poire')));
    await tapFlow(tester, byFlowKey(WidgetKeys.deleteWordConfirm));
    await pumpUntilFound(tester, find.text('pomme'));
    expect(find.text('poire'), findsNothing);

    // A day later, every card left is due.
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    await whileFlowSettles(
      tester,
      app.db
          .update(app.db.variantProgressTable)
          .write(VariantProgressTableCompanion(nextReview: Value(yesterday))),
    );

    // WORD-12: the home screen counts the two cards of "pomme" only.
    await tapFlow(tester, byFlowKey(WidgetKeys.listDetailBack));
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('home')));
    await pumpUntilFound(tester, find.text('2 cartes à revoir'));

    // WORD-11: the review of due cards never shows the deleted word.
    await tapFlow(tester, byFlowKey(WidgetKeys.homeDailyPath));
    await pumpUntilFound(tester, find.text('Choisir le mode'));
    await tapFlow(tester, find.text('Choisir le mode'));
    await tapFlow(tester, find.text('Cartes à retourner'));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));
    final shown = <String>[];
    while (byFlowKey(WidgetKeys.cartesCard).evaluate().isNotEmpty) {
      expect(shown.length, lessThan(10), reason: 'the session never ended');
      shown.add(_prompt(tester, WidgetKeys.cartesCard, _market));
      await tester.tap(byFlowKey(WidgetKeys.cartesCard));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(byFlowKey(WidgetKeys.gradeKnew));
      await settleFlow(tester, rounds: 4);
    }
    expect(shown..sort(), ['pomme', '사과']);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
    await closeFlowApp(tester);
  });
}

/// Studies the open list once with flashcards and comes back to it.
Future<void> _studyOnce(WidgetTester tester) async {
  await tapFlow(tester, find.text('Pratique libre'));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));
  await answerFlashcards(tester);
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
  await tapFlow(tester, byFlowKey(WidgetKeys.summaryDone));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
}

/// Starts a typed session on the open list in one [direction].
Future<void> _startTyping(
  WidgetTester tester,
  QuizDirectionChoice direction,
) async {
  await tapFlow(tester, byFlowKey(WidgetKeys.listDetailMenu));
  await tapFlow(tester, byFlowKey(WidgetKeys.listDetailConfigure));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenStartSession));
  await tapFlow(tester, byFlowKey(WidgetKeys.startQuizType('typing')));
  await tapFlow(tester, byFlowKey(WidgetKeys.startDirection(direction.name)));
  await tapFlow(tester, byFlowKey(WidgetKeys.startCount(10)));
  await tapFlow(tester, byFlowKey(WidgetKeys.startSessionStart));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.ecrireInput));
}

/// Types the answer [reply] gives for each prompt until the summary, and
/// checks the verdict it expects.
Future<void> _answerTyped(
  WidgetTester tester,
  List<String> asked,
  (String, bool) Function(String prompt) reply, {
  Set<String> words = _market,
}) async {
  while (byFlowKey(WidgetKeys.ecrireInput).evaluate().isNotEmpty) {
    expect(asked.length, lessThan(10), reason: 'the session never ended');
    final prompt = _prompt(tester, WidgetKeys.quizPrompt, words);
    asked.add(prompt);
    final (answer, right) = reply(prompt);
    await tester.enterText(byFlowKey(WidgetKeys.ecrireInput), answer);
    await tapFlow(tester, byFlowKey(WidgetKeys.ecrireValidate));
    expect(
      byFlowKey(right ? WidgetKeys.feedbackCorrect : WidgetKeys.feedbackWrong),
      findsOneWidget,
      reason: '"$answer" for "$prompt"',
    );
    await tapFlow(tester, byFlowKey(WidgetKeys.feedbackContinue));
  }
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
}

/// Every form the market list's words take in these tests.
const _market = {'pomme', 'pomme verte', 'poire', '사과', '배'};

/// The word the current card asks about: the one of [words] inside [area].
String _prompt(WidgetTester tester, String area, Set<String> words) {
  final texts = find
      .descendant(of: byFlowKey(area), matching: find.byType(Text))
      .evaluate()
      .map((element) => (element.widget as Text).data)
      .whereType<String>()
      .where(words.contains)
      .toList();
  expect(texts, hasLength(1), reason: 'one prompt on screen');
  return texts.single;
}

/// The live words of the list called [name], word → language.
Future<Map<String, String>> _liveWords(FlowApp app, String name) async {
  final list = await (app.db.select(
    app.db.vocabularyListsTable,
  )..where((t) => t.name.equals(name) & t.isDeleted.equals(false))).getSingle();
  final concepts = await (app.db.select(
    app.db.conceptsTable,
  )..where((c) => c.listId.equals(list.id) & c.isDeleted.equals(false))).get();
  final variants =
      await (app.db.select(app.db.wordVariantsTable)..where(
            (v) =>
                v.conceptId.isIn(concepts.map((c) => c.id)) &
                v.isDeleted.equals(false),
          ))
          .get();
  return {for (final v in variants) v.word: v.langCode};
}

/// The reviews recorded on each live word of the list [name], summed over
/// the progress rows of its variants (the starter lists hold the same words).
Future<Map<String, int>> _reviewsByWord(FlowApp app, String name) async {
  final rows = await app.db
      .customSelect(
        'SELECT v.word AS word, SUM(p.reps) AS reps '
        'FROM variant_progress p JOIN word_variants v ON v.id = p.variant_id '
        'JOIN concepts c ON c.id = v.concept_id '
        'JOIN vocabulary_lists l ON l.id = c.list_id '
        'WHERE v.is_deleted = 0 AND l.name = ? GROUP BY v.word',
        variables: [Variable.withString(name)],
      )
      .get();
  return {
    for (final row in rows) row.read<String>('word'): row.read<int>('reps'),
  };
}
