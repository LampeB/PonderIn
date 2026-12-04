// Layer F — Changing words: the learner types words with Hangul, accents and
// apostrophes, rewrites a word they already studied, deletes another, and the
// next sessions and the home screen follow those changes.
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_kr/core/widget_keys.dart';
import 'package:vocab_kr/data/datasources/local/app_database.dart';
import 'package:vocab_kr/presentation/providers/quiz/quiz_provider.dart';

import '../helpers/flow_app.dart';

void main() {
  testWidgets('words typed with Hangul, accents and apostrophes are saved and '
      'shown exactly as typed', (tester) async {
    final app = await launchFlowApp(tester);
    await _openNewList(tester, 'Écritures');

    // Precomposed (NFC) text, as phone keyboards type it, including both
    // the straight and the typographic apostrophe.
    const pairs = [
      ("l'été à Séoul", '서울의 여름'),
      ('aujourd’hui', '오늘'),
      ('œuf, Noël, garçon', '달걀, 크리스마스, 소년'),
    ];
    for (final (french, korean) in pairs) {
      await _addWord(tester, french, korean);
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

  testWidgets('a word pasted in decomposed form is kept so and refuses the '
      'same word typed composed (known defect)', (tester) async {
    final app = await launchFlowApp(tester);
    await _openNewList(tester, 'Collé');
    // "été" as some sources paste it: each e followed by a combining accent.
    const pasted = 'e\u0301te\u0301';
    await _addWord(tester, pasted, '여름');
    expect((await _liveWords(app, 'Collé')).keys, contains(pasted));
    await _startTyping(tester, QuizDirectionChoice.koToFr);
    final asked = <String>[];
    await _answerTyped(tester, asked, (_) => ('été', false), words: {'여름'});
    expect(asked.toSet(), {'여름'});
    await closeFlowApp(tester);
  });

  testWidgets('a rewritten word shows its new form in the next session and '
      'its old form is no longer accepted', (tester) async {
    final app = await launchFlowApp(tester);
    await _openNewList(tester, 'Au marché');
    await _addWord(tester, 'pomme', '사과');
    await _addWord(tester, 'poire', '배');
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
    expect(asked.toSet(), {'pomme verte', 'poire'});
    await closeFlowApp(tester);
  });

  testWidgets('a deleted word leaves the next session and the home count of '
      'cards to review', (tester) async {
    final app = await launchFlowApp(tester);
    await _openNewList(tester, 'Au marché');
    await _addWord(tester, 'pomme', '사과');
    await _addWord(tester, 'poire', '배');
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

/// Creates a list from the lists tab and opens it.
Future<void> _openNewList(WidgetTester tester, String name) async {
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
  await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenLists));
  await tapFlow(tester, byFlowKey(WidgetKeys.listsFab));
  await tester.enterText(byFlowKey(WidgetKeys.listNameField), name);
  await tapFlow(tester, byFlowKey(WidgetKeys.listNameConfirm));
  // The dialog's field holds the name too: wait for it to close.
  for (var i = 0; i < 50; i++) {
    if (byFlowKey(WidgetKeys.listNameField).evaluate().isEmpty) break;
    await settleFlow(tester);
  }
  expect(byFlowKey(WidgetKeys.listNameField), findsNothing);
  await pumpUntilFound(tester, find.text(name));
  await _tapUncovered(tester, find.text(name));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
}

/// Taps the first point of [target] that is not under another widget, as a
/// finger would. Lists sort by last change and seeded lists can tie, so the
/// new list can land last, where the "new list" button covers its middle.
Future<void> _tapUncovered(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await settleFlow(tester);
  final box = tester.renderObject(target);
  final rect = tester.getRect(target);
  for (var y = rect.top + 1; y < rect.bottom; y += 2) {
    for (var x = rect.left + 1; x < rect.right; x += 4) {
      final hits = tester.hitTestOnBinding(Offset(x, y));
      if (hits.path.any((entry) => identical(entry.target, box))) {
        await tester.tapAt(Offset(x, y));
        await settleFlow(tester);
        return;
      }
    }
  }
  fail('every point of $target is covered');
}

Future<void> _addWord(WidgetTester tester, String french, String korean) async {
  await tapFlow(tester, byFlowKey(WidgetKeys.listDetailAddWord));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.addWordFr));
  await tester.enterText(byFlowKey(WidgetKeys.addWordFr), french);
  await tester.enterText(byFlowKey(WidgetKeys.addWordKo), korean);
  await tapFlow(tester, byFlowKey(WidgetKeys.addWordConfirm));
  await pumpUntilFound(tester, find.text(korean));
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
