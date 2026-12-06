// Layer D — QuizSessionDao: a session recorded against a starter draft is
// attached to the canonical list, and history reads keep their order.
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_kr/domain/entities/app_user.dart';
import 'package:vocab_kr/presentation/providers/auth/auth_provider.dart';
import 'package:vocab_kr/presentation/providers/lists/vocabulary_provider.dart';
import 'package:vocab_kr/presentation/providers/quiz/quiz_history_provider.dart';
import 'package:vocab_kr/data/datasources/local/app_database.dart';
import 'package:vocab_kr/data/datasources/local/daos/vocabulary_list_dao.dart';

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

  // STAT-01 and STAT-02 (V1-13, fixed): the screen lists the latest 100
  // sessions, but its totals cover the whole history.
  test(
    'the statistics totals cover every session, past the 100 listed',
    () async {
      for (var i = 0; i < 101; i++) {
        await db.quizSessionDao.insertSession(
          _session('s$i', completedAt: now.add(Duration(minutes: i))),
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
          currentUserProvider.overrideWithValue(
            AppUser(id: 'u', email: '', username: 'u', createdAt: now),
          ),
        ],
      );
      addTearDown(container.dispose);
      expect(await container.read(quizHistoryProvider.future), hasLength(100));
      expect(await container.read(statsTotalsProvider.future), (
        sessions: 101,
        cards: 1010,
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
    expect(await db.quizSessionDao.watchRecentlyStudiedListIds('u').first, [
      'voyage',
      'animaux',
      'cuisine',
    ]);
    expect(
      await db.quizSessionDao.watchRecentlyStudiedListIds('v').first,
      isEmpty,
    );
  });
}
