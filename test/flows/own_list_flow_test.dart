// Layer F — Own vocabulary: the learner creates a list, types two words into
// it, and studies them right away.
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_kr/core/widget_keys.dart';

import '../helpers/flow_app.dart';

void main() {
  testWidgets('a new list gets two typed words and can be studied at once', (
    tester,
  ) async {
    final app = await launchFlowApp(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));

    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenLists));
    await tapFlow(tester, byFlowKey(WidgetKeys.listsFab));
    await tester.enterText(byFlowKey(WidgetKeys.listNameField), 'Au café');
    await tapFlow(tester, byFlowKey(WidgetKeys.listNameConfirm));
    await pumpUntilFound(tester, find.text('Au café'));
    expect(find.text('0 mots'), findsOneWidget);
    await tapFlow(tester, find.text('Au café'));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));

    for (final (french, korean) in [('café', '커피'), ('thé', '차')]) {
      await tapFlow(tester, byFlowKey(WidgetKeys.listDetailAddWord));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.addWordFr));
      await tester.enterText(byFlowKey(WidgetKeys.addWordFr), french);
      await tester.enterText(byFlowKey(WidgetKeys.addWordKo), korean);
      await tapFlow(tester, byFlowKey(WidgetKeys.addWordConfirm));
      await pumpUntilFound(tester, find.text(korean));
    }

    final list = await (app.db.select(
      app.db.vocabularyListsTable,
    )..where((t) => t.name.equals('Au café'))).getSingle();
    expect((list.ownerId, list.langA, list.langB), (flowUserId, 'fr', 'ko'));
    final variants = await app.db.select(app.db.wordVariantsTable).get();
    expect(
      variants.map((v) => v.word),
      containsAll(['café', '커피', 'thé', '차']),
    );

    await tapFlow(tester, find.text('Pratique libre'));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));
    var cards = 0;
    while (byFlowKey(WidgetKeys.cartesCard).evaluate().isNotEmpty) {
      expect(cards, lessThan(10), reason: 'the session never ended');
      await tester.tap(byFlowKey(WidgetKeys.cartesCard));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(byFlowKey(WidgetKeys.gradeKnew));
      await settleFlow(tester, rounds: 4);
      cards++;
    }
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
    expect(find.text('$cards / $cards corrects'), findsOneWidget);
    final session = await app.db.select(app.db.quizSessionsTable).getSingle();
    expect(session.listId, list.id);
    await closeFlowApp(tester);
  });
}
