import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/errors/failure.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/data/repositories/vocabulary_repository_impl.dart';
import 'package:ponderin/domain/entities/variant_progress.dart';

import '../helpers/fake_remote.dart';

/// The order the learner gives to the words of a list (WORD-17), on the real
/// database.
void main() {
  late AppDatabase db;
  late VocabularyRepositoryImpl repo;
  late String listId;

  VocabularyRepositoryImpl repository(String owner) => VocabularyRepositoryImpl(
    db.vocabularyListDao,
    db.conceptDao,
    FakeRemote(),
    owner,
    db,
  );

  Future<String> word(String a, String b) async =>
      (await repo.addConceptWithVariants(
        listId: listId,
        wordA: a,
        wordB: b,
      )).valueOrNull!.id;

  Future<List<String>> shown([String? id]) async => [
    for (final word in await repo.watchListWords(id ?? listId).first)
      word.variants.firstWhere((v) => v.langCode == 'fr').word,
  ];

  late String apple, pear, bread;
  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = repository('u');
    listId = (await repo.createList(name: 'Marché')).valueOrNull!.id;
    apple = await word('pomme', '사과');
    pear = await word('poire', '배');
    bread = await word('pain', '빵');
  });
  tearDown(() => db.close());

  test(
    'words keep the order given to them, and a new word goes last',
    () async {
      expect(await shown(), ['pomme', 'poire', 'pain']);
      expect(
        (await repo.reorderWords(listId, [bread, apple, pear])).isSuccess,
        isTrue,
      );
      expect(await shown(), ['pain', 'pomme', 'poire']);
      await word('eau', '물');
      expect(await shown(), ['pain', 'pomme', 'poire', 'eau']);
    },
  );

  test('new words are studied in the order of the list', () async {
    await repo.reorderWords(listId, [bread, apple, pear]);
    final cards = await db.progressDao.getListQuizCards(
      userId: 'u',
      listId: listId,
      direction: const QuizDirection(questionLang: 'fr', answerLang: 'ko'),
      now: DateTime(2026, 12, 31),
      limit: 2,
      includeScheduled: false,
    );
    final variants = await db.conceptDao.getVariantsByIds([
      for (final card in cards) card.variantId,
    ]);
    expect(
      [
        for (final card in cards)
          variants.singleWhere((v) => v.id == card.variantId).word,
      ],
      ['pain', 'pomme'],
    );
  });

  test('the order goes with the list when it is exported', () async {
    await repo.reorderWords(listId, [bread, apple, pear]);
    final file = (await repo.exportToJson(listId)).valueOrNull!;
    final copy = (await repo.importFromJson(file)).valueOrNull!;
    expect(await shown(copy.id), ['pain', 'pomme', 'poire']);
  });

  test('an order touches the words of this list only', () async {
    final first = listId;
    listId = (await repo.createList(name: 'Autre')).valueOrNull!.id;
    final water = await word('eau', '물');
    await word('sel', '소금');
    // `water` belongs to the other list, and one word is not named.
    await repo.reorderWords(first, [water, bread, apple]);
    expect(await shown(first), ['pain', 'pomme', 'poire']);
    expect(await shown(), ['eau', 'sel']);
  });

  test('the list of another owner cannot be reordered', () async {
    final result = await repository(
      'other',
    ).reorderWords(listId, [bread, apple, pear]);
    expect(result.isFailure, isTrue);
    expect(await shown(), ['pomme', 'poire', 'pain']);
  });

  test('an order that cannot be saved changes nothing', () async {
    await db.customStatement('''
      CREATE TRIGGER refuse BEFORE UPDATE ON concepts
      WHEN NEW.position = 1
      BEGIN SELECT RAISE(ABORT, 'disk full'); END;
    ''');
    final result = await repo.reorderWords(listId, [bread, apple, pear]);
    expect(result.isFailure, isTrue);
    expect(await shown(), ['pomme', 'poire', 'pain']);
  });
}
