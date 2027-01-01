// Layer F — Screens outside V1 (OFF-02, OFF-12, SETG-11). V1 has no account,
// no social features, no subscription, no AI and no share link (V1-04,
// V1-06): no screen, no entry, no route and no commercial cap.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ponderin/core/widget_keys.dart';

import '../helpers/flow_app.dart';

void main() {
  // OFF-02 (V1-04): a first launch asks for the languages, with no account
  // to create and no sign-in screen, then opens the app. The local profile is created on the
  // device and owns the starter lists (V1-03).
  testWidgets('a first launch offers no account and no sign-in, and creates '
      'a local profile', (tester) async {
    final app = await launchFlowApp(tester, profileId: null);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenFirstLaunch));
    expect(byFlowKey(WidgetKeys.screenWelcome), findsNothing);
    expect(find.text('Commencer gratuitement'), findsNothing);
    expect(find.textContaining('compte'), findsNothing);
    await startFirstLaunch(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenPath));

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

    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('home')));

    // An old link to the sign-in screens lands on the home screen too.
    GoRouter.of(tester.element(byFlowKey(WidgetKeys.screenHome))).go('/auth');
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    expect(byFlowKey(WidgetKeys.screenWelcome), findsNothing);
    await closeFlowApp(tester);
  });

  // SETG-11 (V1-06): Me has no account, subscription or sign-out; the V1
  // settings are all there.
  testWidgets('the V1 settings show no account, subscription or sign-out '
      'section', (tester) async {
    await launchFlowApp(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('profile')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenProfile));
    for (final key in [
      WidgetKeys.profilePair,
      WidgetKeys.profileTileNotifications,
      WidgetKeys.profileStackSize,
      WidgetKeys.profileTileVoice,
      WidgetKeys.profileRipples,
      WidgetKeys.profileLanguage,
    ]) {
      expect(byFlowKey(key), findsOneWidget, reason: key);
    }
    Future<void> expectNoAccount() async {
      expect(byFlowKey(WidgetKeys.profileSignOut), findsNothing);
      for (final label in [
        'Compte',
        'Abonnement',
        'Premium',
        'Se déconnecter',
      ]) {
        expect(find.textContaining(label), findsNothing, reason: label);
      }
    }

    await expectNoAccount();
    await tapFlow(tester, byFlowKey(WidgetKeys.profileTileVoice));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenVoice));
    await expectNoAccount();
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
    await launchFlowApp(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    // Today shows no avatar, so no initial of a missing name ('?').
    expect(find.text('?'), findsNothing);

    // Me: no name, no subscription, no sign-out; the voice settings and the
    // reminders stay reachable.
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('profile')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenProfile));
    expect(byFlowKey(WidgetKeys.profileTileVoice), findsOneWidget);
    expect(byFlowKey(WidgetKeys.profileTileNotifications), findsOneWidget);
    expect(byFlowKey(WidgetKeys.profileSignOut), findsNothing);
    for (final label in ['Premium', 'Abonnement', 'Compte']) {
      expect(find.textContaining(label), findsNothing, reason: label);
    }
    // No name: no @username line, the title is the name of the tab.
    expect(find.byKey(const Key('profile_username')), findsNothing);
    expect(find.textContaining('@'), findsNothing);
    expect(find.text('?'), findsNothing);
    expect(
      find.descendant(
        of: byFlowKey(WidgetKeys.screenProfile),
        matching: find.text('moi'),
      ),
      findsOneWidget,
    );

    // An own list: no AI translation in the add-word dialog, no AI
    // suggestions and no share link in the list's ⋮ menu.
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('home')));
    await openNewFlowList(tester, 'Au marché');
    await tapFlow(tester, byFlowKey(WidgetKeys.listDetailAddWord));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.addWordFr));
    expect(byFlowKey(WidgetKeys.addWordAiSuggest), findsNothing);
    await tester.enterText(byFlowKey(WidgetKeys.addWordFr), 'pomme');
    await tester.enterText(byFlowKey(WidgetKeys.addWordKo), '사과');
    await tapFlow(tester, byFlowKey(WidgetKeys.addWordConfirm));
    await pumpUntilFound(tester, find.text('사과'));
    final export = byFlowKey(WidgetKeys.listDetailExport);
    await tapFlow(tester, byFlowKey(WidgetKeys.listDetailMenu));
    await pumpUntilFound(tester, export);
    expect(byFlowKey(WidgetKeys.listDetailAiSuggestItem), findsNothing);
    expect(find.text('Suggestions IA'), findsNothing);
    expect(byFlowKey(WidgetKeys.listDetailShareLink), findsNothing);
    expect(find.text('Lien de partage'), findsNothing);
    await _dismissMenu(tester, export);
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenLists));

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
    await scrollListsTo(tester, find.text('Liste 4'));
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
