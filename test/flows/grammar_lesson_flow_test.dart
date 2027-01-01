// Layer F — Grammar lesson: a locked lesson points to the vocabulary it
// needs; once that vocabulary is known, the learner opens the real lesson
// and starts its practice.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/errors/failure.dart';
import 'package:ponderin/core/utils/fsrs_algorithm.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/domain/entities/variant_progress.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import 'package:ponderin/presentation/providers/quiz/quiz_provider.dart';

import '../helpers/flow_app.dart';

// Bundled curriculum identities: this rule needs two starter lists.
const _ruleId = 'particules-sujet-objet-i-ga-eul-reul';
const _prerequisites = ['starter-greetings', 'starter-food'];

/// Records graduated FSRS progress for every word of one French to Korean
/// starter list, through the production repositories (as if studied).
Future<void> _knowStarterList(WidgetTester tester, String token) async {
  final container = ProviderScope.containerOf(
    tester.element(find.byType(MaterialApp)),
  );
  final lists = await container.read(myListsProvider.future);
  final list = lists.firstWhere(
    (list) => list.seedId?.startsWith('$token:fr>ko') == true,
  );
  final vocabulary = container.read(vocabularyRepositoryProvider);
  final progress = container.read(progressRepositoryProvider);
  final concepts = await vocabulary.watchConcepts(list.id).first;
  // Runs while the test pumps: report problems by throwing, not expect().
  if (concepts.isEmpty) throw StateError('$token has no words');
  final now = DateTime.now();
  for (final concept in concepts) {
    final variant = (await vocabulary.getVariants(
      concept.id,
    )).valueOrNull!.first;
    final current = (await progress.getProgress(
      variantId: variant.id,
      direction: QuizDirection.frToKo,
    )).valueOrNull!;
    final saved = await progress.updateProgress(
      current.copyWith(
        state: CardState.review,
        scheduledDays: 21,
        reps: 3,
        lastReview: now,
        nextReview: now.add(const Duration(days: 21)),
      ),
    );
    if (!saved.isSuccess) throw StateError('progress not saved in $token');
  }
}

void main() {
  testWidgets('a locked lesson leads to its vocabulary, then opens and '
      'starts once that vocabulary is known', (tester) async {
    final app = await launchFlowApp(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));

    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('path')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenPath));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.pathPad(_ruleId)));
    await tapFlow(tester, byFlowKey(WidgetKeys.pathPad(_ruleId)));
    expect(byFlowKey(WidgetKeys.grammarRuleOpenLesson(_ruleId)), findsNothing);
    expect(
      byFlowKey(WidgetKeys.grammarRuleClosedLesson(_ruleId)),
      findsOneWidget,
    );
    await tapFlow(
      tester,
      find
          .descendant(
            of: byFlowKey(WidgetKeys.grammarRuleCard(_ruleId)),
            matching: byFlowKey(
              WidgetKeys.grammarPrerequisiteList(_prerequisites.first),
            ),
          )
          .first,
    );
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
    expect(find.text('Salutations & politesse'), findsWidgets);

    for (final token in _prerequisites) {
      await whileFlowSettles(tester, _knowStarterList(tester, token));
    }
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('path')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.pathPad(_ruleId)));
    await tapFlow(tester, byFlowKey(WidgetKeys.pathPad(_ruleId)));
    await pumpUntilFound(
      tester,
      byFlowKey(WidgetKeys.grammarRuleOpenLesson(_ruleId)),
    );
    await tapFlow(tester, byFlowKey(WidgetKeys.grammarRuleOpenLesson(_ruleId)));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenGrammarLesson));
    expect(find.textContaining('이/가'), findsWidgets);
    // The rule ships authored lesson pages: read through them to practice.
    final practice = byFlowKey(WidgetKeys.grammarLessonPractice);
    for (var i = 0; i < 12 && practice.evaluate().isEmpty; i++) {
      await tapFlow(tester, byFlowKey(WidgetKeys.grammarLessonNext));
    }
    await tapFlow(tester, practice);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenStartSession));
    await tapFlow(tester, byFlowKey(WidgetKeys.startQuizType('typing')));
    await tapFlow(tester, byFlowKey(WidgetKeys.startCount(10)));
    await tapFlow(tester, byFlowKey(WidgetKeys.startSessionStart));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.ecrireInput));

    // Typed answers count toward rule mastery: answer each drill correctly
    // with the word the quiz itself accepts.
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp)),
    );
    var cards = 0;
    while (byFlowKey(WidgetKeys.ecrireInput).evaluate().isNotEmpty) {
      expect(cards, lessThan(30), reason: 'the drill never ended');
      // The screen owns its quiz instance; find the live one.
      final quiz = container
          .getAllProviderElements()
          .map((element) => element.origin)
          .whereType<ProviderListenable<QuizState>>()
          .map(container.read)
          .single;
      final answer = quiz.cards[quiz.currentIndex].answerWords.first;
      await tester.enterText(byFlowKey(WidgetKeys.ecrireInput), answer);
      await tapFlow(tester, byFlowKey(WidgetKeys.ecrireValidate));
      expect(byFlowKey(WidgetKeys.feedbackCorrect), findsOneWidget);
      await tapFlow(tester, byFlowKey(WidgetKeys.feedbackContinue));
      cards++;
    }
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
    expect(find.text('$cards / $cards corrects'), findsOneWidget);

    final progress = await app.db.select(app.db.grammarProgressTable).get();
    expect(progress.single.userId, flowUserId);
    expect(progress.single.ruleId, _ruleId);
    expect(progress.single.shown, cards);
    expect(progress.single.correct, cards);
    await closeFlowApp(tester);
  });
}
