// Layer F — Deleting a list: the learner opens the delete dialog of one list
// and cancels, then deletes it for good, and every other list keeps its
// words and its progress.
import 'package:drift/drift.dart' show BooleanExpressionOperators;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_kr/core/widget_keys.dart';

import '../helpers/flow_app.dart';

void main() {
  testWidgets('cancelling a list deletion keeps everything, and deleting it '
      'leaves the other lists and their progress intact', (tester) async {
    final app = await launchFlowApp(tester);
    // Two own lists and a starter list, each studied once, so that all
    // three have words and progress rows.
    await _studiedList(tester, 'Au marché', [('pomme', '사과'), ('poire', '배')]);
    await _studiedList(tester, 'À la gare', [('train', '기차'), ('billet', '표')]);
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenLists));
    await _scrollTo(tester, find.text(_starter));
    await tapUncovered(tester, find.text(_starter));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
    await _practise(tester);
    await tapFlow(tester, byFlowKey(WidgetKeys.listDetailBack));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenLists));
    final station = await _listId(app, 'À la gare');
    final market = await _listId(app, 'Au marché');
    final starter = await _listId(app, _starter);
    final before = await _snapshot(app);
    for (final id in [station, market, starter]) {
      expect(
        before.where((row) => row.startsWith('progress $id ')),
        isNotEmpty,
        reason: id,
      );
    }

    // LIST-08: delete, then cancel in the dialog: nothing is removed.
    await _openDeleteDialog(tester, station);
    await tapFlow(tester, find.text('Annuler'));
    expect(find.byType(AlertDialog), findsNothing);
    expect(_card(station), findsOneWidget);
    expect(await _snapshot(app), before);

    // LIST-10: delete and confirm: the list and its progress go, every
    // other list, starter lists included, keeps its words and progress.
    await _openDeleteDialog(tester, station);
    await tapFlow(
      tester,
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Supprimer'),
      ),
    );
    await settleFlow(tester);
    expect(_card(station), findsNothing);
    final after = await _snapshot(app);
    expect(
      after,
      before.where((row) => !row.contains(station)).toSet()
        ..add('list $station deleted'),
    );

    // The remaining list still opens on its words, and a practice of it
    // asks its own cards only.
    await tapUncovered(tester, find.text('Au marché'));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
    for (final word in ['pomme', 'poire', '사과', '배']) {
      expect(find.text(word), findsOneWidget);
    }
    final seen = await _eventIds(app);
    await _practise(tester);
    final events = (await app.db.select(app.db.reviewEventsTable).get()).where(
      (event) => !seen.contains(event.id),
    );
    expect(events, isNotEmpty);
    expect(events.map((event) => event.listId).toSet(), {market});
    await closeFlowApp(tester);
  });
}

const _starter = 'Salutations & politesse';

/// Creates [name] with [words], practises it once and comes back to the
/// home screen.
Future<void> _studiedList(
  WidgetTester tester,
  String name,
  List<(String, String)> words,
) async {
  await openNewFlowList(tester, name);
  for (final (french, korean) in words) {
    await addFlowWord(tester, french, korean);
  }
  await _practise(tester);
  await tapFlow(tester, byFlowKey(WidgetKeys.listDetailBack));
  await tapFlow(tester, byFlowKey(WidgetKeys.navTab('home')));
}

/// Practises the open list once with flashcards, every card known.
Future<void> _practise(WidgetTester tester) async {
  await tapFlow(tester, find.text('Pratique libre'));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));
  await answerFlashcards(tester);
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
  await tapFlow(tester, byFlowKey(WidgetKeys.summaryDone));
  await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
}

/// The card of the list [id] on the lists screen (keyed by its id).
Finder _card(String id) => find.byKey(ValueKey(id));

/// Scrolls the lists screen from its top until [target] is built. The
/// screen builds its cards lazily, and lists changed in the same second
/// (the starter lists) come in any order, so a card may sit at the bottom.
Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  final list = find.byType(ListView).first;
  await tester.drag(list, const Offset(0, 5000));
  await settleFlow(tester);
  for (var step = 0; step < 40 && target.evaluate().isEmpty; step++) {
    await tester.drag(list, const Offset(0, -200));
    await settleFlow(tester);
  }
  await pumpUntilFound(tester, target);
}

/// Opens the ⋮ menu of the list [id] and picks "Supprimer".
Future<void> _openDeleteDialog(WidgetTester tester, String id) async {
  await _scrollTo(tester, _card(id));
  await tapUncovered(
    tester,
    find.descendant(of: _card(id), matching: find.byIcon(Icons.more_vert)),
  );
  await tapFlow(tester, find.text('Supprimer'));
  await pumpUntilFound(tester, find.text('Supprimer la liste ?'));
}

Future<String> _listId(FlowApp app, String name) async =>
    (await (app.db.select(app.db.vocabularyListsTable)
              ..where((t) => t.name.equals(name) & t.isDeleted.equals(false)))
            .getSingle())
        .id;

Future<Set<String>> _eventIds(FlowApp app) async => {
  for (final event in await app.db.select(app.db.reviewEventsTable).get())
    event.id,
};

/// Every list, word and progress row of the learner, one line each, led by
/// the id of the list it belongs to. A deleted list shows as such; deleted
/// words and progress rows are left out.
Future<Set<String>> _snapshot(FlowApp app) async {
  final lists = await app.db.select(app.db.vocabularyListsTable).get();
  final concepts = await (app.db.select(
    app.db.conceptsTable,
  )..where((c) => c.isDeleted.equals(false))).get();
  final listOf = {for (final c in concepts) c.id: c.listId};
  final variants = await (app.db.select(
    app.db.wordVariantsTable,
  )..where((v) => v.isDeleted.equals(false))).get();
  final listOfVariant = {
    for (final v in variants)
      if (listOf.containsKey(v.conceptId)) v.id: listOf[v.conceptId]!,
  };
  final progress = await app.db.select(app.db.variantProgressTable).get();
  return {
    for (final list in lists)
      list.isDeleted
          ? 'list ${list.id} deleted'
          : 'list ${list.id} ${list.name} ${list.wordCount}',
    for (final v in variants)
      if (listOfVariant.containsKey(v.id))
        'word ${listOfVariant[v.id]} ${v.conceptId} ${v.langCode}:${v.word}',
    for (final row in progress)
      'progress ${listOfVariant[row.variantId]} ${row.variantId} '
          '${row.direction} ${row.state} ${row.reps} ${row.nextReview}',
  };
}
