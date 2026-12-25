// Local identity (docs/plans/2026-12-18-local-identity.md): the V1 lookups
// by id are scoped to the local profile in SQL, so the rows of a dormant
// owner are never selected, and every write on them is refused.
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/errors/app_exception.dart';
import 'package:ponderin/core/errors/failure.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/data/repositories/vocabulary_repository_impl.dart';

import '../helpers/fake_remote.dart';

void main() {
  late AppDatabase db;
  late String listId;
  late String conceptId;
  late String variantId;

  VocabularyRepositoryImpl repo(String owner) => VocabularyRepositoryImpl(
    db.vocabularyListDao,
    db.conceptDao,
    FakeRemote(),
    owner,
    db,
  );

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    final dormant = repo('dormant-owner');
    listId = (await dormant.createList(name: 'Old')).valueOrNull!.id;
    final concept = (await dormant.addConceptWithVariants(
      listId: listId,
      wordA: 'chat',
      wordB: '고양이',
    )).valueOrNull!;
    conceptId = concept.id;
    variantId = (await db.conceptDao.getVariantsByConcept(conceptId)).first.id;
  });
  tearDown(() => db.close());

  test('the words of an owner are those of its live lists only', () async {
    final other = repo('local-profile');
    final list = (await other.createList(name: 'New')).valueOrNull!;
    for (final (fr, ko) in [('chien', '개'), ('eau', '물')]) {
      await other.addConceptWithVariants(listId: list.id, wordA: fr, wordB: ko);
    }
    Future<Set<String>> words(String owner) async => {
      for (final row in await db.conceptDao.getWordsOfOwner(owner))
        if (row.langCode == 'ko') row.word,
    };
    expect(await words('dormant-owner'), {'고양이'});
    expect(await words('local-profile'), {'개', '물'});

    final water = (await db.conceptDao.getConceptsByList(list.id)).last;
    await other.deleteConcept(water.id);
    expect(await words('local-profile'), {'개'});
    await other.deleteList(list.id);
    expect(await words('local-profile'), isEmpty);
  });

  test(
    'the owner-scoped lookups never select a dormant owner\'s rows',
    () async {
      final dao = db.vocabularyListDao;
      expect(await dao.getOwnedById(listId, 'local-profile'), isNull);
      expect(await dao.getOwnedConcept(conceptId, 'local-profile'), isNull);
      expect(await dao.getOwnedVariant(variantId, 'local-profile'), isNull);
      // The owner itself still finds them: the filter is the owner, not the id.
      expect((await dao.getOwnedById(listId, 'dormant-owner'))?.id, listId);
      expect(
        (await dao.getOwnedConcept(conceptId, 'dormant-owner'))?.id,
        conceptId,
      );
      expect(
        (await dao.getOwnedVariant(variantId, 'dormant-owner'))?.id,
        variantId,
      );
    },
  );

  test('the local profile cannot read or change a dormant owner\'s list, '
      'word or variant by id', () async {
    final local = repo('local-profile');
    expect(
      (await local.getListById(listId)).exceptionOrNull,
      isA<NotFoundException>(),
    );
    expect(
      (await local.deleteConcept(conceptId)).exceptionOrNull,
      isA<NotFoundException>(),
    );
    expect(
      (await local.updateVariantWord(variantId, 'chien')).exceptionOrNull,
      isA<NotFoundException>(),
    );
    final variant = await db.conceptDao.getVariantById(variantId);
    expect(variant?.word, isNot('chien'));
    expect((await db.conceptDao.getById(conceptId))?.isDeleted, isFalse);
  });

  test('a progress row of the local profile on a dormant owner\'s word does '
      'not make that list studied', () async {
    // An old crossed state: the taken-over owner reviewed a word of a list
    // that belongs to another owner.
    await db.customStatement(
      'INSERT INTO variant_progress (id, user_id, variant_id, direction, '
      "created_at, updated_at) VALUES ('crossed', 'local-profile', ?, "
      "'fr>ko', 0, 0)",
      [variantId],
    );
    expect(
      await db.progressDao.watchStudiedListIds('local-profile').first,
      isEmpty,
    );
    expect(
      await db.progressDao.watchStudiedListIds('dormant-owner').first,
      isEmpty,
    );
  });
}
