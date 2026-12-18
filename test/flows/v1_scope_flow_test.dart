// Layer F — Screens outside V1 (OFF-02, OFF-12, SETG-11). V1 has no account,
// no social features, no subscription, no AI and no share link (V1-04,
// V1-05, V1-06). OFF-02 is fixed (V1-04). The other lots are not delivered
// yet, so their tests record the current behaviour as a known defect: when a
// lot ships, its test is inverted to assert the screen or entry is gone.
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

  // SETG-11 (V1-06): the target is a settings screen with none of these
  // three sections.
  testWidgets('the V1 settings still show the account, subscription and '
      'sign-out sections (known defect)', (tester) async {
    await launchFlowApp(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('profile')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenProfile));
    await tapFlow(tester, byFlowKey(WidgetKeys.profileTileSettings));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenSettings));

    for (final label in [
      'COMPTE',
      'ABONNEMENT',
      'Passer Premium',
      'Se déconnecter',
    ]) {
      await _scrollSettingsTo(tester, find.text(label));
      expect(find.text(label), findsOneWidget, reason: label);
    }
    await closeFlowApp(tester);
  });

  // OFF-12 (V1-05, V1-06): the target is no account, social, subscription,
  // AI or share-link screen or entry anywhere in the app. Not covered here:
  // the paywall reached through the commercial quotas (new list, new word,
  // AI suggestions) and the ponderin://import and ponderin://auth links.
  testWidgets('a V1 learner still reaches sign-out, subscription, AI and '
      'share-link entries (known defect)', (tester) async {
    final app = await launchFlowApp(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));

    // Profile tab: sign-out and the subscription offer.
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('profile')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenProfile));
    expect(byFlowKey(WidgetKeys.profileSignOut), findsOneWidget);
    expect(find.text('Passer Premium'), findsOneWidget);

    // An own list: AI translation in the add-word dialog, AI suggestions in
    // the list's ⋮ menu.
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('home')));
    await openNewFlowList(tester, 'Au marché');
    await tapFlow(tester, byFlowKey(WidgetKeys.listDetailAddWord));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.addWordFr));
    expect(byFlowKey(WidgetKeys.addWordAiSuggest), findsOneWidget);
    await tester.enterText(byFlowKey(WidgetKeys.addWordFr), 'pomme');
    await tester.enterText(byFlowKey(WidgetKeys.addWordKo), '사과');
    await tapFlow(tester, byFlowKey(WidgetKeys.addWordConfirm));
    await pumpUntilFound(tester, find.text('사과'));
    await tapFlow(tester, byFlowKey(WidgetKeys.listDetailMenu));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.listDetailAiSuggestItem));
    expect(find.text('Suggestions IA'), findsOneWidget);
    await _dismissMenu(tester, byFlowKey(WidgetKeys.listDetailAiSuggestItem));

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
    await pumpUntilFound(tester, find.text('Lien de partage'));
    await _dismissMenu(tester, find.text('Lien de partage'));

    // The social screen has no tab left, but its route still opens it.
    expect(byFlowKey(WidgetKeys.navTab('social')), findsNothing);
    GoRouter.of(
      tester.element(byFlowKey(WidgetKeys.screenLists)),
    ).go('/social');
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenSocial));
    await closeFlowApp(tester);
  });

  // OFF-12 (V1-06), the commercial quotas: V1 removes them, so a learner
  // creates as many lists as they like. Today the fourth own list is refused
  // and the subscription offer opens instead.
  testWidgets('a fourth own list opens the subscription offer instead '
      '(known defect)', (tester) async {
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
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenPaywall));
    final names = await app.db
        .customSelect('SELECT name FROM vocabulary_lists')
        .map((row) => row.read<String>('name'))
        .get();
    expect(names, isNot(contains('Liste 4')));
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
