// Layer F — Screens outside V1 that are still visible (OFF-02, OFF-12,
// SETG-11). V1 has no account, no social features, no subscription, no AI
// and no share link (V1-04, V1-05, V1-06). These lots are not delivered yet,
// so every test here records the current behaviour as a known defect: when
// a lot ships, its test is inverted to assert the screen or entry is gone.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_kr/core/widget_keys.dart';

import '../helpers/flow_app.dart';

void main() {
  // OFF-02 (V1-04): the target is a first launch that opens on the home
  // screen with no account to create.
  testWidgets('a first launch without an account opens on the Welcome sign-in '
      'screen (known defect)', (tester) async {
    await launchFlowApp(tester, signedIn: false);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenWelcome));
    expect(byFlowKey(WidgetKeys.screenHome), findsNothing);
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

    for (final label in ['COMPTE', 'ABONNEMENT', 'Upgrade', 'Se déconnecter']) {
      await _scrollSettingsTo(tester, find.text(label));
      expect(find.text(label), findsOneWidget, reason: label);
    }
    await closeFlowApp(tester);
  });

  // OFF-12 (V1-05, V1-06): the target is no account, subscription, AI or
  // share-link entry anywhere in the app. Social has no entry left in the
  // navigation; the other four are still reachable in a few taps.
  testWidgets('a V1 learner still reaches sign-out, subscription, AI and '
      'share-link entries (known defect)', (tester) async {
    await launchFlowApp(tester);
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));

    // Profile tab: sign-out and the subscription offer.
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('profile')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenProfile));
    expect(byFlowKey(WidgetKeys.profileSignOut), findsOneWidget);
    expect(find.text('Passer Premium'), findsOneWidget);

    // An own list: AI suggestions in its ⋮ menu.
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('home')));
    await openNewFlowList(tester, 'Au marché');
    await addFlowWord(tester, 'pomme', '사과');
    await tapFlow(tester, byFlowKey(WidgetKeys.listDetailMenu));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.listDetailAiSuggestItem));
    expect(find.text('Suggestions IA'), findsOneWidget);
    await tester.tapAt(const Offset(4, 4));
    await settleFlow(tester);

    // The lists screen: a share link in the list's ⋮ menu.
    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenLists));
    final card = find.ancestor(
      of: find.text('Au marché'),
      matching: find.byWidgetPredicate(
        (widget) => widget.key is ValueKey<String>,
      ),
    );
    await tapUncovered(
      tester,
      find.descendant(of: card.first, matching: find.byIcon(Icons.more_vert)),
    );
    await pumpUntilFound(tester, find.text('Lien de partage'));
    await tester.tapAt(const Offset(4, 4));
    await settleFlow(tester);

    // No navigation tab leads to the social screen.
    expect(byFlowKey(WidgetKeys.navTab('social')), findsNothing);
    expect(byFlowKey(WidgetKeys.screenSocial), findsNothing);
    await closeFlowApp(tester);
  });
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
