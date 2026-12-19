// Layer F — Screens outside V1 (OFF-02, OFF-12, SETG-11). V1 has no account,
// no social features, no subscription, no AI and no share link (V1-04,
// V1-06): no screen, no entry, no route and no commercial cap.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ponderin/core/widget_keys.dart';

import '../helpers/flow_app.dart';

void main() {
  // OFF-02 (V1-04): a first launch opens on the home screen with no account
  // to create and no sign-in screen. The local profile is created on the
  // device and owns the starter lists (V1-03).
  testWidgets('a first launch without an account opens on the home screen, '
      'with a new local profile', (tester) async {
    final app = await launchFlowApp(tester, profileId: null);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    expect(byFlowKey(WidgetKeys.screenWelcome), findsNothing);
    expect(find.text('Commencer gratuitement'), findsNothing);
    expect(find.text("J'ai déjà un compte"), findsNothing);
    await settleFlow(tester);

    final profile = (await app.db.localProfileDao.current())!;
    expect(profile.source, 'new');
    expect(profile.linkedAccountId, isNull);
    expect(
      profile.id,
      matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-')),
    );
    final owners = await app.db
        .customSelect('SELECT DISTINCT owner_id FROM vocabulary_lists')
        .map((row) => row.read<String>('owner_id'))
        .get();
    expect(owners, [profile.id]);

    // An old link to the sign-in screens lands on the home screen too.
    GoRouter.of(tester.element(byFlowKey(WidgetKeys.screenHome))).go('/auth');
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    expect(byFlowKey(WidgetKeys.screenWelcome), findsNothing);
    await closeFlowApp(tester);
  });

  // SETG-11 (V1-06): the settings have no account, subscription or sign-out
  // section; the V1 sections are all there.
  testWidgets('the V1 settings show no account, subscription or sign-out '
      'section', (tester) async {
    await launchFlowApp(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('profile')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenProfile));
    await tapFlow(tester, byFlowKey(WidgetKeys.profileTileSettings));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenSettings));

    // Each V1 section is reached by scrolling; the last one is the language.
    for (final label in [
      'APPARENCE',
      'AUDIO & VOIX',
      'NOTIFICATIONS',
      'LANGUE',
    ]) {
      await _scrollSettingsTo(tester, find.text(label));
      expect(find.text(label), findsOneWidget, reason: label);
    }
    // At the bottom of the screen, none of the account sections was built.
    for (final label in [
      'COMPTE',
      'ABONNEMENT',
      'Passer Premium',
      'ACTIONS',
      'Se déconnecter',
    ]) {
      expect(find.text(label), findsNothing, reason: label);
    }
    await closeFlowApp(tester);
  });

  // OFF-12 (V1-06): no account, social, subscription, AI or share-link
  // screen or entry. Each menu is opened and its V1 items are checked, so the
  // test fails if the menu itself is missing. Since V1-05 the app does not
  // listen for ponderin:// links (no call to the link plugin, checked at the
  // end); their native absence is checked on the built apps by
  // tool/check-v1-native-surface.py.
  testWidgets('a V1 learner finds no sign-out, subscription, AI or '
      'share-link entry, and no social or subscription page', (tester) async {
    final app = await launchFlowApp(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    // The home avatar has no initial either: a person icon, never a '?'.
    expect(find.text('?'), findsNothing);
    expect(
      find.descendant(
        of: byFlowKey(WidgetKeys.screenHome),
        matching: find.byIcon(Icons.person_rounded),
      ),
      findsOneWidget,
    );

    // Profile tab: no name, no subscription, no sign-out; the settings and
    // reminders stay reachable.
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('profile')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenProfile));
    expect(byFlowKey(WidgetKeys.profileTileSettings), findsOneWidget);
    expect(byFlowKey(WidgetKeys.profileTileNotifications), findsOneWidget);
    expect(find.text('PRÉFÉRENCES'), findsOneWidget);
    expect(byFlowKey(WidgetKeys.profileSignOut), findsNothing);
    for (final label in ['Passer Premium', 'ABONNEMENT', 'COMPTE']) {
      expect(find.text(label), findsNothing, reason: label);
    }
    // No name: no @username line and an icon instead of an initial.
    expect(find.byKey(const Key('profile_username')), findsNothing);
    expect(find.textContaining('@'), findsNothing);
    expect(find.text('?'), findsNothing);
    expect(
      find.descendant(
        of: byFlowKey(WidgetKeys.screenProfile),
        matching: find.byIcon(Icons.person_rounded),
      ),
      findsOneWidget,
    );

    // An own list: no AI translation in the add-word dialog, no AI
    // suggestions in the list's ⋮ menu.
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('home')));
    await openNewFlowList(tester, 'Au marché');
    await tapFlow(tester, byFlowKey(WidgetKeys.listDetailAddWord));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.addWordFr));
    expect(byFlowKey(WidgetKeys.addWordAiSuggest), findsNothing);
    await tester.enterText(byFlowKey(WidgetKeys.addWordFr), 'pomme');
    await tester.enterText(byFlowKey(WidgetKeys.addWordKo), '사과');
    await tapFlow(tester, byFlowKey(WidgetKeys.addWordConfirm));
    await pumpUntilFound(tester, find.text('사과'));
    await tapFlow(tester, byFlowKey(WidgetKeys.listDetailMenu));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.listDetailEditItem));
    expect(byFlowKey(WidgetKeys.listDetailAiSuggestItem), findsNothing);
    expect(find.text('Suggestions IA'), findsNothing);
    await _dismissMenu(tester, byFlowKey(WidgetKeys.listDetailEditItem));

    // The lists screen: a share link in the list's ⋮ menu.
    final listId =
        (await app.db
                .customSelect(
                  'SELECT id FROM vocabulary_lists WHERE name = ?',
                  variables: [Variable.withString('Au marché')],
                )
                .getSingle())
            .read<String>('id');
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenLists));
    final card = find.byKey(ValueKey(listId));
    await _scrollListsTo(tester, card);
    await tapUncovered(
      tester,
      find.descendant(of: card, matching: find.byIcon(Icons.more_vert)),
    );
    await pumpUntilFound(tester, find.text('Renommer'));
    expect(find.text('Lien de partage'), findsNothing);
    await _dismissMenu(tester, find.text('Renommer'));

    // Social and the subscription offer have no route: an old address shows
    // the not-found page.
    expect(byFlowKey(WidgetKeys.navTab('social')), findsNothing);
    for (final address in ['/social', '/paywall', '/import?token=abc']) {
      GoRouter.of(
        tester.element(byFlowKey(WidgetKeys.screenLists)),
      ).go(address);
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenNotFound));
      expect(byFlowKey(WidgetKeys.screenSocial), findsNothing);
      expect(byFlowKey(WidgetKeys.screenPaywall), findsNothing);
      expect(byFlowKey(WidgetKeys.screenImport), findsNothing);
      GoRouter.of(
        tester.element(byFlowKey(WidgetKeys.screenNotFound)),
      ).go('/lists');
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenLists));
    }
    // V1 declares no ponderin:// link (V1-05) and never asks the plugin for
    // one: no initial link read, no link stream opened.
    expect(flowAppLinksCalls, isEmpty);
    await closeFlowApp(tester);
  });

  // OFF-12 (V1-06), the commercial quotas: V1 removes them, so a learner
  // creates as many lists as they like. Before V1-06 the fourth own list was
  // refused and the subscription offer opened instead.
  testWidgets('a fourth own list is created, with no subscription offer', (
    tester,
  ) async {
    final app = await launchFlowApp(tester);
    for (final name in ['Liste 1', 'Liste 2', 'Liste 3']) {
      await openNewFlowList(tester, name);
      await tapFlow(tester, byFlowKey(WidgetKeys.navTab('home')));
    }
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenLists));
    await tapFlow(tester, byFlowKey(WidgetKeys.listsFab));
    await tester.enterText(byFlowKey(WidgetKeys.listNameField), 'Liste 4');
    await tapFlow(tester, byFlowKey(WidgetKeys.listNameConfirm));
    for (var i = 0; i < 50; i++) {
      if (byFlowKey(WidgetKeys.listNameField).evaluate().isEmpty) break;
      await settleFlow(tester);
    }
    expect(byFlowKey(WidgetKeys.listNameField), findsNothing);
    await pumpUntilFound(tester, find.text('Liste 4'));
    expect(byFlowKey(WidgetKeys.screenPaywall), findsNothing);
    expect(byFlowKey(WidgetKeys.screenNotFound), findsNothing);
    final names = await app.db
        .customSelect("SELECT name FROM vocabulary_lists WHERE origin = 'user'")
        .map((row) => row.read<String>('name'))
        .get();
    expect(names, containsAll(['Liste 1', 'Liste 2', 'Liste 3', 'Liste 4']));
    await closeFlowApp(tester);
  });
}

/// Closes an open popup menu with Escape, and checks [item] went.
Future<void> _dismissMenu(WidgetTester tester, Finder item) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await settleFlow(tester);
  expect(item, findsNothing);
}

/// Scrolls the lists screen from its top until [target] is built (the
/// screen builds its cards lazily).
Future<void> _scrollListsTo(WidgetTester tester, Finder target) async {
  final list = find.byType(ListView).first;
  await tester.drag(list, const Offset(0, 5000));
  await settleFlow(tester);
  for (var step = 0; step < 40 && target.evaluate().isEmpty; step++) {
    await tester.drag(list, const Offset(0, -200));
    await settleFlow(tester);
  }
  await pumpUntilFound(tester, target);
}

/// Scrolls the settings list down until [target] is built and on screen.
Future<void> _scrollSettingsTo(WidgetTester tester, Finder target) async {
  final list = find.descendant(
    of: byFlowKey(WidgetKeys.screenSettings),
    matching: find.byType(Scrollable),
  );
  for (
    var step = 0;
    step < 40 && target.hitTestable().evaluate().isEmpty;
    step++
  ) {
    await tester.drag(list.first, const Offset(0, -200));
    await settleFlow(tester);
  }
}
