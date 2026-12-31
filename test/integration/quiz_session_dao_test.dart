// Layer D — QuizSessionDao: a session recorded against a starter draft is
// attached to the canonical list, and history reads keep their order.
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/domain/entities/app_user.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import 'package:ponderin/presentation/providers/quiz/quiz_history_provider.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/data/datasources/local/daos/vocabulary_list_dao.dart';
import '../helpers/local_owner.dart';

QuizSessionsTableCompanion _session(
  String id, {
  String? listId,
  String listName = 'Brouillon',
  required DateTime completedAt,
}) => QuizSessionsTableCompanion.insert(
  id: id,
  userId: 'u',
  listId: Value(listId),
  listName: listName,
  mode: 'typing',
  direction: 'frToKo',
  cardCount: 10,
  correctCount: 8,
  durationSeconds: 60,
  masteredWordCount: 2,
  completedAt: completedAt,
);

/// Records the SQLite query plan of every read that touches [table].
class _PlanRecorder extends QueryInterceptor {
  _PlanRecorder(this.table);

  final String table;
  final plans = <String>[];

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    if (statement.contains(table) && !statement.startsWith('EXPLAIN')) {
      final plan = await executor.runSelect(
        'EXPLAIN QUERY PLAN $statement',
        args,
      );
      plans.add(plan.map((row) => row['detail']).join('\n'));
    }
    return super.runSelect(executor, statement, args);
  }
}

void main() {
  late AppDatabase db;
  final now = DateTime.utc(2026, 11, 30, 9);

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    await db.vocabularyListDao.upsert(
      VocabularyListsTableCompanion.insert(
        id: 'canonical',
        ownerId: 'u',
        name: 'Salutations',
        createdAt: now,
        updatedAt: now,
      ),
    );
  });
  tearDown(() => db.close());

  Future<QuizSessionsTableData> stored(String id) => (db.select(
    db.quizSessionsTable,
  )..where((t) => t.id.equals(id))).getSingle();

  test('a session on an adopted starter draft is stored on the canonical '
      'list with its current name', () async {
    await db.vocabularyListDao.rememberStarterAlias(
      StarterAliasKind.list,
      'u',
      'draft',
      'canonical',
    );

    await db.quizSessionDao.insertSession(
      _session('s1', listId: 'draft', completedAt: now),
      studyDate: now,
    );

    final row = await stored('s1');
    expect(row.listId, 'canonical');
    expect(row.listName, 'Salutations');
    expect(await db.quizSessionDao.pendingStudyDays('u'), ['2026-11-30']);
  });

  test('an alias to a list missing locally keeps the recorded name', () async {
    await db.vocabularyListDao.rememberStarterAlias(
      StarterAliasKind.list,
      'u',
      'draft',
      'not-yet-pulled',
    );

    await db.quizSessionDao.insertSession(
      _session('s1', listId: 'draft', completedAt: now),
      studyDate: now,
    );

    final row = await stored('s1');
    expect(row.listId, 'not-yet-pulled');
    expect(row.listName, 'Brouillon');
  });

  test(
    'another learner\'s alias does not move this learner\'s session',
    () async {
      await db.vocabularyListDao.rememberStarterAlias(
        StarterAliasKind.list,
        'someone-else',
        'draft',
        'canonical',
      );

      await db.quizSessionDao.insertSession(
        _session('s1', listId: 'draft', completedAt: now),
        studyDate: now,
      );

      expect((await stored('s1')).listId, 'draft');
    },
  );

  test('a session without a list is stored as is', () async {
    await db.quizSessionDao.insertSession(
      _session('s1', completedAt: now),
      studyDate: now,
    );

    final row = await stored('s1');
    expect(row.listId, isNull);
    expect(row.listName, 'Brouillon');
  });

  test('the longest run of study days counts one owner, up to a day, across '
      'months and years', () async {
    Future<void> study(String userId, List<String> days) => db.batch(
      (batch) => batch.insertAll(db.quizStudyDaysTable, [
        for (final day in days)
          QuizStudyDaysTableCompanion.insert(userId: userId, studyDate: day),
      ]),
    );
    Future<int> longest(String userId, DateTime through) =>
        db.quizSessionDao.watchLongestStudyDayRun(userId, through).first;
    final today = DateTime.utc(2027, 3, 2);

    expect(await longest('u', today), 0);
    await study('u', ['2027-02-10']);
    expect(await longest('u', today), 1);
    // Four days over the new year, then two over the end of February, then
    // three days dated after today (a time zone further east).
    await study('u', ['2026-12-30', '2026-12-31', '2027-01-01', '2027-01-02']);
    await study('u', ['2027-02-28', '2027-03-01']);
    await study('u', ['2027-03-03', '2027-03-04', '2027-03-05']);
    await study('other', [for (var day = 10; day < 20; day++) '2027-01-$day']);
    expect(await longest('u', today), 4);
    // Today joins the two last runs: six days once they are all past.
    await study('u', ['2027-03-02']);
    expect(await longest('u', today), 4);
    expect(await longest('u', DateTime.utc(2027, 3, 5)), 6);
  });

  test('the mastered-over-time series is oldest first', () async {
    for (final (id, day) in [('late', 3), ('early', 1), ('middle', 2)]) {
      final at = DateTime.utc(2026, 11, day, 9);
      await db.quizSessionDao.insertSession(
        _session(id, completedAt: at),
        studyDate: at,
      );
    }

    final series = await db.quizSessionDao.getMasteredOverTime('u');
    expect(series.map((s) => s.id), ['early', 'middle', 'late']);
    final latest = await db.quizSessionDao.getSessionsByUser('u');
    expect(latest.map((s) => s.id), ['late', 'middle', 'early']);
  });

  // STAT-07: the chart gets one point per session of this user, oldest
  // first, with the mastered count each summary recorded.
  test(
    'the mastered chart points are the recorded counts, oldest first',
    () async {
      for (final (id, day, mastered, user) in [
        ('late', 3, 7, 'u'),
        ('early', 1, 2, 'u'),
        ('other', 2, 40, 'v'),
        ('middle', 2, 5, 'u'),
      ]) {
        final at = DateTime.utc(2026, 11, day, 9);
        await db.quizSessionDao.insertSession(
          _session(
            id,
            completedAt: at,
          ).copyWith(userId: Value(user), masteredWordCount: Value(mastered)),
          studyDate: at,
        );
      }
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          ...signedInAs(
            AppUser(id: 'u', email: '', username: 'u', createdAt: now),
          ),
        ],
      );
      addTearDown(container.dispose);
      final points = await container.read(masteredOverTimeProvider.future);
      expect(
        [for (final (at, n) in points) (at.toUtc(), n)],
        [
          (DateTime.utc(2026, 11, 1, 9), 2),
          (DateTime.utc(2026, 11, 2, 9), 5),
          (DateTime.utc(2026, 11, 3, 9), 7),
        ],
      );
    },
  );

  // STAT-01 and STAT-02 (V1-13, fixed): the screen lists the latest 100
  // sessions, but its totals cover the whole history.
  test(
    'the statistics totals cover every session, past the 100 listed',
    () async {
      // Both directions count (STAT-04): every other session is KO → FR.
      for (var i = 0; i < 101; i++) {
        await db.quizSessionDao.insertSession(
          _session(
            's$i',
            completedAt: now.add(Duration(minutes: i)),
          ).copyWith(direction: Value(i.isOdd ? 'koToFr' : 'frToKo')),
          studyDate: DateTime.utc(2026, 11, 30),
        );
      }
      await db.quizSessionDao.insertSession(
        QuizSessionsTableCompanion.insert(
          id: 'other-user',
          userId: 'v',
          listName: 'Autre',
          mode: 'typing',
          direction: 'frToKo',
          cardCount: 7,
          correctCount: 7,
          durationSeconds: 60,
          masteredWordCount: 0,
          completedAt: now,
        ),
        studyDate: DateTime.utc(2026, 11, 30),
      );
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          ...signedInAs(
            AppUser(id: 'u', email: '', username: 'u', createdAt: now),
          ),
        ],
      );
      addTearDown(container.dispose);
      expect(await container.read(quizHistoryProvider.future), hasLength(100));
      expect(await container.read(statsTotalsProvider.future), (
        sessions: 101,
        cards: 1010,
        correct: 808,
      ));
    },
  );

  // HOME-07: « Reprendre » follows the list of the latest session.
  test('lists are ranked by their latest session, each list once', () async {
    for (final (id, list, minutes) in [
      ('a1', 'animaux', 0),
      ('c1', 'cuisine', 1),
      ('a2', 'animaux', 2),
      ('v1', 'voyage', 3),
    ]) {
      await db.quizSessionDao.insertSession(
        _session(
          id,
          listId: list,
          completedAt: now.add(Duration(minutes: minutes)),
        ),
        studyDate: DateTime.utc(2026, 11, 30),
      );
    }
    await db.quizSessionDao.insertSession(
      _session('smart', completedAt: now.add(const Duration(minutes: 9))),
      studyDate: DateTime.utc(2026, 11, 30),
    );
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        ...signedInAs(
          AppUser(id: 'u', email: '', username: 'u', createdAt: now),
        ),
      ],
    );
    addTearDown(container.dispose);
    final sub = container.listen(recentlyStudiedListIdsProvider, (_, _) {});
    addTearDown(sub.close);
    expect(await container.read(recentlyStudiedListIdsProvider.future), [
      'voyage',
      'animaux',
      'cuisine',
    ]);

    // A new session moves its list first without reopening the screen.
    await db.quizSessionDao.insertSession(
      _session(
        'c2',
        listId: 'cuisine',
        completedAt: now.add(const Duration(minutes: 10)),
      ),
      studyDate: DateTime.utc(2026, 11, 30),
    );
    await pumpEventQueue();
    expect(container.read(recentlyStudiedListIdsProvider).value, [
      'cuisine',
      'voyage',
      'animaux',
    ]);
    expect(
      await db.quizSessionDao.watchRecentlyStudiedListIds('v').first,
      isEmpty,
    );
  });

  test(
    'two lists finished in the same second keep the last one first',
    () async {
      Future<void> finish(String id, String list) =>
          db.quizSessionDao.insertSession(
            _session(id, listId: list, completedAt: now),
            studyDate: DateTime.utc(2026, 11, 30),
          );
      Future<List<String>> ranked() =>
          db.quizSessionDao.watchRecentlyStudiedListIds('u').first;
      await finish('x1', 'animaux');
      await finish('x2', 'cuisine');
      expect(await ranked(), ['cuisine', 'animaux']);
      await finish('x3', 'animaux');
      expect(await ranked(), ['animaux', 'cuisine']);
    },
  );

  // V1-13: the totals and the mastered count are bounded aggregates that
  // read through indexes, not a scan of every row.
  test('the statistics aggregates read through indexes', () async {
    // A second, traced database per query; each one has its own executor.
    final previous = driftRuntimeOptions.dontWarnAboutMultipleDatabases;
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    addTearDown(
      () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = previous,
    );
    for (final (table, read) in [
      ('quiz_sessions', (AppDatabase d) => d.quizSessionDao.getTotals('u')),
      (
        'variant_progress',
        (AppDatabase d) => d.progressDao.countMasteredConcepts(userId: 'u'),
      ),
    ]) {
      final recorder = _PlanRecorder(table);
      final traced = AppDatabase.forTesting(
        NativeDatabase.memory().interceptWith(recorder),
      );
      addTearDown(traced.close);
      await read(traced);
      expect(recorder.plans, hasLength(1), reason: table);
      final plan = recorder.plans.single;
      expect(plan, contains('USING'), reason: plan);
      expect(
        plan,
        isNot(matches(RegExp(r'^SCAN ', multiLine: true))),
        reason: plan,
      );
    }
  });
}
