// Layer D — The V1 local identity (V1-03,
// docs/plans/2026-12-18-local-identity.md): the profile is created at the
// first launch, takes over the existing data without changing a row, picks
// one owner by the rule Thomas chose, survives an interruption and is never
// created twice. Real SQLite.
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/data/datasources/local/daos/local_profile_dao.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import 'package:ponderin/presentation/providers/profile/local_profile_provider.dart';

// Unix seconds, as Drift stores DateTime columns.
const _older = 1764000000;
const _newer = 1765000000;

/// Writes, for [owner], one list with one word, its progress, a review, a
/// session, a grammar row and a study day, all dated [at].
Future<void> _ownerRows(
  AppDatabase db,
  String owner, {
  required int at,
  String origin = 'user',
  bool progress = true,
}) async {
  Future<void> run(String sql, List<Object?> args) =>
      db.customStatement(sql, args);
  await run(
    'INSERT INTO vocabulary_lists (id, owner_id, name, origin, created_at, '
    'updated_at) VALUES (?, ?, ?, ?, ?, ?)',
    ['list-$owner', owner, 'Liste', origin, at, at],
  );
  await run(
    'INSERT INTO concepts (id, list_id, created_at, updated_at) '
    'VALUES (?, ?, ?, ?)',
    ['concept-$owner', 'list-$owner', at, at],
  );
  await run(
    'INSERT INTO word_variants (id, concept_id, lang_code, word, position, '
    'created_at, updated_at) VALUES (?, ?, ?, ?, 0, ?, ?)',
    ['variant-$owner', 'concept-$owner', 'ko', '밥', at, at],
  );
  if (!progress) return;
  await run(
    'INSERT INTO variant_progress (id, user_id, variant_id, direction, '
    'created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?)',
    ['progress-$owner', owner, 'variant-$owner', 'fr>ko', at, at],
  );
  await run(
    'INSERT INTO review_events (id, user_id, variant_id, direction, mode, '
    'correct, rating, created_at) VALUES (?, ?, ?, ?, ?, 1, ?, ?)',
    [
      'review-$owner',
      owner,
      'variant-$owner',
      'fr>ko',
      'flashcard',
      'good',
      at,
    ],
  );
  await run('INSERT INTO quiz_study_days (user_id, study_date) VALUES (?, ?)', [
    owner,
    DateTime.fromMillisecondsSinceEpoch(
      at * 1000,
      isUtc: true,
    ).toIso8601String().substring(0, 10),
  ]);
}

/// Every row of every table except the profile's, in a stable order.
Future<Map<String, List<Map<String, Object?>>>> _allRows(AppDatabase db) async {
  final tables = await db
      .customSelect(
        "SELECT name FROM sqlite_master WHERE type = 'table' "
        "AND name NOT LIKE 'sqlite_%' AND name != 'local_profile' "
        'ORDER BY name',
      )
      .map((row) => row.read<String>('name'))
      .get();
  return {
    for (final table in tables)
      table: [
        for (final row
            in await db.customSelect('SELECT * FROM "$table" ORDER BY 1').get())
          row.data,
      ],
  };
}

Future<LocalProfileTableData> _ensure(
  AppDatabase db, {
  String? lastSession,
  String newId = 'new-profile-id',
}) => db.localProfileDao.ensureProfile(
  lastSessionOwner: lastSession,
  newId: () => newId,
  now: DateTime(2026, 12, 18),
);

void main() {
  late AppDatabase db;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    await db.customSelect('SELECT 1').get();
  });
  tearDown(() => db.close());

  test('a new install gets a new profile, and a second launch the same '
      'one', () async {
    final profile = await _ensure(db);
    expect(
      (profile.id, profile.source, profile.linkedAccountId),
      ('new-profile-id', 'new', null),
    );
    final again = await _ensure(db, newId: 'another-id');
    expect(again, profile);
    expect(await db.select(db.localProfileTable).get(), [profile]);
  });

  test('an install with one former account takes it over without changing '
      'a row', () async {
    await _ownerRows(db, 'account-a', at: _older);
    final before = await _allRows(db);

    final profile = await _ensure(db);
    expect((profile.id, profile.source), ('account-a', 'taken_over'));
    expect(await _allRows(db), before);
  });

  test('with several owners and no stored session, the most recent activity '
      'wins and the other stays dormant, untouched', () async {
    await _ownerRows(db, 'account-a', at: _older);
    await _ownerRows(db, 'account-b', at: _newer);
    final before = await _allRows(db);

    final profile = await _ensure(db);
    expect(profile.id, 'account-b');
    expect(await _allRows(db), before);
  });

  test(
    'the owner of the last signed-in session wins when it owns rows',
    () async {
      await _ownerRows(db, 'account-a', at: _older);
      await _ownerRows(db, 'account-b', at: _newer);
      expect((await _ensure(db, lastSession: 'account-a')).id, 'account-a');
    },
  );

  test('a stored session that owns no row falls back to the most recent '
      'activity', () async {
    await _ownerRows(db, 'account-a', at: _older);
    await _ownerRows(db, 'account-b', at: _newer);
    expect((await _ensure(db, lastSession: 'account-c')).id, 'account-b');
  });

  test('a word edited last counts as the most recent activity', () async {
    await _ownerRows(db, 'account-a', at: _older);
    await _ownerRows(db, 'account-b', at: _newer);
    // Editing a word only touches its variant row (or its concept row).
    await db.customStatement(
      'UPDATE word_variants SET updated_at = ? WHERE id = ?',
      [_newer + 60, 'variant-account-a'],
    );
    expect((await _ensure(db)).id, 'account-a');
    await db.customStatement('DELETE FROM local_profile');
    await db.customStatement(
      'UPDATE word_variants SET updated_at = ? WHERE id = ?',
      [_older, 'variant-account-a'],
    );
    await db.customStatement(
      'UPDATE concepts SET updated_at = ? WHERE id = ?',
      [_newer + 60, 'concept-account-a'],
    );
    expect((await _ensure(db)).id, 'account-a');
  });

  test(
    'two owners last active at the same moment: the smaller id wins',
    () async {
      await _ownerRows(db, 'account-b', at: _newer);
      await _ownerRows(db, 'account-a', at: _newer);
      expect((await _ensure(db)).id, 'account-a');
    },
  );

  test('rows written without an owner never become the profile', () async {
    await _ownerRows(db, '', at: _newer);
    final profile = await _ensure(db);
    expect((profile.id, profile.source), ('new-profile-id', 'new'));
  });

  test('the inventory counts what each owner holds, without content', () async {
    await _ownerRows(db, 'account-a', at: _older, origin: 'starter');
    await _ownerRows(db, 'account-b', at: _newer, progress: false);
    final owners = await db.localProfileDao.inventory();
    expect(owners.map((o) => o.ownerId), ['account-a', 'account-b']);
    final a = owners.first;
    expect(a.listsByOrigin, {'starter': 1});
    expect((a.words, a.progressRows, a.reviewEvents), (1, 1, 1));
    expect(a.lastActivity, DateTime.fromMillisecondsSinceEpoch(_older * 1000));
    final b = owners.last;
    expect((b.words, b.progressRows, b.reviewEvents), (1, 0, 0));
    expect(b.toString(), isNot(contains('Liste')));
    expect(shortOwnerId('0123456789abcdef'), '01234567…');
  });

  test('a first launch interrupted before the commit leaves no profile, and '
      'the next launch gets the same result', () async {
    final dir = await Directory.systemTemp.createTemp('local_profile');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/app.sqlite');
    final first = AppDatabase.forTesting(NativeDatabase(file));
    await _ownerRows(first, 'account-a', at: _older);
    await first.customStatement(
      'CREATE TRIGGER injected_fault BEFORE INSERT ON local_profile '
      "BEGIN SELECT RAISE(ABORT, 'killed'); END",
    );
    final before = await _allRows(first);
    await expectLater(_ensure(first), throwsA(anything));
    expect(await first.localProfileDao.current(), isNull);
    expect(await _allRows(first), before);
    await first.customStatement('DROP TRIGGER injected_fault');
    await first.close();

    final next = AppDatabase.forTesting(NativeDatabase(file));
    addTearDown(next.close);
    expect((await _ensure(next)).id, 'account-a');
  });

  group('the provider', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    ProviderContainer container() {
      final c = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('creates the profile with a random id and gives the owner', () async {
      final c = container();
      expect(c.read(localOwnerIdProvider), isNull);
      final profile = await c.read(localProfileProvider.future);
      expect(profile.source, 'new');
      expect(profile.id, matches(RegExp(r'^[0-9a-f-]{36}$')));
      expect(c.read(localOwnerIdProvider), profile.id);
    });

    // supabase_flutter 2.x stores its session under this key
    // (sb-<first label of the host>-auth-token); an SDK upgrade that changes
    // it would silently skip the last-session rule.
    test('the session key is the one supabase_flutter writes', () {
      expect(
        lastSessionStorageKey('https://abcd.supabase.co'),
        'sb-abcd-auth-token',
      );
    });

    test('takes over the owner of the session supabase_flutter left on the '
        'device, without Supabase', () async {
      await _ownerRows(db, 'account-a', at: _newer);
      await _ownerRows(db, 'account-b', at: _older);
      SharedPreferences.setMockInitialValues({
        lastSessionStorageKey('https://abcd.supabase.co'): jsonEncode({
          'access_token': 'x',
          'user': {'id': 'account-b'},
        }),
      });
      expect(
        await readLastSessionOwner(supabaseUrl: 'https://abcd.supabase.co'),
        'account-b',
      );
      final c = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          lastSessionOwnerReaderProvider.overrideWithValue(
            () => readLastSessionOwner(supabaseUrl: 'https://abcd.supabase.co'),
          ),
        ],
      );
      addTearDown(c.dispose);
      expect((await c.read(localProfileProvider.future)).id, 'account-b');
    });

    test('an unreadable stored session counts as none, and its content '
        'never reaches the log', () async {
      // A session cut in the middle of a write still holds its token.
      SharedPreferences.setMockInitialValues({
        lastSessionStorageKey('https://abcd.supabase.co'):
            '{"access_token": "secret-token-value", "user": {"id": "acc',
      });
      final logged = <String?>[];
      final previous = debugPrint;
      debugPrint = (message, {wrapWidth}) => logged.add(message);
      addTearDown(() => debugPrint = previous);
      expect(
        await readLastSessionOwner(supabaseUrl: 'https://abcd.supabase.co'),
        isNull,
      );
      expect(logged, ['local profile: last session unreadable']);
    });
  });
}
