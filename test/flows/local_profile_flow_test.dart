// Layer F — The local profile on a real launch (V1-03, V1-04,
// docs/plans/2026-12-18-local-identity.md): an install that had an account
// takes its data over at the first V1 launch, and the rows of another owner
// stay in the file, never shown.
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';

import '../helpers/flow_app.dart';

// Unix seconds, as Drift stores DateTime columns.
const _older = 1764000000;
const _newer = 1765000000;

/// One list of [owner] named [name], with one word, last changed at [at].
Future<void> _list(
  AppDatabase db,
  String owner,
  String name, {
  required int at,
}) async {
  await db.customStatement(
    'INSERT INTO vocabulary_lists (id, owner_id, name, lang_a, lang_b, '
    'created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
    ['list-$owner', owner, name, 'fr', 'ko', at, at],
  );
  await db.customStatement(
    'INSERT INTO concepts (id, list_id, created_at, updated_at) '
    'VALUES (?, ?, ?, ?)',
    ['concept-$owner', 'list-$owner', at, at],
  );
}

void main() {
  testWidgets('a first V1 launch takes over the most recent account and '
      'never shows the other one', (tester) async {
    final app = await launchFlowApp(
      tester,
      profileId: null,
      seed: (db) async {
        await _list(db, 'old-account', 'Liste ancienne', at: _older);
        await _list(db, 'recent-account', 'Liste récente', at: _newer);
      },
    );
    await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenHome));
    final profile = (await app.db.localProfileDao.current())!;
    expect((profile.id, profile.source), ('recent-account', 'taken_over'));

    await tapFlow(tester, byFlowKey(WidgetKeys.navTab('lists')));
    await pumpUntilFound(tester, find.text('Liste récente'));
    expect(find.text('Liste ancienne', skipOffstage: false), findsNothing);

    // The dormant owner's list cannot be opened by its address either.
    GoRouter.of(
      tester.element(byFlowKey(WidgetKeys.screenLists)),
    ).go('/lists/list-old-account');
    await settleFlow(tester);
    expect(find.text('Liste ancienne', skipOffstage: false), findsNothing);

    // Nothing of the dormant owner was changed, re-owned or deleted.
    final dormant = await app.db
        .customSelect(
          "SELECT owner_id FROM vocabulary_lists WHERE id = 'list-old-account'",
        )
        .map((row) => row.read<String>('owner_id'))
        .get();
    expect(dormant, ['old-account']);
    await closeFlowApp(tester);
  });
}
