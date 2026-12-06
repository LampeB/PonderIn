// Layer F — Relaunch: what the learner made and studied is still there after
// the app is closed and opened again on the same database file and the same
// saved preferences. The close is clean: a kill by the OS is not simulated.
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_kr/core/widget_keys.dart';
import 'package:vocab_kr/data/datasources/local/app_database.dart';
import 'package:vocab_kr/presentation/providers/settings/audio_settings_provider.dart';

import '../helpers/flow_app.dart';

void main() {
  testWidgets('a new list, its words, a finished session and its review '
      'dates are all back after a relaunch', (tester) async {
    var app = await launchFlowApp(tester, databaseFile: flowDatabaseFile());
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));

    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenLists));
    await tapFlow(tester, byFlowKey(WidgetKeys.listsFab));
    await tester.enterText(byFlowKey(WidgetKeys.listNameField), 'Au café');
    await tapFlow(tester, byFlowKey(WidgetKeys.listNameConfirm));
    await pumpUntilFound(tester, find.text('Au café'));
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

    await tapFlow(tester, find.text('Pratique libre'));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.cartesCard));
    await answerFlashcards(tester, miss: (shown) => shown == 0);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.summary));
    // Two words, both directions, each graded with a next review set.
    final reviewDates = await _reviewDates(app);
    expect(reviewDates, hasLength(4));
    expect(reviewDates.values.map((r) => r.$3), everyElement(isNotNull));
    final session = await app.db.select(app.db.quizSessionsTable).getSingle();

    app = await relaunchFlowApp(tester, app);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));

    // LIFE-04: the next reviews are the ones the grades set, to the second.
    expect(await _reviewDates(app), reviewDates);

    // LIFE-01 and LIFE-02: the list and its words show again.
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
    await pumpUntilFound(tester, find.text('Au café'));
    await tapFlow(tester, find.text('Au café'));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
    for (final word in ['café', '커피', 'thé', '차']) {
      expect(find.text(word), findsWidgets, reason: word);
    }

    // LIFE-03: the session is in the progress history with its score.
    await tapFlow(tester, byFlowKey(WidgetKeys.listDetailBack));
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('stats')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenStats));
    expect(find.text('SESSIONS RÉCENTES'), findsOneWidget);
    expect(find.text('Au café'), findsOneWidget);
    final percent = (100 * session.correctCount / session.cardCount).round();
    expect(find.text('$percent %'), findsOneWidget);
    await closeFlowApp(tester);
  });

  testWidgets('starter lists are not seeded again, and an edited starter '
      'word and a deleted starter list stay so after a relaunch', (
    tester,
  ) async {
    var app = await launchFlowApp(tester, databaseFile: flowDatabaseFile());
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
    await pumpUntilFound(tester, find.text('Salutations & politesse'));

    // LIFE-08: the learner rewrites the first greeting of a starter list.
    final greetings = await _liveList(app, 'Salutations & politesse');
    final before = await _frenchWords(app, greetings!.id);
    const edited = 'bonjour';
    expect(before, contains(edited));
    await tapFlow(tester, find.text('Salutations & politesse'));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenListDetail));
    await tapFlow(tester, byFlowKey(WidgetKeys.listDetailMenu));
    await tapFlow(tester, byFlowKey(WidgetKeys.listDetailEditItem));
    await tapFlow(tester, byFlowKey(WidgetKeys.conceptEditIcon(edited)));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.editWordFr));
    await tester.enterText(byFlowKey(WidgetKeys.editWordFr), 'salut à toi');
    await tapFlow(tester, byFlowKey(WidgetKeys.editWordConfirm));
    await pumpUntilFound(tester, find.text('salut à toi'));
    await tapFlow(tester, byFlowKey(WidgetKeys.listDetailBack));

    // LIFE-09: the learner deletes another starter list. Lists sort by last
    // change, and seeded lists can tie, so their order varies: take the first
    // one whose menu is not covered by the "new list" button.
    String? deleted;
    for (final name in [
      'La nourriture',
      'Se déplacer',
      'La vie quotidienne',
      'Les nombres & le temps',
    ]) {
      await pumpUntilFound(tester, find.text(name));
      final menu = _listCardMenu(name);
      await tester.ensureVisible(menu);
      await settleFlow(tester);
      if (_canTap(tester, menu)) {
        deleted = name;
        await tapFlow(tester, menu);
        break;
      }
    }
    expect(deleted, isNotNull, reason: 'every list menu was covered');
    await tapFlow(tester, find.text('Supprimer'));
    await pumpUntilFound(tester, find.text('Supprimer la liste ?'));
    await tapFlow(tester, find.text('Supprimer').last);
    await settleFlow(tester);
    expect(find.text(deleted!), findsNothing);
    final lists = await _liveListIds(app);

    app = await relaunchFlowApp(tester, app);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
    await pumpUntilFound(tester, find.text('Salutations & politesse'));
    await settleFlow(tester);

    // LIFE-07: the same lists, none created again.
    expect(await _liveListIds(app), lists);
    // LIFE-09: the deleted list did not come back.
    expect(find.text(deleted), findsNothing);
    expect(await _liveList(app, deleted), isNull);
    // LIFE-08: the edit is still there, and the seed word did not return.
    expect(await _frenchWords(app, greetings.id), [
      for (final word in before) word == edited ? 'salut à toi' : word,
    ]);
    await tapFlow(tester, find.text('Salutations & politesse'));
    await pumpUntilFound(tester, find.text('salut à toi'));
    expect(find.text(edited), findsNothing);
    await closeFlowApp(tester);
  });

  testWidgets('the app language chosen in the settings is kept after a '
      'relaunch', (tester) async {
    var app = await launchFlowApp(tester, databaseFile: flowDatabaseFile());
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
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
    await tapFlow(tester, find.text('English'));
    await tester.tapAt(const Offset(8, 8));
    await settleFlow(tester);
    expect(find.text('App language'), findsOneWidget);

    app = await relaunchFlowApp(tester, app);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    expect(
      Localizations.localeOf(
        tester.element(byFlowKey(WidgetKeys.screenHome)),
      ).languageCode,
      'en',
    );
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('profile')));
    await tapFlow(tester, byFlowKey(WidgetKeys.profileTileSettings));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenSettings));
    await tester.scrollUntilVisible(
      find.text('App language'),
      300,
      scrollable: find
          .descendant(
            of: byFlowKey(WidgetKeys.screenSettings),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text("Langue de l'application"), findsNothing);
    await closeFlowApp(tester);
  });

  // Known defect (V1-03, V1-04): the streak is computed on the device from
  // the server profile and the local study days, but the profile is not kept
  // on the device, so a relaunch without network loses the 4 days the server
  // confirmed. When the profile is kept, this test must expect '4 JOURS'.
  testWidgets('a 4-day streak shows 0 after a relaunch without network '
      '(known defect)', (tester) async {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    var app = await launchFlowApp(
      tester,
      databaseFile: flowDatabaseFile(),
      profile: {'current_streak': 4, 'last_study_date': today},
    );
    await pumpUntilFound(tester, find.text('4 JOURS'));

    app = await relaunchFlowApp(tester, app, network: false);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    await settleFlow(tester);
    expect(find.text('0 JOURS'), findsOneWidget);
    expect(find.text('4 JOURS'), findsNothing);
    await closeFlowApp(tester);
    // The failed profile requests leave timers behind: let them fire.
    await tester.pump(const Duration(minutes: 5));
  });

  // LIFE-06: the choices made in the app come back after a relaunch.
  testWidgets('the theme, language, voice speed, reminder and direction '
      'chosen come back after a relaunch', (tester) async {
    var app = await launchFlowApp(tester, databaseFile: flowDatabaseFile());
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));

    // Direction: Korean to French.
    await tapFlow(tester, byFlowKey(WidgetKeys.homePairPicker));
    await tapFlow(tester, byFlowKey(WidgetKeys.homePair('ko', 'fr')));
    await pumpUntilFound(tester, find.text('KO → FR'));

    // Reminder off.
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('profile')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenProfile));
    await tapFlow(tester, byFlowKey(WidgetKeys.profileTileNotifications));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenNotifications));
    await tapFlow(
      tester,
      find.descendant(
        of: find.ancestor(
          of: find.text("Rappel d'étude"),
          matching: find.byWidgetPredicate(
            (widget) => widget.runtimeType.toString() == '_SwitchTile',
          ),
        ),
        matching: find.byType(Switch),
      ),
    );
    await tapFlow(tester, find.byTooltip('Retour'));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenProfile));

    // Dark theme, fast voice, English.
    await tapFlow(tester, byFlowKey(WidgetKeys.profileTileSettings));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenSettings));
    await tapFlow(tester, find.byIcon(Icons.dark_mode_outlined));
    final settings = find
        .descendant(
          of: byFlowKey(WidgetKeys.screenSettings),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Rapide'),
      300,
      scrollable: settings,
    );
    await tapFlow(tester, find.text('Rapide'));
    await tester.scrollUntilVisible(
      find.text("Langue de l'application"),
      300,
      scrollable: settings,
    );
    await tapFlow(tester, find.text("Langue de l'application"));
    await tapFlow(tester, find.text('English'));
    await tester.tapAt(const Offset(8, 8));
    await settleFlow(tester);
    expect(find.text('App language'), findsOneWidget);

    app = await relaunchFlowApp(tester, app);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.dark,
    );
    expect(find.text('KO → FR'), findsWidgets);
    expect(app.reminders.daily, isEmpty);
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('profile')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenProfile));
    await tapFlow(tester, byFlowKey(WidgetKeys.profileTileSettings));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenSettings));
    expect(find.text('Settings'), findsWidgets);
    final reopened = find
        .descendant(
          of: byFlowKey(WidgetKeys.screenSettings),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Fast'),
      300,
      scrollable: reopened,
    );
    expect(
      ProviderScope.containerOf(
        tester.element(byFlowKey(WidgetKeys.screenSettings)),
      ).read(audioSettingsProvider).speechRate,
      1.1,
    );
    await closeFlowApp(tester);
  });
}

/// Each studied card's FSRS state and review dates, by variant and direction.
Future<Map<String, (String, DateTime?, DateTime?)>> _reviewDates(
  FlowApp app,
) async {
  final rows = await app.db.select(app.db.variantProgressTable).get();
  return {
    for (final row in rows)
      '${row.variantId} ${row.direction}': (
        row.state,
        row.lastReview,
        row.nextReview,
      ),
  };
}

/// The ⋮ menu of the list card named [name].
Finder _listCardMenu(String name) => find.descendant(
  of: find.ancestor(
    of: find.text(name),
    matching: find.byWidgetPredicate(
      (widget) => widget.runtimeType.toString() == '_ListCard',
    ),
  ),
  matching: find.byIcon(Icons.more_vert),
);

/// Whether a tap at the centre of [target] would reach it.
bool _canTap(WidgetTester tester, Finder target) {
  final box = tester.renderObject(target);
  final hits = tester.hitTestOnBinding(tester.getCenter(target));
  return hits.path.any((entry) => identical(entry.target, box));
}

Future<VocabularyListsTableData?> _liveList(FlowApp app, String name) =>
    (app.db.select(app.db.vocabularyListsTable)
          ..where((t) => t.name.equals(name) & t.isDeleted.equals(false)))
        .getSingleOrNull();

Future<Set<String>> _liveListIds(FlowApp app) async {
  final rows = await (app.db.select(
    app.db.vocabularyListsTable,
  )..where((t) => t.isDeleted.equals(false))).get();
  return rows.map((row) => row.id).toSet();
}

/// The French words of [listId]'s live concepts, in concept order.
Future<List<String>> _frenchWords(FlowApp app, String listId) async {
  final concepts = app.db.conceptsTable;
  final variants = app.db.wordVariantsTable;
  final rows =
      await (app.db.select(variants).join([
              innerJoin(concepts, concepts.id.equalsExp(variants.conceptId)),
            ])
            ..where(
              concepts.listId.equals(listId) &
                  concepts.isDeleted.equals(false) &
                  variants.isDeleted.equals(false) &
                  variants.langCode.equals('fr'),
            )
            ..orderBy([OrderingTerm.asc(concepts.id)]))
          .get();
  return [for (final row in rows) row.readTable(variants).word];
}
