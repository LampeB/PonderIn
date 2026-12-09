import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_kr/core/errors/failure.dart';
import 'package:vocab_kr/data/datasources/local/app_database.dart';
import 'package:vocab_kr/data/datasources/remote/vocabulary_remote_datasource.dart'
    show VocabularyNetworkBudget;
import 'package:vocab_kr/data/repositories/progress_repository_impl.dart';
import 'package:vocab_kr/data/repositories/vocabulary_repository_impl.dart';
import 'package:vocab_kr/data/sync/progress_write_gate.dart';
import 'package:vocab_kr/data/sync/push_sync.dart';
import 'package:vocab_kr/domain/entities/variant_progress.dart';
import 'package:vocab_kr/services/test_tools/reset_progress.dart';
import '../helpers/fake_remote.dart';

/// Test tools « Remettre à zéro » (docs/test-tools.md, lot 3) against a sync
/// in flight: neither a push nor a pull that started before the reset and
/// ends after it brings progress back, on the server or on this device.
const _user = 'reset-user';
const _variant = 'card-fr';

/// A tiny server: lists, concepts and progress rows, with gates that hold a
/// progress read or write in the middle of its request.
class _Server extends FakeRemote {
  final progress = <String, Map<String, dynamic>>{};

  /// The pull journal's head: moves only when the server changes.
  var revision = 1;
  Completer<void>? holdRead;
  Completer<void>? holdWrite;
  final readStarted = Completer<void>();
  final writeStarted = Completer<void>();

  @override
  Future<Result<int>> fetchPullRevision(
    String ownerId, {
    required VocabularyNetworkBudget budget,
  }) async => Success(revision);

  @override
  Future<Result<List<Map<String, dynamic>>>> fetchLists(
    String ownerId, {
    VocabularyNetworkBudget? budget,
  }) async => const Success([
    {
      'id': 'list',
      'owner_id': _user,
      'name': 'Liste',
      'description': null,
      'visibility': 'private',
      'word_count': 1,
      'share_token': null,
      'lang_a': 'fr',
      'lang_b': 'ko',
      'is_deleted': false,
      'created_at': '2026-07-01T10:00:00Z',
      'updated_at': '2026-07-01T10:00:00Z',
    },
  ]);

  @override
  Future<Result<List<Map<String, dynamic>>>> fetchConcepts(
    String listId, {
    required String ownerId,
    VocabularyNetworkBudget? budget,
  }) async => const Success([
    {
      'id': 'card',
      'list_id': 'list',
      'category': null,
      'image_url': null,
      'example_fr': null,
      'example_ko': null,
      'is_deleted': false,
      'created_at': '2026-07-01T10:00:00Z',
      'updated_at': '2026-07-01T10:00:00Z',
      'word_variants': [
        {
          'id': _variant,
          'concept_id': 'card',
          'word': 'chat',
          'lang_code': 'fr',
          'is_primary': true,
          'position': 0,
          'is_deleted': false,
          'created_at': '2026-07-01T10:00:00Z',
          'updated_at': '2026-07-01T10:00:00Z',
        },
        {
          'id': 'card-ko',
          'concept_id': 'card',
          'word': '고양이',
          'lang_code': 'ko',
          'is_primary': true,
          'position': 0,
          'is_deleted': false,
          'created_at': '2026-07-01T10:00:00Z',
          'updated_at': '2026-07-01T10:00:00Z',
        },
      ],
    },
  ]);

  @override
  Future<Result<List<Map<String, dynamic>>>> fetchProgress(
    String userId, {
    VocabularyNetworkBudget? budget,
  }) async {
    // The response is what the server held when the request was served.
    final snapshot = [...progress.values];
    if (holdRead case final hold?) {
      if (!readStarted.isCompleted) readStarted.complete();
      await hold.future;
    }
    return Success(snapshot);
  }

  @override
  Future<Result<Map<String, dynamic>>> upsertProgress(
    Map<String, dynamic> data,
  ) async {
    if (holdWrite case final hold?) {
      if (!writeStarted.isCompleted) writeStarted.complete();
      await hold.future;
    }
    progress['${data['variant_id']}|${data['direction']}'] = data;
    revision++;
    return Success(data);
  }
}

Map<String, dynamic> _remoteProgress() => {
  'id': '$_user|$_variant|fr>ko',
  'user_id': _user,
  'variant_id': _variant,
  'direction': 'fr>ko',
  'stability': 12.5,
  'difficulty': 4.2,
  'elapsed_days': 3,
  'scheduled_days': 21,
  'reps': 3,
  'lapses': 0,
  'state': 'review',
  'last_review': '2026-07-01T10:00:00Z',
  'next_review': '2026-07-22T10:00:00Z',
  'times_shown': 3,
  'times_correct': 3,
  'mastery_level': 0.8,
  'created_at': '2026-06-01T10:00:00Z',
  'updated_at': '2026-07-01T10:00:00Z',
};

void main() {
  late AppDatabase db;
  late _Server server;
  late VocabularyRepositoryImpl repo;
  late PushSync push;
  late ProgressWriteGate writes;
  late ProgressRepositoryImpl progress;
  late ResetProgress reset;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    server = _Server()..progress['$_variant|fr>ko'] = _remoteProgress();
    repo = VocabularyRepositoryImpl(
      db.vocabularyListDao,
      db.conceptDao,
      server,
      _user,
      db,
    );
    push = PushSync(
      db.vocabularyListDao,
      db.conceptDao,
      db.progressDao,
      db.reviewEventDao,
      server,
      userId: _user,
    );
    writes = ProgressWriteGate();
    progress = ProgressRepositoryImpl(
      db.progressDao,
      db.conceptDao,
      server,
      _user,
      writeGate: writes,
    );
    reset = ResetProgress(
      pauseSync: (body) => push.whilePaused(() => writes.closedDuring(body)),
      awaitPull: repo.syncFromRemote,
      deleteRemote: () async => server.progress.clear(),
      deleteLocal: () => db.progressDao.deleteAllProgress(userId: _user),
    );
    await repo.syncFromRemote();
    expect(await db.select(db.variantProgressTable).get(), hasLength(1));
  });
  tearDown(() => db.close());

  Future<void> expectNoProgressAnywhere() async {
    expect(server.progress, isEmpty);
    expect(await db.select(db.variantProgressTable).get(), isEmpty);
    // A later pull has nothing to bring back.
    await repo.syncFromRemote();
    expect(await db.select(db.variantProgressTable).get(), isEmpty);
  }

  test('a push in flight lands before the reset, not after it', () async {
    // A review answered just before: the row waits for the push.
    await (db.update(
      db.variantProgressTable,
    )..where((t) => t.variantId.equals(_variant))).write(
      const VariantProgressTableCompanion(
        reps: Value(4),
        isSynced: Value(false),
      ),
    );
    server.holdWrite = Completer<void>();
    final drain = push.pushAll();
    await server.writeStarted.future;

    final resetting = reset();
    // A drain asked for during the reset waits for it.
    final later = push.pushAll();
    await pumpEventQueue();
    expect(server.progress, isNotEmpty, reason: 'the reset waits the push');
    server.holdWrite!.complete();

    expect(await resetting, 1);
    await drain;
    await later;
    await expectNoProgressAnywhere();
  });

  test('a pull in flight does not restore what the reset erased', () async {
    // A change from another device makes the next pull read progress.
    server.revision++;
    server.holdRead = Completer<void>();
    final pulling = repo.syncFromRemote();
    await server.readStarted.future;

    // The pull already holds the server's rows when the reset runs.
    final resetting = reset();
    await pumpEventQueue();
    server.holdRead!.complete();
    expect(await resetting, 1);
    await pulling;

    server.holdRead = null;
    await expectNoProgressAnywhere();
  });

  test(
    'a row this device never had, read by a pull in flight, goes too',
    () async {
      // Another device's review: on the server, not yet on this device.
      await db.progressDao.deleteAllProgress(userId: _user);
      server.revision++;
      server.holdRead = Completer<void>();
      final pulling = repo.syncFromRemote();
      await server.readStarted.future;

      final resetting = reset();
      await pumpEventQueue();
      server.holdRead!.complete();
      // Nothing to erase locally on the first pass.
      expect(await resetting, 0);
      await pulling;

      server.holdRead = null;
      await expectNoProgressAnywhere();
    },
  );

  test('an answer given during the reset is refused, not kept', () async {
    Future<bool> answer() async => (await progress.mutateProgress(
      variantId: _variant,
      direction: QuizDirection.frToKo,
      mutate: (p) => p.copyWith(reps: p.reps + 1),
    )).isSuccess;

    var answeredDuring = true;
    final duringReset = ResetProgress(
      pauseSync: (body) => push.whilePaused(() => writes.closedDuring(body)),
      awaitPull: repo.syncFromRemote,
      deleteRemote: () async {
        server.progress.clear();
        // A voice answer lands while the reset runs.
        answeredDuring = await answer();
      },
      deleteLocal: () => db.progressDao.deleteAllProgress(userId: _user),
    );
    expect(await duringReset(), 1);
    expect(answeredDuring, isFalse);
    await push.pushAll();
    await expectNoProgressAnywhere();

    // Once it is over, answers are saved again.
    expect(await answer(), isTrue);
  });

  test('the reset waits for a progress write in flight', () async {
    final hold = Completer<void>();
    final steps = <String>[];
    final inFlight = writes.write(() async {
      await hold.future;
      steps.add('write');
    });
    final closing = writes.closedDuring(() async => steps.add('reset'));
    await pumpEventQueue();
    expect(steps, isEmpty);
    hold.complete();
    await inFlight;
    await closing;
    expect(steps, ['write', 'reset']);
    await expectLater(
      writes.write(() async {}),
      completes,
      reason: 'the gate opens again',
    );
  });
}
