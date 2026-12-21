// Layer D — The phone's storage is full (LIFE-16): SQLite itself refuses the
// write, because the database file may not grow any more (max_page_count).
// Each key write (a grade, a word, an import) then fails as a whole, what was
// saved before it stays, and the same write passes once there is room again.
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/errors/app_exception.dart';
import 'package:ponderin/core/errors/failure.dart';
import 'package:ponderin/core/utils/fsrs_algorithm.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/data/repositories/progress_repository_impl.dart';
import 'package:ponderin/data/repositories/vocabulary_repository_impl.dart';
import 'package:ponderin/domain/entities/variant_progress.dart';
import 'package:ponderin/domain/usecases/quiz/submit_answer_usecase.dart';

import '../helpers/fake_remote.dart';

const _userId = 'storage-full-learner';

void main() {
  late AppDatabase db;
  late VocabularyRepositoryImpl vocabulary;
  late SubmitAnswerUseCase grade;

  setUp(() {
    final folder = Directory.systemTemp.createTempSync('storage_full_');
    addTearDown(() => folder.deleteSync(recursive: true));
    db = AppDatabase.forTesting(
      NativeDatabase(File('${folder.path}/app.sqlite')),
    );
    addTearDown(db.close);
    final remote = FakeRemote();
    vocabulary = VocabularyRepositoryImpl(
      db.vocabularyListDao,
      db.conceptDao,
      remote,
      _userId,
      db,
    );
    grade = SubmitAnswerUseCase(
      ProgressRepositoryImpl(db.progressDao, db.conceptDao, remote, _userId),
    );
  });

  Future<String> newList() async =>
      (await vocabulary.createList(name: 'Au marché')).valueOrNull!.id;

  /// Grades the French side of [variantId] "good".
  Future<Result<VariantProgress>> rate(String variantId) => grade(
    progress: VariantProgress(
      id: 'unused',
      userId: _userId,
      variantId: variantId,
      direction: QuizDirection.frToKo,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    ),
    rating: FsrsRating.good,
  );

  test('storage full: a refused grade is a storage failure and the grades '
      'already saved stay', () async {
    final imported = await vocabulary.importFromJson(_export('Révisions', 400));
    expect(imported.isSuccess, isTrue);
    final variants = [
      for (final row
          in await db
              .customSelect("SELECT id FROM word_variants WHERE lang_code='fr'")
              .get())
        row.read<String>('id'),
    ];
    expect((await rate(variants.first)).isSuccess, isTrue);

    await _fillStorage(db);
    final refused = await _untilRefused(
      db,
      variants.length - 1,
      (i) => rate(variants[i + 1]),
    );

    expect(refused.exceptionOrNull, _isStorageFull);
    await _expectSound(db);

    await _freeStorage(db);
    final next = variants.last;
    expect((await rate(next)).isSuccess, isTrue);
    expect(await _rows(db, 'variant_progress'), contains(contains(next)));
  });

  test('storage full: a refused word leaves no half-added word and the words '
      'already saved stay', () async {
    final listId = await newList();
    Future<Result<Object>> add(int i) => vocabulary.addConceptWithVariants(
      listId: listId,
      wordA: 'mot $i',
      wordB: '단어 $i',
    );
    expect((await add(0)).isSuccess, isTrue);

    await _fillStorage(db);
    final refused = await _untilRefused(db, 400, (i) => add(i + 1));

    expect(refused.exceptionOrNull, _isStorageFull);
    await _expectSound(db);

    await _freeStorage(db);
    expect((await add(1000)).isSuccess, isTrue);
    expect(await _rows(db, 'word_variants'), contains(contains('mot 1000')));
  });

  test('storage full: a refused import leaves no list and the lists already '
      'saved stay', () async {
    final listId = await newList();
    await vocabulary.addConceptWithVariants(
      listId: listId,
      wordA: 'pomme',
      wordB: '사과',
    );
    final before = await _content(db);
    final export = _export('Grande liste', 400);

    await _fillStorage(db);
    final refused = await vocabulary.importFromJson(export);

    expect(refused.exceptionOrNull, _isStorageFull);
    expect(await _content(db), before);
    await _expectSound(db);

    await _freeStorage(db);
    expect((await vocabulary.importFromJson(export)).isSuccess, isTrue);
    expect(
      await _rows(db, 'word_variants'),
      hasLength(before['word_variants']!.length + 800),
    );
  });
}

/// SQLite's own refusal (SQLITE_FULL), not another failure of the write.
final _isStorageFull = isA<StorageException>().having(
  (failure) => failure.message,
  'message',
  contains('database or disk is full'),
);

/// The file may not grow past its present size. SQLite still fills the room
/// left in the pages it has, as on a phone whose storage has just run out.
Future<void> _fillStorage(AppDatabase db) async {
  final pages = await db.customSelect('PRAGMA page_count').getSingle();
  await db
      .customSelect('PRAGMA max_page_count = ${pages.data.values.single}')
      .get();
}

Future<void> _freeStorage(AppDatabase db) =>
    db.customSelect('PRAGMA max_page_count = 1000000').get();

/// Repeats [write] until SQLite refuses one, and returns that refusal. The
/// refused write changed nothing: every table is as the write before left it.
Future<Result<Object>> _untilRefused(
  AppDatabase db,
  int attempts,
  Future<Result<Object>> Function(int i) write,
) async {
  for (var i = 0; i < attempts; i++) {
    final before = await _content(db);
    final result = await write(i);
    if (result.isFailure) {
      expect(await _content(db), before);
      return result;
    }
  }
  fail('the storage never ran out in $attempts writes');
}

/// Every row of the tables the key writes touch.
Future<Map<String, List<String>>> _content(AppDatabase db) async => {
  for (final table in [
    'vocabulary_lists',
    'concepts',
    'word_variants',
    'variant_progress',
  ])
    table: await _rows(db, table),
};

Future<List<String>> _rows(AppDatabase db, String table) async => [
  for (final row
      in await db.customSelect('SELECT * FROM $table ORDER BY id').get())
    '${row.data}',
];

Future<void> _expectSound(AppDatabase db) async {
  final check = await db.customSelect('PRAGMA integrity_check').get();
  expect(check.single.data.values.single, 'ok');
}

/// A PonderIn list export of [words] French and Korean pairs.
Map<String, dynamic> _export(String name, int words) => {
  'version': 1,
  'list': {
    'name': name,
    'langA': 'fr',
    'langB': 'ko',
    'concepts': [
      for (var i = 0; i < words; i++)
        {
          'category': 'noun',
          'variants': [
            for (final (word, lang) in [('fruit $i', 'fr'), ('과일 $i', 'ko')])
              {
                'word': word,
                'langCode': lang,
                'contextTags': const <String>[],
                'isPrimary': true,
                'position': 0,
              },
          ],
        },
    ],
  },
};
