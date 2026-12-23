// ignore_for_file: invalid_use_of_internal_member
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/data/datasources/remote/vocabulary_remote_datasource.dart'
    show VocabularyNetworkBudget;
import 'package:ponderin/data/models/concept_dto.dart';
import 'package:ponderin/data/models/variant_progress_dto.dart';
import 'package:ponderin/data/models/vocabulary_list_dto.dart';
import 'package:ponderin/data/models/word_variant_dto.dart';
import 'package:ponderin/data/repositories/vocabulary_repository_impl.dart';
import 'package:ponderin/data/seed/starter_seeder.dart';
import 'package:ponderin/data/sync/push_sync.dart';
import 'package:ponderin/domain/entities/app_user.dart';
import 'package:ponderin/domain/entities/subscription_type.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import '../helpers/fake_remote.dart';
import 'package:ponderin/core/errors/failure.dart';
import 'package:ponderin/core/errors/app_exception.dart';
import 'package:ponderin/domain/entities/vocabulary_list.dart';
import 'package:ponderin/domain/entities/variant_progress.dart';
import 'package:ponderin/presentation/providers/settings/default_pair_provider.dart';
import '../helpers/local_owner.dart';

class _HistoricalStarterRemote extends FakeRemote {
  bool offline = true;
  String? unavailableContents;
  final lists = <Map<String, dynamic>>[];
  final concepts = <Map<String, dynamic>>[];
  final progress = <Map<String, dynamic>>[];
  final pushedLists = <Map<String, dynamic>>[];
  final pushedProgress = <Map<String, dynamic>>[];
  final pushedEvents = <Map<String, dynamic>>[];
  Future<void> Function(Map<String, dynamic>)? onList;
  Future<void> Function(Map<String, dynamic>)? onEvent;

  @override
  Future<Result<List<Map<String, dynamic>>>> fetchLists(
    String ownerId, {
    VocabularyNetworkBudget? budget,
  }) async =>
      offline ? const Failure(NetworkException('offline')) : Success(lists);

  @override
  Future<Result<List<Map<String, dynamic>>>> fetchConcepts(
    String listId, {
    required String ownerId,
    VocabularyNetworkBudget? budget,
  }) async => listId == unavailableContents
      ? const Failure(NetworkException('contents unavailable'))
      : Success(concepts.where((row) => row['list_id'] == listId).toList());

  @override
  Future<Result<List<Map<String, dynamic>>>> fetchProgress(
    String userId, {
    VocabularyNetworkBudget? budget,
  }) async => Success(progress);

  @override
  Future<Result<Map<String, dynamic>>> upsertList(
    Map<String, dynamic> data, {
    bool insertOnly = false,
    Map<String, dynamic>? changes,
  }) async {
    await onList?.call(data);
    pushedLists.add(data);
    return Success(data);
  }

  @override
  Future<Result<Map<String, dynamic>>> upsertProgress(
    Map<String, dynamic> data,
  ) async {
    pushedProgress.add(data);
    return Success(data);
  }

  @override
  Future<Result<void>> upsertReviewEvent(Map<String, dynamic> data) async {
    pushedEvents.add(data);
    await onEvent?.call(data);
    return const Success(null);
  }
}

const _oneWordStarter = {
  'list': {
    'name': 'Greetings',
    'seedId': 'starter-greetings:fr>ko',
    'concepts': [
      {
        'seedId': 'bonjour',
        'variants': [
          {'word': 'Bonjour', 'langCode': 'fr'},
          {'word': '안녕하세요', 'langCode': 'ko'},
        ],
      },
    ],
  },
};

class _FailOnceSeedRepository extends VocabularyRepositoryImpl {
  _FailOnceSeedRepository(AppDatabase db)
    : super(db.vocabularyListDao, db.conceptDao, FakeRemote(), 'u1', db);
  bool fail = true;
  @override
  Future<Result<VocabularyList>> importFromJson(
    Map<String, dynamic> json, {
    String origin = 'user',
  }) {
    if (fail) {
      fail = false;
      return Future.value(
        const Failure(StorageException('temporary disk failure')),
      );
    }
    return super.importFromJson(json, origin: origin);
  }
}

/// Pair-aware starter seeding from the catalog (assets/seed/vocab/ — the REAL
/// assets, so this also validates the shipped content): composing fr>ko must
/// reproduce the canonical 6 lists / 111 concepts, dedup by seed_id, adopt
/// lists created by the old name-keyed pipeline, and heal installs whose
/// concepts lost every variant to the pre-v3 import bug.

AppUser _user(String id) => AppUser(
  id: id,
  email: 't@t.fr',
  username: 'thomas',
  subscriptionType: SubscriptionType.free,
  createdAt: DateTime(2026),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized(); // rootBundle for the assets

  late AppDatabase db;
  late VocabularyRepositoryImpl repo;

  ProviderContainer makeContainer({
    String userId = 'u1',
    AppDatabase? device,
    VocabularyRepositoryImpl? repository,
    bool restoreOnLogin = false,
  }) {
    final c = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(device ?? db),
        vocabularyRepositoryProvider.overrideWithValue(repository ?? repo),
        ...signedInAs(_user(userId)),
        if (!restoreOnLogin) syncOnLoginProvider.overrideWith((ref) async {}),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  Future<void> seed({String source = 'fr', String target = 'ko'}) =>
      makeContainer()
          .read(starterSeederProvider)
          .ensureSeededForPair(source, target);

  VocabularyRepositoryImpl repositoryFor(
    AppDatabase device,
    FakeRemote remote,
  ) => VocabularyRepositoryImpl(
    device.vocabularyListDao,
    device.conceptDao,
    remote,
    'u1',
    device,
  );

  PushSync pushFor(FakeRemote remote) => PushSync(
    db.vocabularyListDao,
    db.conceptDao,
    db.progressDao,
    db.reviewEventDao,
    remote,
    userId: 'u1',
  );

  Future<(String, String)> createDraftWithAnswer(
    _HistoricalStarterRemote remote, {
    bool includeListInEvent = true,
  }) async {
    final draft = (await repo.importFromJson(
      _oneWordStarter,
      origin: 'starter',
    )).valueOrNull!;
    final concept = (await db.conceptDao.getConceptsByList(draft.id)).single;
    final variants = await db.conceptDao.getVariantsByConcept(concept.id);
    final variant = variants.singleWhere((word) => word.langCode == 'fr');
    final now = DateTime.utc(2026, 11, 27);
    await db.progressDao.upsertLocal(
      VariantProgress(
        id: 'draft-progress',
        userId: 'u1',
        variantId: variant.id,
        direction: QuizDirection.frToKo,
        reps: 1,
        timesShown: 1,
        createdAt: now,
        updatedAt: now,
      ).toLocalCompanion(),
    );
    await db.reviewEventDao.insertEvent(
      ReviewEventsTableCompanion.insert(
        id: 'draft-review',
        userId: 'u1',
        variantId: variant.id,
        listId: Value(includeListInEvent ? draft.id : null),
        direction: 'fr>ko',
        mode: 'typing',
        correct: true,
        rating: 'good',
        createdAt: now,
      ),
    );
    remote.lists.add({...draft.toRemoteMap(), 'id': 'canonical-list'});
    remote.concepts.add({
      ...concept.toRemoteMap(),
      'id': 'canonical-concept',
      'list_id': 'canonical-list',
      'word_variants': [
        for (final canonical in variants)
          {
            ...canonical.toRemoteMap(),
            'id': 'canonical-${canonical.langCode}',
            'concept_id': 'canonical-concept',
          },
      ],
    });
    return (draft.id, variant.id);
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = VocabularyRepositoryImpl(
      db.vocabularyListDao,
      db.conceptDao,
      FakeRemote(),
      'u1',
      db,
    );
  });
  tearDown(() => db.close());

  test('an incomplete pull defers topping up a restored starter, then '
      'seeding resumes after its tombstones arrive', () async {
    const listId = '41414141-4141-4141-8141-414141414141';
    final remote = _HistoricalStarterRemote()
      ..offline = false
      ..unavailableContents = listId
      ..lists.add({
        'id': listId,
        'owner_id': 'u1',
        'name': 'Historical',
        'origin': 'starter',
        'seed_id': 'starter-greetings:fr>ko',
        'created_at': '2026-11-27T00:00:00Z',
        'updated_at': '2026-11-27T00:00:00Z',
      })
      ..concepts.add({
        'id': 'legacy-deleted-bonjour',
        'list_id': listId,
        'seed_id': 'bonjour',
        'is_deleted': true,
        'created_at': '2026-11-27T00:00:00Z',
        'updated_at': '2026-11-27T00:00:00Z',
      });
    repo = repositoryFor(db, remote);
    final container = makeContainer(restoreOnLogin: true);
    container.listen(seedStarterListsProvider, (_, _) {});
    await container.read(seedStarterListsProvider.future);
    expect(await db.vocabularyListDao.isStarterContentsPending(listId), isTrue);
    expect(await db.conceptDao.getConceptsByList(listId), isEmpty);
    final all = await repo.watchMyLists().first;
    expect(all, hasLength(6));
    final offline = all.firstWhere((list) => list.id != listId);
    expect(await db.vocabularyListDao.isStarterDraftHeld(offline.id), isTrue);
    final prefs = await SharedPreferences.getInstance();
    final flag = StarterSeeder.flagKeyFor('u1', 'fr', 'ko');
    expect(prefs.getBool(flag), isNot(true));

    remote.unavailableContents = null;
    container.invalidate(syncOnLoginProvider);
    await container.read(syncOnLoginProvider.future);
    await container.read(seedStarterListsProvider.future);
    expect(
      await db.vocabularyListDao.isStarterContentsPending(listId),
      isFalse,
    );
    final words = await db.conceptDao.getConceptsByList(
      listId,
      includeDeleted: true,
    );
    final deleted = words.singleWhere((word) => word.seedId == 'bonjour');
    expect(deleted.id, 'legacy-deleted-bonjour');
    expect(deleted.isDeleted, isTrue);
    expect(words, hasLength(18));
    expect(prefs.getBool(flag), isTrue);
  });

  test('fresh devices preserve starter tombstones and complete missing '
      'catalogue rows with the original import IDs', () async {
    await seed();
    final original = (await repo.watchMyLists().first).singleWhere(
      (list) => list.seedId == 'starter-greetings:fr>ko',
    );
    final originalConcepts = await db.conceptDao.getConceptsByList(original.id);
    final originalVariants = <String, List<WordVariantsTableData>>{
      for (final concept in originalConcepts)
        concept.id: await db.conceptDao.getVariantsByConcept(concept.id),
    };
    const deletedConcept = 'bonjour';
    const deletedKoreanVariants = 'merci';
    const missingConcept = 'oui';
    const missingKoreanVariants = 'non';
    final remote = _HistoricalStarterRemote()
      ..offline = false
      ..lists.add(original.toRemoteMap());
    for (final concept in originalConcepts) {
      if (concept.seedId == missingConcept) continue;
      remote.concepts.add({
        ...concept.toRemoteMap(),
        if (concept.seedId == deletedConcept) ...{
          'id': 'legacy-deleted-concept',
          'is_deleted': true,
        },
        'word_variants': [
          if (concept.seedId != deletedConcept)
            for (final variant in originalVariants[concept.id]!)
              if (concept.seedId != missingKoreanVariants ||
                  variant.langCode != 'ko')
                {
                  ...variant.toRemoteMap(),
                  if (concept.seedId == deletedKoreanVariants &&
                      variant.langCode == 'ko') ...{
                    'id': 'legacy-deleted-${variant.id}',
                    'is_deleted': true,
                  },
                },
        ],
      });
    }
    SharedPreferences.setMockInitialValues({});
    final devices = [
      AppDatabase.forTesting(NativeDatabase.memory()),
      AppDatabase.forTesting(NativeDatabase.memory()),
    ];
    final seeders = <StarterSeeder>[];
    for (final device in devices) {
      addTearDown(device.close);
      final restored = repositoryFor(device, remote);
      await restored.syncFromRemote();
      seeders.add(
        makeContainer(
          device: device,
          repository: restored,
        ).read(starterSeederProvider),
      );
    }
    await Future.wait([
      for (final seeder in seeders) seeder.ensureSeededForPair('fr', 'ko'),
    ]);

    for (final device in devices) {
      final all = await device.conceptDao.getConceptsByList(
        original.id,
        includeDeleted: true,
      );
      final restoredDeleted = all.singleWhere(
        (c) => c.seedId == deletedConcept,
      );
      expect(restoredDeleted.id, 'legacy-deleted-concept');
      expect(restoredDeleted.isDeleted, isTrue);
      expect(restoredDeleted.isSynced, isTrue);
      expect(all, hasLength(originalConcepts.length));
      expect(
        (await device.vocabularyListDao.getById(original.id))?.wordCount,
        originalConcepts.length - 1,
      );
      for (final seedId in [missingConcept, missingKoreanVariants]) {
        final expected = originalConcepts.singleWhere(
          (concept) => concept.seedId == seedId,
        );
        final restored = all.singleWhere((concept) => concept.seedId == seedId);
        expect(restored.id, expected.id);
        final variants = await device.conceptDao.getVariantsByConcept(
          restored.id,
        );
        expect(
          variants.map((variant) => variant.id),
          unorderedEquals(
            originalVariants[expected.id]!.map((variant) => variant.id),
          ),
        );
      }
      final preserved = all.singleWhere(
        (c) => c.seedId == deletedKoreanVariants,
      );
      final variants = await device.conceptDao.getVariantsByConcept(
        preserved.id,
        includeDeleted: true,
      );
      final korean = variants.where((variant) => variant.langCode == 'ko');
      expect(korean, isNotEmpty);
      expect(
        korean.every((variant) => variant.isDeleted && variant.isSynced),
        isTrue,
      );
      expect(
        korean.map((variant) => variant.id),
        unorderedEquals(
          originalVariants[preserved.id]!
              .where((variant) => variant.langCode == 'ko')
              .map((variant) => 'legacy-deleted-${variant.id}'),
        ),
      );
    }
  });

  test('a fresh SQLite cache preserves legacy catalogue purges from PostgreSQL '
      'when it seeds the active pair', () async {
    final fixture =
        jsonDecode(
              await File(
                'test/fixtures/starter_catalog_purge.json',
              ).readAsString(),
            )
            as Map<String, dynamic>;
    final owner = fixture['ownerId'] as String;
    final remote = _HistoricalStarterRemote()
      ..offline = false
      ..lists.addAll((fixture['lists'] as List).cast<Map<String, dynamic>>())
      ..concepts.addAll(
        (fixture['concepts'] as List).cast<Map<String, dynamic>>(),
      );
    final repo = VocabularyRepositoryImpl(
      db.vocabularyListDao,
      db.conceptDao,
      remote,
      owner,
      db,
    );
    await repo.syncFromRemote();
    final seeder = makeContainer(
      userId: owner,
      repository: repo,
    ).read(starterSeederProvider);
    await seeder.ensureSeededForPair('fr', 'ko');

    const numbers = '82600000-0000-4000-8000-000000000020';
    const greetings = '82600000-0000-4000-8000-000000000010';
    const bonjour = '82600000-0000-4000-8000-000000000011';
    const merci = '82600000-0000-4000-8000-000000000012';
    const korean = '82600000-0000-4000-8000-000000000013';
    final starters = await db.vocabularyListDao.getStarterLists(owner);
    final retained = starters.singleWhere(
      (list) => list.seedId == 'starter-numbers-time:fr>ko',
    );
    expect(retained.id, numbers);
    expect(retained.isDeleted, isTrue);
    expect(retained.isSynced, isTrue);
    expect(
      (await repo.watchMyLists().first).map((list) => list.id),
      isNot(contains(numbers)),
    );

    final allConcepts = await db.conceptDao.getConceptsByList(
      greetings,
      includeDeleted: true,
    );
    final retainedConcept = allConcepts.singleWhere(
      (c) => c.seedId == 'bonjour',
    );
    expect(retainedConcept.id, bonjour);
    expect(retainedConcept.isDeleted, isTrue);
    expect(retainedConcept.isSynced, isTrue);
    final variants = await db.conceptDao.getVariantsByConcept(
      merci,
      includeDeleted: true,
    );
    final retainedWord = variants.singleWhere((v) => v.langCode == 'ko');
    expect(retainedWord.id, korean);
    expect(retainedWord.isDeleted, isTrue);
    expect(retainedWord.isSynced, isTrue);
    expect(
      variants.where((v) => !v.isDeleted).map((v) => v.langCode),
      isNotEmpty,
    );
    expect(
      variants.where((v) => !v.isDeleted).every((v) => v.langCode == 'fr'),
      isTrue,
    );
  });

  test('starter completion preserves physically purged deterministic IDs '
      'without their original content', () async {
    await seed();
    final original = await repo.watchMyLists().first;
    final active = original.singleWhere(
      (list) => list.seedId == 'starter-greetings:fr>ko',
    );
    final purged = original.firstWhere((list) => list.id != active.id);
    final words = await db.conceptDao.getConceptsByList(active.id);
    final deletedConcept = words.singleWhere((c) => c.seedId == 'bonjour');
    final editedConcept = words.singleWhere((c) => c.seedId == 'merci');
    final variants = await db.conceptDao.getVariantsByConcept(editedConcept.id);
    final deletedWords = variants.where((v) => v.langCode == 'ko').toList();
    expect(deletedWords, isNotEmpty);
    const tombstone = {
      'is_deleted': true,
      'created_at': '1970-01-01T00:00:00Z',
      'updated_at': '1970-01-01T00:00:00Z',
    };
    final remote = _HistoricalStarterRemote()
      ..offline = false
      ..lists.addAll([
        active.toRemoteMap(),
        {...tombstone, 'id': purged.id, 'owner_id': 'u1', 'name': ''},
      ])
      ..concepts.addAll([
        {...tombstone, 'id': deletedConcept.id, 'list_id': active.id},
        {
          ...editedConcept.toRemoteMap(),
          'word_variants': [
            for (final variant in deletedWords)
              {...tombstone, 'id': variant.id, 'concept_id': editedConcept.id},
          ],
        },
      ]);
    SharedPreferences.setMockInitialValues({});
    final device = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(device.close);
    final restored = repositoryFor(device, remote);
    await restored.syncFromRemote();
    final seeder = makeContainer(
      repository: restored,
      device: device,
    ).read(starterSeederProvider);
    await seeder.ensureSeededForPair('fr', 'ko');

    expect(
      (await device.vocabularyListDao.getById(purged.id))?.isDeleted,
      isTrue,
    );
    expect(
      (await device.conceptDao.getById(deletedConcept.id))?.isDeleted,
      isTrue,
    );
    for (final word in deletedWords) {
      final row = await device.conceptDao.getVariantById(word.id);
      expect(row?.isDeleted, isTrue);
      expect(row?.isSynced, isTrue);
    }
    expect(
      (await device.conceptDao.getVariantsByConcept(
        editedConcept.id,
      )).map((word) => word.id),
      unorderedEquals(
        variants.where((v) => v.langCode == 'fr').map((v) => v.id),
      ),
    );
    expect(
      (await device.vocabularyListDao.getById(active.id))?.wordCount,
      words.length - 1,
    );
  });

  for (final includeListInEvent in [true, false]) {
    test('a draft created during another list upload keeps its reviews local '
        '(event has list ID: $includeListInEvent)', () async {
      final remote = _HistoricalStarterRemote();
      repo = repositoryFor(db, remote);
      final personal = (await repo.createList(name: 'Personal')).valueOrNull!;
      final uploadStarted = Completer<void>();
      final uploadResponse = Completer<void>();
      remote.onList = (payload) async {
        if (payload['id'] != personal.id) return;
        uploadStarted.complete();
        await uploadResponse.future;
      };
      final push = pushFor(remote);
      final sending = push.pushAll();
      await uploadStarted.future;

      final (draftId, variantId) = await createDraftWithAnswer(
        remote,
        includeListInEvent: includeListInEvent,
      );
      expect(await db.vocabularyListDao.isStarterDraftHeld(draftId), isTrue);
      uploadResponse.complete();
      expect(await sending, 1);
      expect(remote.pushedProgress, isEmpty);
      expect(remote.pushedEvents, isEmpty);
      final unsent = (await db.reviewEventDao.getUnsynced(userId: 'u1')).single;
      expect(unsent.variantId, variantId);

      remote.offline = false;
      await repo.syncFromRemote();
      await push.pushAll();
      expect(remote.pushedProgress.single['variant_id'], 'canonical-fr');
      final event = remote.pushedEvents.single;
      expect(event['variant_id'], 'canonical-fr');
      expect(event['list_id'], includeListInEvent ? 'canonical-list' : null);
      expect(event['id'], unsent.id);
      expect(await db.reviewEventDao.getUnsynced(userId: 'u1'), isEmpty);
    });
  }

  test('starter adoption requeues a previously accepted event and rejects an '
      'in-flight acknowledgement of its old IDs', () async {
    final remote = _HistoricalStarterRemote()..offline = false;
    repo = repositoryFor(db, remote);
    final (draftId, variantId) = await createDraftWithAnswer(remote);
    final draftEvent = (await db.reviewEventDao.getByUser('u1')).single;
    await db.reviewEventDao.insertEvent(
      draftEvent
          .copyWith(id: 'accepted-review', isSynced: true)
          .toCompanion(false),
    );
    // Reproduce a legacy copy that was already released from the hold and
    // whose metadata snapshots are still available for reconciliation.
    await db.vocabularyListDao.releaseStarterDraft(draftId);
    await db
        .update(db.vocabularyListsTable)
        .write(const VocabularyListsTableCompanion(isSynced: Value(true)));
    await db
        .update(db.conceptsTable)
        .write(const ConceptsTableCompanion(isSynced: Value(true)));
    await db
        .update(db.wordVariantsTable)
        .write(const WordVariantsTableCompanion(isSynced: Value(true)));
    final firstEvent = Completer<void>();
    final eventResponse = Completer<void>();
    remote.onEvent = (event) async {
      if (event['variant_id'] != variantId) return;
      firstEvent.complete();
      await eventResponse.future;
    };

    final push = pushFor(remote);
    final pushing = push.pushAll();
    await firstEvent.future;
    // Old unconfirmed metadata was still a draft when the previous build
    // released its review. The in-flight event keeps the CAS race open.
    await db
        .update(db.conceptsTable)
        .write(const ConceptsTableCompanion(isSynced: Value(false)));
    await db
        .update(db.wordVariantsTable)
        .write(const WordVariantsTableCompanion(isSynced: Value(false)));
    expect((await repo.renameList(draftId, 'Offline title')).isSuccess, isTrue);
    await repo.syncFromRemote();
    final requeued = await db.reviewEventDao.getUnsynced(userId: 'u1');
    expect(
      requeued.map((event) => event.id),
      unorderedEquals(['draft-review', 'accepted-review']),
    );
    expect(
      requeued.every(
        (event) =>
            event.variantId == 'canonical-fr' &&
            event.listId == 'canonical-list',
      ),
      isTrue,
    );
    eventResponse.complete();
    await pushing;

    expect(remote.pushedEvents.first['variant_id'], variantId);
    final corrected = remote.pushedEvents.skip(1).toList();
    expect(
      corrected.map((event) => event['id']),
      unorderedEquals(['draft-review', 'accepted-review']),
    );
    expect(
      corrected.every(
        (event) =>
            event['variant_id'] == 'canonical-fr' &&
            event['list_id'] == 'canonical-list',
      ),
      isTrue,
    );
    expect(await db.reviewEventDao.getUnsynced(userId: 'u1'), isEmpty);
  });

  for (final conflictingHistory in [false, true]) {
    test(
      'offline seed finds the historical server identity${conflictingHistory ? ' and preserves conflicting histories' : ''}',
      () async {
        final remote = _HistoricalStarterRemote();
        repo = VocabularyRepositoryImpl(
          db.vocabularyListDao,
          db.conceptDao,
          remote,
          'u1',
          db,
        );
        final push = PushSync(
          db.vocabularyListDao,
          db.conceptDao,
          db.progressDao,
          db.reviewEventDao,
          remote,
          userId: 'u1',
        );
        await expectLater(
          repo.syncFromRemote(),
          throwsA(isA<NetworkException>()),
        );
        await seed();
        final draft = (await repo.watchMyLists().first).firstWhere(
          (row) => row.seedId == 'starter-greetings:fr>ko',
        );
        final concept = (await db.conceptDao.getConceptsByList(draft.id)).first;
        final words = await db.conceptDao.getVariantsByConcept(concept.id);
        final fr = words.firstWhere((word) => word.langCode == 'fr');
        final ko = words.firstWhere((word) => word.langCode == 'ko');
        final now = DateTime.utc(2026, 11, 27);
        final localProgress = VariantProgress(
          id: 'draft-progress',
          userId: 'u1',
          variantId: fr.id,
          direction: QuizDirection.frToKo,
          reps: 2,
          timesShown: 2,
          createdAt: now,
          updatedAt: now,
        );
        await db.progressDao.upsertLocal(localProgress.toLocalCompanion());
        await db.reviewEventDao.insertEvent(
          ReviewEventsTableCompanion.insert(
            id: 'draft-review-event',
            userId: 'u1',
            variantId: fr.id,
            listId: Value(draft.id),
            direction: 'fr>ko',
            mode: 'typing',
            correct: true,
            rating: 'good',
            createdAt: now,
          ),
        );

        // The write endpoint can be available while the restore endpoint fails.
        // An unresolved starter never leaks into that drain, including its FK rows.
        final personal = (await repo.createList(name: 'Personal')).valueOrNull!;
        expect(await push.pushAll(), 1);
        expect(remote.pushedLists.map((row) => row['id']), [personal.id]);
        expect(remote.pushedProgress, isEmpty);
        expect(remote.pushedEvents, isEmpty);

        const oldList = 'legacy-random-list';
        const oldConcept = 'legacy-random-concept';
        const oldFr = 'legacy-random-fr';
        const oldKo = 'legacy-random-ko';
        remote.lists.add({
          ...draft.toRemoteMap(),
          'id': oldList,
          'name': 'Edited on first device',
        });
        remote.concepts.add({
          ...concept.toRemoteMap(),
          'id': oldConcept,
          'list_id': oldList,
          'notes': 'Existing note',
          'word_variants': [
            {
              ...fr.toRemoteMap(),
              'id': oldFr,
              'concept_id': oldConcept,
              'word': 'Edited existing word',
            },
            {...ko.toRemoteMap(), 'id': oldKo, 'concept_id': oldConcept},
          ],
        });
        final oldProgress = localProgress.copyWith(
          id: 'server-progress',
          variantId: conflictingHistory ? oldFr : oldKo,
          direction: conflictingHistory
              ? QuizDirection.frToKo
              : QuizDirection.koToFr,
          reps: 12,
          timesShown: 12,
        );
        remote.progress.add(oldProgress.toRemoteMap());
        remote.offline = false;

        await repo.syncFromRemote();
        final copies = (await repo.watchMyLists().first)
            .where((row) => row.seedId == draft.seedId)
            .toList();
        expect(
          copies.where((row) => row.id == oldList).single.name,
          'Edited on first device',
        );
        expect(
          (await db.conceptDao.getVariantById(oldFr))!.word,
          'Edited existing word',
        );
        expect((await db.progressDao.getById(oldProgress.id))!.reps, 12);
        final saved = (await db.progressDao.getById(localProgress.id))!;
        if (conflictingHistory) {
          expect(
            copies.map((row) => row.id),
            unorderedEquals([draft.id, oldList]),
          );
          expect(saved.variantId, fr.id);
          expect(
            await db.vocabularyListDao.isStarterDraftHeld(draft.id),
            isTrue,
          );
        } else {
          expect(copies.single.id, oldList);
          expect(saved.variantId, oldFr);
          expect(
            (await db.reviewEventDao.getByUser('u1')).single.variantId,
            oldFr,
          );
        }
        await push.pushAll();
        expect(
          remote.pushedLists.where((row) => row['seed_id'] == draft.seedId),
          isEmpty,
        );
        expect(
          remote.pushedProgress.any((row) => row['variant_id'] == fr.id),
          isFalse,
        );
        expect(
          remote.pushedEvents.any((row) => row['variant_id'] == fr.id),
          isFalse,
        );
      },
    );
  }

  // WORD-08: the draft's own word edit is what counts, even when the server
  // copy already has the same new text or the learner undid the edit.
  for (final (label, serverWord, finalWord) in [
    ('', null, 'Rewritten offline'),
    (
      ' even when the server copy has the same new text',
      'Rewritten offline',
      'Rewritten offline',
    ),
    (' even when the edit was undone then the language changed', null, null),
  ]) {
    test('a starter word rewritten offline does not inherit the server '
        'progress of its old form (WORD-08)$label', () async {
      final remote = _HistoricalStarterRemote();
      repo = VocabularyRepositoryImpl(
        db.vocabularyListDao,
        db.conceptDao,
        remote,
        'u1',
        db,
      );
      await expectLater(
        repo.syncFromRemote(),
        throwsA(isA<NetworkException>()),
      );
      await seed();
      final draft = (await repo.watchMyLists().first).firstWhere(
        (row) => row.seedId == 'starter-greetings:fr>ko',
      );
      final concept = (await db.conceptDao.getConceptsByList(draft.id)).first;
      final words = await db.conceptDao.getVariantsByConcept(concept.id);
      final fr = words.firstWhere((word) => word.langCode == 'fr');
      final ko = words.firstWhere((word) => word.langCode == 'ko');
      expect(
        (await repo.updateVariantWord(fr.id, 'Rewritten offline')).isSuccess,
        isTrue,
      );
      if (finalWord == null) {
        expect(
          (await repo.updateVariantWord(fr.id, fr.word)).isSuccess,
          isTrue,
        );
        // A language change after the undo leaves no other trace of the
        // rewrite: the recorded edit still counts.
        for (final lang in ['en', 'fr']) {
          final current = (await db.conceptDao.getVariantById(fr.id))!;
          expect(
            (await repo.updateVariant(
              current.toDomain().copyWith(langCode: lang),
            )).isSuccess,
            isTrue,
          );
        }
      }
      final now = DateTime.utc(2026, 11, 27);
      final newForm = VariantProgress(
        id: 'new-form-progress',
        userId: 'u1',
        variantId: fr.id,
        direction: QuizDirection.frToKo,
        reps: 2,
        timesShown: 2,
        createdAt: now,
        updatedAt: now,
      );
      await db.progressDao.upsertLocal(newForm.toLocalCompanion());

      const oldList = 'legacy-random-list';
      const oldConcept = 'legacy-random-concept';
      const oldFr = 'legacy-random-fr';
      const oldKo = 'legacy-random-ko';
      remote.lists.add({...draft.toRemoteMap(), 'id': oldList});
      remote.concepts.add({
        ...concept.toRemoteMap(),
        'id': oldConcept,
        'list_id': oldList,
        'word_variants': [
          {
            ...fr.toRemoteMap(),
            'id': oldFr,
            'concept_id': oldConcept,
            'word': serverWord ?? fr.word,
          },
          {...ko.toRemoteMap(), 'id': oldKo, 'concept_id': oldConcept},
        ],
      });
      final oldForm = newForm.copyWith(
        id: 'old-form-progress',
        variantId: oldKo,
        direction: QuizDirection.koToFr,
        reps: 12,
        timesShown: 12,
      );
      remote.progress.add(oldForm.toRemoteMap());
      remote.offline = false;

      await repo.syncFromRemote();
      final copies = (await repo.watchMyLists().first)
          .where((row) => row.seedId == draft.seedId)
          .toList();
      expect(copies.single.id, oldList);
      expect(
        (await db.conceptDao.getVariantById(oldFr))!.word,
        finalWord ?? fr.word,
      );
      expect(await db.progressDao.getById(oldForm.id), isNull);
      expect((await db.progressDao.getById(newForm.id))!.variantId, oldFr);
    });
  }

  test('a starter word rewritten offline then studied joins its server copy '
      'that studied the old form on the same card (WORD-08)', () async {
    final remote = _HistoricalStarterRemote();
    repo = VocabularyRepositoryImpl(
      db.vocabularyListDao,
      db.conceptDao,
      remote,
      'u1',
      db,
    );
    await expectLater(repo.syncFromRemote(), throwsA(isA<NetworkException>()));
    await seed();
    final draft = (await repo.watchMyLists().first).firstWhere(
      (row) => row.seedId == 'starter-greetings:fr>ko',
    );
    final concept = (await db.conceptDao.getConceptsByList(draft.id)).first;
    final words = await db.conceptDao.getVariantsByConcept(concept.id);
    final fr = words.firstWhere((word) => word.langCode == 'fr');
    final ko = words.firstWhere((word) => word.langCode == 'ko');
    expect(
      (await repo.updateVariantWord(fr.id, 'Rewritten offline')).isSuccess,
      isTrue,
    );
    final now = DateTime.utc(2026, 11, 27);
    final newForm = VariantProgress(
      id: 'new-form-progress',
      userId: 'u1',
      variantId: fr.id,
      direction: QuizDirection.frToKo,
      reps: 2,
      timesShown: 2,
      createdAt: now,
      updatedAt: now,
    );
    await db.progressDao.upsertLocal(newForm.toLocalCompanion());

    const oldList = 'legacy-random-list';
    const oldConcept = 'legacy-random-concept';
    const oldFr = 'legacy-random-fr';
    const oldKo = 'legacy-random-ko';
    remote.lists.add({...draft.toRemoteMap(), 'id': oldList});
    remote.concepts.add({
      ...concept.toRemoteMap(),
      'id': oldConcept,
      'list_id': oldList,
      'word_variants': [
        {
          ...fr.toRemoteMap(),
          'id': oldFr,
          'concept_id': oldConcept,
          'word': fr.word,
        },
        {...ko.toRemoteMap(), 'id': oldKo, 'concept_id': oldConcept},
      ],
    });
    final oldForm = newForm.copyWith(
      id: 'old-form-progress',
      variantId: oldFr,
      direction: QuizDirection.frToKo,
      reps: 12,
      timesShown: 12,
    );
    remote.progress.add(oldForm.toRemoteMap());
    remote.offline = false;

    await repo.syncFromRemote();
    final copies = (await repo.watchMyLists().first)
        .where((row) => row.seedId == draft.seedId)
        .toList();
    expect(copies.single.id, oldList);
    expect(
      (await db.conceptDao.getVariantById(oldFr))!.word,
      'Rewritten offline',
    );
    expect(await db.progressDao.getById(oldForm.id), isNull);
    expect((await db.progressDao.getById(newForm.id))!.variantId, oldFr);
  });

  test('a starter word rewritten offline that matches no server variant '
      'still resets its server pair (WORD-08)', () async {
    final remote = _HistoricalStarterRemote();
    repo = VocabularyRepositoryImpl(
      db.vocabularyListDao,
      db.conceptDao,
      remote,
      'u1',
      db,
    );
    await expectLater(repo.syncFromRemote(), throwsA(isA<NetworkException>()));
    await seed();
    final draft = (await repo.watchMyLists().first).firstWhere(
      (row) => row.seedId == 'starter-greetings:fr>ko',
    );
    final concept = (await db.conceptDao.getConceptsByList(draft.id)).first;
    final words = await db.conceptDao.getVariantsByConcept(concept.id);
    final fr = words.firstWhere((word) => word.langCode == 'fr');
    final ko = words.firstWhere((word) => word.langCode == 'ko');
    expect(
      (await repo.updateVariantWord(fr.id, 'Rewritten offline')).isSuccess,
      isTrue,
    );
    final now = DateTime.utc(2026, 11, 27);
    final newForm = VariantProgress(
      id: 'new-form-progress',
      userId: 'u1',
      variantId: fr.id,
      direction: QuizDirection.frToKo,
      reps: 2,
      timesShown: 2,
      createdAt: now,
      updatedAt: now,
    );
    await db.progressDao.upsertLocal(newForm.toLocalCompanion());

    const oldList = 'legacy-random-list';
    const oldConcept = 'legacy-random-concept';
    const oldFr = 'legacy-random-fr';
    const oldKo = 'legacy-random-ko';
    remote.lists.add({...draft.toRemoteMap(), 'id': oldList});
    remote.concepts.add({
      ...concept.toRemoteMap(),
      'id': oldConcept,
      'list_id': oldList,
      'word_variants': [
        {
          ...fr.toRemoteMap(),
          'id': oldFr,
          'concept_id': oldConcept,
          'word': fr.word,
          // Another slot: the draft variant matches no server variant.
          'position': fr.position + 1,
        },
        {...ko.toRemoteMap(), 'id': oldKo, 'concept_id': oldConcept},
      ],
    });
    final oldForm = newForm.copyWith(
      id: 'old-form-progress',
      variantId: oldKo,
      direction: QuizDirection.koToFr,
      reps: 12,
      timesShown: 12,
    );
    remote.progress.add(oldForm.toRemoteMap());
    remote.offline = false;

    await repo.syncFromRemote();
    final copies = (await repo.watchMyLists().first)
        .where((row) => row.seedId == draft.seedId)
        .toList();
    expect(copies.single.id, oldList);
    expect((await db.conceptDao.getVariantById(fr.id))!.conceptId, oldConcept);
    expect(await db.progressDao.getById(oldForm.id), isNull);
    expect((await db.progressDao.getById(newForm.id))!.variantId, fr.id);
  });

  test('a starter word whose language was changed then restored offline '
      'keeps the server progress (WORD-08)', () async {
    final remote = _HistoricalStarterRemote();
    repo = VocabularyRepositoryImpl(
      db.vocabularyListDao,
      db.conceptDao,
      remote,
      'u1',
      db,
    );
    await expectLater(repo.syncFromRemote(), throwsA(isA<NetworkException>()));
    await seed();
    final draft = (await repo.watchMyLists().first).firstWhere(
      (row) => row.seedId == 'starter-greetings:fr>ko',
    );
    final concept = (await db.conceptDao.getConceptsByList(draft.id)).first;
    final words = await db.conceptDao.getVariantsByConcept(concept.id);
    final fr = words.firstWhere((word) => word.langCode == 'fr');
    final ko = words.firstWhere((word) => word.langCode == 'ko');
    for (final lang in ['en', 'fr']) {
      expect(
        (await repo.updateVariant(
          fr.toDomain().copyWith(langCode: lang),
        )).isSuccess,
        isTrue,
      );
    }
    final now = DateTime.utc(2026, 11, 27);
    final newForm = VariantProgress(
      id: 'new-form-progress',
      userId: 'u1',
      variantId: fr.id,
      direction: QuizDirection.frToKo,
      reps: 2,
      timesShown: 2,
      createdAt: now,
      updatedAt: now,
    );
    await db.progressDao.upsertLocal(newForm.toLocalCompanion());

    const oldList = 'legacy-random-list';
    const oldConcept = 'legacy-random-concept';
    const oldFr = 'legacy-random-fr';
    const oldKo = 'legacy-random-ko';
    remote.lists.add({...draft.toRemoteMap(), 'id': oldList});
    remote.concepts.add({
      ...concept.toRemoteMap(),
      'id': oldConcept,
      'list_id': oldList,
      'word_variants': [
        {
          ...fr.toRemoteMap(),
          'id': oldFr,
          'concept_id': oldConcept,
          'word': fr.word,
        },
        {...ko.toRemoteMap(), 'id': oldKo, 'concept_id': oldConcept},
      ],
    });
    final oldForm = newForm.copyWith(
      id: 'old-form-progress',
      variantId: oldKo,
      direction: QuizDirection.koToFr,
      reps: 12,
      timesShown: 12,
    );
    remote.progress.add(oldForm.toRemoteMap());
    remote.offline = false;

    await repo.syncFromRemote();
    final copies = (await repo.watchMyLists().first)
        .where((row) => row.seedId == draft.seedId)
        .toList();
    expect(copies.single.id, oldList);
    expect((await db.conceptDao.getVariantById(oldFr))!.word, fr.word);
    expect((await db.progressDao.getById(oldForm.id))?.reps, 12);
    expect((await db.progressDao.getById(newForm.id))!.variantId, oldFr);
  });

  test('a held starter keeps divergent local FSRS off the shared ID', () async {
    final remote = _HistoricalStarterRemote()..offline = false;
    final otherDevice = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(otherDevice.close);
    VocabularyRepositoryImpl repository(AppDatabase device) =>
        VocabularyRepositoryImpl(
          device.vocabularyListDao,
          device.conceptDao,
          remote,
          'u1',
          device,
        );
    final otherRepo = repository(otherDevice);
    repo = repository(db);
    const starter = {
      'list': {
        'name': 'Greetings',
        'seedId': 'starter-greetings:fr>ko',
        'concepts': [
          {
            'seedId': 'hello',
            'variants': [
              {'word': 'Bonjour', 'langCode': 'fr'},
              {'word': '안녕하세요', 'langCode': 'ko'},
            ],
          },
        ],
      },
    };
    await otherRepo.syncFromRemote();
    final established = (await otherRepo.importFromJson(
      starter,
      origin: 'starter',
    )).valueOrNull!;
    final establishedConcept = (await otherDevice.conceptDao.getConceptsByList(
      established.id,
    )).single;
    final variants = await otherDevice.conceptDao.getVariantsByConcept(
      establishedConcept.id,
    );
    final variant = variants.singleWhere((word) => word.langCode == 'fr');
    final now = DateTime.utc(2026, 11, 27);
    final serverProgress = VariantProgress(
      id: 'same-progress-id',
      userId: 'u1',
      variantId: variant.id,
      direction: QuizDirection.frToKo,
      reps: 12,
      timesShown: 12,
      timesCorrect: 10,
      createdAt: now,
      updatedAt: now,
    );
    await otherDevice.progressDao.upsertLocal(
      serverProgress.toLocalCompanion(),
    );
    remote.lists.add(established.toRemoteMap());
    remote.concepts.add({
      ...establishedConcept.toRemoteMap(),
      'word_variants': variants.map((word) => word.toRemoteMap()).toList(),
    });
    remote.progress.add(serverProgress.toRemoteMap());

    remote.offline = true;
    await expectLater(repo.syncFromRemote(), throwsA(isA<NetworkException>()));
    final draft = (await repo.importFromJson(
      starter,
      origin: 'starter',
    )).valueOrNull!;
    final localConcept = (await db.conceptDao.getConceptsByList(
      draft.id,
    )).single;
    final localVariant = (await db.conceptDao.getVariantsByConcept(
      localConcept.id,
    )).singleWhere((word) => word.langCode == 'fr');
    expect(draft.id, established.id);
    expect(localConcept.id, establishedConcept.id);
    expect(localVariant.id, variant.id);
    final localProgress = serverProgress.copyWith(
      reps: 2,
      timesShown: 2,
      timesCorrect: 1,
    );
    await db.progressDao.upsertLocal(localProgress.toLocalCompanion());
    remote.offline = false;

    await repo.syncFromRemote();
    expect(await db.vocabularyListDao.isStarterDraftHeld(draft.id), isTrue);
    final localRow = (await db.progressDao.getById(localProgress.id))!;
    expect(localRow.reps, 2);
    expect(localRow.isSynced, isFalse);
    final push = PushSync(
      db.vocabularyListDao,
      db.conceptDao,
      db.progressDao,
      db.reviewEventDao,
      remote,
      userId: 'u1',
    );
    expect(await push.pushAll(), 0);
    expect(remote.pushedProgress, isEmpty);
    expect(remote.progress.single['reps'], 12);
    expect(
      (await otherDevice.progressDao.getById(serverProgress.id))?.reps,
      12,
    );
  });

  test(
    'an acknowledged starter stays established after offline edits and a later review',
    () async {
      final remote = _HistoricalStarterRemote()..offline = false;
      repo = repositoryFor(db, remote);
      await repo.syncFromRemote();
      final list = (await repo.importFromJson(
        _oneWordStarter,
        origin: 'starter',
      )).valueOrNull!;
      final concept = (await repo.watchConcepts(list.id).first).single;
      final variants = await db.conceptDao.getVariantsByConcept(concept.id);
      final variant = variants.singleWhere((row) => row.langCode == 'fr');
      final now = DateTime.utc(2026, 11, 27);
      final first = VariantProgress(
        id: 'established-progress',
        userId: 'u1',
        variantId: variant.id,
        direction: QuizDirection.frToKo,
        reps: 1,
        timesShown: 1,
        createdAt: now,
        updatedAt: now,
      );
      await db.progressDao.upsertLocal(first.toLocalCompanion());
      await pushFor(remote).pushAll();
      expect(await db.vocabularyListDao.isStarterEstablished(list.id), isTrue);
      remote.lists.add(remote.pushedLists.single);
      remote.concepts.add({
        ...(await db.conceptDao.getById(concept.id))!.toRemoteMap(),
        'word_variants': variants.map((row) => row.toRemoteMap()).toList(),
      });
      remote.progress.add(remote.pushedProgress.single);

      remote.offline = true;
      await repo.renameList(list.id, 'Renamed offline');
      await repo.updateConcept(concept.copyWith(notes: 'Offline note'));
      for (final word in variants) {
        await repo.updateVariantWord(word.id, '${word.word} edited');
      }
      await db.progressDao.upsertLocal(
        first.copyWith(reps: 2, timesShown: 2).toLocalCompanion(),
      );

      // A fresh repository has no in-memory history. All of its metadata is
      // dirty; only the persisted evidence identifies this established starter.
      repo = repositoryFor(db, remote);
      remote.offline = false;
      await repo.syncFromRemote();
      expect(await db.vocabularyListDao.isStarterDraftHeld(list.id), isFalse);
      expect((await db.progressDao.getById(first.id))?.timesShown, 2);
      expect(await pushFor(remote).pushAll(), greaterThan(0));
      expect(remote.pushedLists.last['name'], 'Renamed offline');
      expect(remote.pushedProgress.map((row) => row['times_shown']), [1, 2]);
      expect((await db.progressDao.getById(first.id))?.isSynced, isTrue);
    },
  );

  test(
    'a brand-new user gets the 6 fr>ko starter lists with all their words',
    () async {
      await seed();

      final lists = await repo.watchMyLists().first;
      expect(lists.length, 6);
      expect(lists.map((l) => l.name), contains('Les particules essentielles'));
      expect(
        lists.every((l) => l.origin == 'starter'),
        isTrue,
        reason: 'seeded lists must be quota-exempt',
      );
      expect(lists.every((l) => l.langA == 'fr' && l.langB == 'ko'), isTrue);
      expect(
        lists.every((l) => l.seedId?.endsWith(':fr>ko') ?? false),
        isTrue,
        reason: 'catalog lists must carry their stable seed identity',
      );

      var totalConcepts = 0;
      var examplesSeen = 0;
      for (final l in lists) {
        final concepts = await db.conceptDao.getConceptsByList(l.id);
        totalConcepts += concepts.length;
        for (final concept in concepts) {
          expect(concept.seedId, isNotNull);
          final variants = await db.conceptDao.getVariantsByConcept(concept.id);
          final langs = variants.map((v) => v.langCode).toSet();
          expect(
            langs.containsAll({'fr', 'ko'}),
            isTrue,
            reason:
                'concept ${concept.seedId} in "${l.name}" must have a '
                'word in both languages, got $langs',
          );
          examplesSeen += variants.where((v) => v.example != null).length;
          expect(
            variants.every(
              (v) => v.audioPath?.startsWith('seed/v1/${v.langCode}/') ?? false,
            ),
            isTrue,
            reason: 'starter content must reference shared pre-rendered audio',
          );
        }
      }
      expect(totalConcepts, 111);
      // Every one of the 111 concepts ships an example pair since the U3
      // backfill (2026-11-29); each survives in both languages.
      expect(
        examplesSeen,
        222,
        reason: 'per-variant example sentences must survive composition',
      );
    },
  );

  test('French list names come from the seed.list.* translations', () async {
    await seed();
    final names = (await repo.watchMyLists().first).map((l) => l.name).toSet();
    expect(
      names,
      containsAll({
        'Salutations & politesse',
        'Les nombres & le temps',
        'La nourriture',
        'La vie quotidienne',
        'Se déplacer',
        'Les particules essentielles',
      }),
      reason:
          'canonical French names must be stable (E2E + legacy adoption '
          'both key on them)',
    );
  });

  test('a second run with the same content version adds nothing', () async {
    await seed();
    await seed();
    expect((await repo.watchMyLists().first).length, 6);
  });

  test(
    'concurrent seed calls share a single complete catalogue import',
    () async {
      await Future.wait(List.generate(4, (_) => seed()));
      final lists = await repo.watchMyLists().first;
      expect(lists, hasLength(6));
      expect(lists.map((list) => list.seedId).toSet(), hasLength(6));
    },
  );

  test(
    'an import failure does not mark the pair complete and retry heals it',
    () async {
      repo = _FailOnceSeedRepository(db);
      await expectLater(seed(), throwsStateError);
      final preferences = await SharedPreferences.getInstance();
      expect(
        preferences.getBool(StarterSeeder.flagKeyFor('u1', 'fr', 'ko')),
        isNot(true),
      );
      await seed();
      expect(await repo.watchMyLists().first, hasLength(6));
      expect(
        preferences.getBool(StarterSeeder.flagKeyFor('u1', 'fr', 'ko')),
        isTrue,
      );
    },
  );

  test(
    'a user with pre-existing lists still receives the starter lists',
    () async {
      await repo.createList(name: 'Ma liste');
      await seed();

      final lists = await repo.watchMyLists().first;
      expect(lists.length, 7); // their own list + the 6 starter lists
      expect(lists.where((l) => l.origin == 'starter').length, 6);
    },
  );

  test('legacy adoption: a healthy pre-catalog starter list is stamped, not '
      'duplicated, and its concepts keep their variant rows', () async {
    // Simulate a list seeded by the old name-keyed pipeline: canonical name,
    // origin starter, no seed_id, one healthy concept.
    final created = await repo.importFromJson({
      'list': {
        'name': 'Salutations & politesse',
        'lang_a': 'fr',
        'lang_b': 'ko',
        'concepts': [
          {
            'category': 'expression',
            'word_variants': [
              {'word': 'bonjour', 'lang_code': 'fr', 'is_primary': true},
              {'word': '안녕하세요', 'lang_code': 'ko', 'is_primary': true},
            ],
          },
        ],
      },
    }, origin: 'starter');
    final legacyListId = (created as dynamic).value.id as String;
    final legacyConcept = (await db.conceptDao.getConceptsByList(
      legacyListId,
    )).single;
    final legacyVariantIds = (await db.conceptDao.getVariantsByConcept(
      legacyConcept.id,
    )).map((v) => v.id).toSet();

    await seed();

    final lists = await repo.watchMyLists().first;
    expect(lists.length, 6, reason: 'adopted, not re-imported');
    final adopted = lists.singleWhere((l) => l.id == legacyListId);
    expect(adopted.seedId, 'starter-greetings:fr>ko');

    final concepts = await db.conceptDao.getConceptsByList(legacyListId);
    expect(concepts.length, 18, reason: 'topped up to the full curriculum');
    final bonjour = concepts.singleWhere((c) => c.seedId == 'bonjour');
    expect(
      bonjour.id,
      legacyConcept.id,
      reason: 'the healthy legacy concept was recognized by word match',
    );
    final variantIdsNow = (await db.conceptDao.getVariantsByConcept(
      bonjour.id,
    )).map((v) => v.id).toSet();
    expect(
      variantIdsNow,
      legacyVariantIds,
      reason:
          'existing variant rows (which may carry FSRS progress) must '
          'never be replaced',
    );
  });

  test('healing: a list whose concepts lost every variant to the pre-v3 import '
      'bug is rebuilt with full content', () async {
    // A broken install: concepts exist but the snake_case mismatch dropped
    // all variants (and therefore all examples and quiz cards).
    final created = await repo.importFromJson({
      'list': {
        'name': 'La nourriture',
        'lang_a': 'fr',
        'lang_b': 'ko',
        'concepts': [
          {'category': 'nom', 'notes': 'orphaned'},
          {'category': 'nom', 'notes': 'orphaned too'},
        ],
      },
    }, origin: 'starter');
    final brokenListId = (created as dynamic).value.id as String;

    await seed();

    final concepts = await db.conceptDao.getConceptsByList(brokenListId);
    expect(concepts.length, 18, reason: 'orphans removed, curriculum seeded');
    expect(concepts.every((c) => c.seedId != null), isTrue);
    for (final c in concepts) {
      expect(
        (await db.conceptDao.getVariantsByConcept(c.id)).length,
        greaterThanOrEqualTo(2),
      );
    }
  });

  test(
    'en>de seeds the 5 universal lists — no Korean particles list',
    () async {
      await seed(source: 'en', target: 'de');

      final lists = await repo.watchMyLists().first;
      expect(
        lists.length,
        5,
        reason: 'the ko-scoped particles list must not seed for de',
      );
      expect(lists.every((l) => l.langA == 'en' && l.langB == 'de'), isTrue);
      expect(
        lists.map((l) => l.name),
        contains('Numbers & time'),
        reason: 'names resolve UI locale → source language; both are en here',
      );
      for (final l in lists) {
        final concepts = await db.conceptDao.getConceptsByList(l.id);
        for (final c in concepts) {
          final langs = (await db.conceptDao.getVariantsByConcept(
            c.id,
          )).map((v) => v.langCode).toSet();
          expect(langs.containsAll({'en', 'de'}), isTrue);
        }
      }
    },
  );

  test('both directions of a pair are distinct curricula', () async {
    await seed(source: 'fr', target: 'ko');
    await seed(source: 'ko', target: 'fr');

    final lists = await repo.watchMyLists().first;
    // fr>ko has the particles list (target ko), ko>fr does not.
    expect(lists.where((l) => l.seedId?.endsWith(':fr>ko') ?? false).length, 6);
    expect(lists.where((l) => l.seedId?.endsWith(':ko>fr') ?? false).length, 5);
  });

  test(
    'an unknown language layer seeds nothing and does NOT set the flag',
    () async {
      await seed(source: 'fr', target: 'xx');
      expect(await repo.watchMyLists().first, isEmpty);

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getBool(StarterSeeder.flagKeyFor('u1', 'fr', 'xx')),
        isNull,
        reason: 'a later release shipping the layer must still seed',
      );
    },
  );

  test('deleting everything later does NOT re-seed (flag is sticky)', () async {
    await seed();
    for (final l in await repo.watchMyLists().first) {
      await repo.deleteList(l.id);
    }
    await seed();
    expect(await repo.watchMyLists().first, isEmpty);
  });

  test('a pair seeded with an older content version is topped up once, '
      'and its deleted lists stay deleted (LIFE-14)', () async {
    await seed();
    final prefs = await SharedPreferences.getInstance();
    final versionKey = StarterSeeder.contentVersionKeyFor('u1', 'fr', 'ko');
    final registry =
        jsonDecode(File('assets/seed/vocab/registry.json').readAsStringSync())
            as Map<String, dynamic>;
    final bundledVersion = registry['version'] as int;
    expect(prefs.getInt(versionKey), bundledVersion);

    final lists = await repo.watchMyLists().first;
    final deleted = lists.firstWhere(
      (list) => list.seedId != 'starter-greetings:fr>ko',
    );
    await repo.deleteList(deleted.id);
    // The older content had no 'oui' in the greetings list: its row never
    // existed (no tombstone either).
    final greetings = lists.singleWhere(
      (list) => list.seedId == 'starter-greetings:fr>ko',
    );
    final oui = (await db.conceptDao.getConceptsByList(
      greetings.id,
    )).singleWhere((concept) => concept.seedId == 'oui');
    await (db.delete(
      db.wordVariantsTable,
    )..where((t) => t.conceptId.equals(oui.id))).go();
    await (db.delete(db.conceptsTable)..where((t) => t.id.equals(oui.id))).go();
    // An install seeded before content versions were recorded: the flag is
    // set but no version is stored, which counts as version 0.
    await prefs.remove(versionKey);

    await seed();
    final after = await repo.watchMyLists().first;
    expect(after, hasLength(5));
    expect(after.map((list) => list.id), isNot(contains(deleted.id)));
    final restored = (await db.conceptDao.getConceptsByList(
      greetings.id,
    )).where((concept) => concept.seedId == 'oui');
    expect(restored, hasLength(1));
    expect(
      await db.conceptDao.getVariantsByConcept(restored.single.id),
      isNotEmpty,
    );
    expect(prefs.getInt(versionKey), bundledVersion);
    expect(prefs.getBool(StarterSeeder.flagKeyFor('u1', 'fr', 'ko')), isTrue);
  });

  test('a newer content version already recorded does not run again '
      '(older bundle after a downgrade)', () async {
    await seed();
    for (final l in await repo.watchMyLists().first) {
      await repo.deleteList(l.id);
    }
    final prefs = await SharedPreferences.getInstance();
    final versionKey = StarterSeeder.contentVersionKeyFor('u1', 'fr', 'ko');
    await prefs.setInt(versionKey, 99);
    await seed();
    expect(await repo.watchMyLists().first, isEmpty);
    expect(prefs.getInt(versionKey), 99);
  });

  test(
    'the seedStarterListsProvider seeds the persisted default pair',
    () async {
      SharedPreferences.setMockInitialValues({
        'settings_default_lang_a': 'fr',
        'settings_default_lang_b': 'ko',
      });
      final c = makeContainer();
      // Keep an active listener like the home screen's ref.watch does —
      // defaultPairProvider's async prefs load invalidates the seed provider
      // mid-flight, and a bare .future read would never see the recompute.
      c.listen(seedStarterListsProvider, (_, _) {});
      await c.read(seedStarterListsProvider.future);
      expect((await repo.watchMyLists().first).length, 6);
    },
  );

  test(
    'the authenticated bootstrap follows an unseeded pair selection',
    () async {
      SharedPreferences.setMockInitialValues({
        'settings_default_lang_a': 'fr',
        'settings_default_lang_b': 'ko',
      });
      final container = makeContainer();
      final active = container.listen(seedStarterListsProvider, (_, _) {});
      addTearDown(active.close);
      await container.read(seedStarterListsProvider.future);
      expect(
        (await repo.watchMyLists().first)
            .map((row) => (row.langA, row.langB))
            .toSet(),
        {('fr', 'ko')},
      );

      final selected = container
          .read(defaultPairProvider.notifier)
          .set('ko', 'fr');
      await container.read(seedStarterListsProvider.future);
      await selected;
      final lists = await repo.watchMyLists().first;
      expect(
        lists.where((row) => (row.langA, row.langB) == ('fr', 'ko')),
        hasLength(6),
      );
      expect(
        lists.where((row) => (row.langA, row.langB) == ('ko', 'fr')),
        hasLength(5),
      );
    },
  );
}
