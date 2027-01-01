// Layer D — The words of a dive, read from the real database: those that the
// session would ask, and what the device holds about each one.
import 'package:drift/drift.dart' show BooleanExpressionOperators, Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/errors/app_exception.dart';
import 'package:ponderin/core/errors/failure.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/data/repositories/progress_repository_impl.dart';
import 'package:ponderin/data/repositories/vocabulary_repository_impl.dart';
import 'package:ponderin/domain/entities/dive_word.dart';
import 'package:ponderin/domain/entities/variant_progress.dart';
import 'package:ponderin/domain/repositories/progress_repository.dart';
import 'package:ponderin/domain/usecases/quiz/get_due_cards_usecase.dart';
import 'package:ponderin/presentation/providers/audio/audio_provider.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import 'package:ponderin/presentation/providers/notifications/notification_provider.dart';
import 'package:ponderin/presentation/providers/profile/local_profile_provider.dart';
import 'package:ponderin/presentation/providers/quiz/dive_provider.dart';
import 'package:ponderin/presentation/providers/quiz/quiz_provider.dart';
import 'package:ponderin/presentation/providers/quiz/session_choices_provider.dart';

import '../helpers/fake_remote.dart';
import '../helpers/flow_app.dart' show FlowAudio;

const _pair = ('fr', 'ko');

class _BrokenProgress implements ProgressRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => Future.value(
    const Failure<List<VariantProgress>>(StorageException('broken')),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late VocabularyRepositoryImpl words;
  late String listId;
  final now = DateTime.now();

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    words = VocabularyRepositoryImpl(
      db.vocabularyListDao,
      db.conceptDao,
      FakeRemote(),
      'u',
      db,
    );
    listId = (await words.createList(name: 'Liste')).valueOrNull!.id;
  });

  Future<String> add(String fr, String ko, {String? note}) async =>
      (await words.addConceptWithVariants(
        listId: listId,
        wordA: fr,
        wordB: ko,
        notes: note,
      )).valueOrNull!.id;

  Future<WordVariantsTableData> side(String conceptId, String lang) async =>
      (await db.conceptDao.getVariantsByConceptIds([conceptId], lang)).single;

  Future<void> card(
    String conceptId,
    String asked, {
    required int dueInDays,
  }) async => db.progressDao.upsert(
    VariantProgressTableCompanion.insert(
      id: '$conceptId-$asked',
      userId: 'u',
      variantId: (await side(conceptId, asked)).id,
      direction: asked == 'fr' ? 'fr>ko' : 'ko>fr',
      state: const Value('review'),
      nextReview: Value(now.add(Duration(days: dueInDays))),
      createdAt: now,
      updatedAt: now,
    ),
  );

  var events = 0;
  Future<void> answer(
    String conceptId,
    String asked, {
    required bool correct,
    required int daysAgo,
    String userId = 'u',
  }) async => db.reviewEventDao.insertEvent(
    ReviewEventsTableCompanion.insert(
      id: 'event-${events++}',
      userId: userId,
      variantId: (await side(conceptId, asked)).id,
      direction: asked == 'fr' ? 'fr>ko' : 'ko>fr',
      mode: 'typing',
      correct: correct,
      rating: correct ? 'good' : 'again',
      createdAt: now.subtract(Duration(days: daysAgo)),
    ),
  );

  ProviderContainer open({ProgressRepository? progress}) {
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        localOwnerIdProvider.overrideWithValue('u'),
        notificationClockProvider.overrideWithValue(() => now),
        audioPlayerServiceProvider.overrideWithValue(FlowAudio()),
        getDueCardsUseCaseProvider.overrideWithValue(
          GetDueCardsUseCase(
            progress ??
                ProgressRepositoryImpl(
                  db.progressDao,
                  db.conceptDao,
                  FakeRemote(),
                  'u',
                ),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  Future<List<DiveWord>> read(DiveArgs args, {ProviderContainer? container}) {
    final provider = diveProvider(args);
    final from = container ?? open()
      ..listen(provider, (_, _) {});
    return from.read(provider.future);
  }

  test(
    'a dive on due cards holds the words of the session, each once',
    () async {
      final cat = await add('chat', '고양이');
      final dog = await add('chien', '개');
      final later = await add('pomme', '사과');
      final bird = await add('oiseau', '새');
      await card(cat, 'fr', dueInDays: -3);
      await card(cat, 'ko', dueInDays: -3);
      await card(dog, 'ko', dueInDays: -2);
      await card(bird, 'fr', dueInDays: -1);
      await card(later, 'fr', dueInDays: 5);

      for (final limit in [20, 2, 3]) {
        final container = open();
        final quiz = quizProvider(Object());
        container.listen(quiz, (_, _) {});
        await container
            .read(quiz.notifier)
            .loadCards(
              QuizArgs(
                source: QuizSource.allDue,
                mode: QuizMode.flashcard,
                direction: QuizDirectionChoice.both,
                cardLimit: limit,
                distinctCardsOnly: true,
              ),
            );
        final asked = {
          for (final card in container.read(quiz).cards) card.conceptId,
        };
        expect(asked, isNotEmpty);
        final dive = await read(
          DiveArgs.session(dueSource, cards: limit, pair: _pair),
          container: container,
        );
        expect([for (final word in dive) word.id], unorderedEquals(asked));
        expect(asked, isNot(contains(later)));
      }
    },
  );

  test('a dive on a list holds its words, those without one side left '
      'out', () async {
    final cat = await add('chat', '고양이');
    final dog = await add('chien', '개');
    await db.conceptDao.softDeleteVariant((await side(dog, 'ko')).id);
    final dive = await read(
      DiveArgs.session(
        (source: QuizSource.list, listId: listId),
        cards: 20,
        pair: _pair,
      ),
    );
    expect(dive.single.id, cat);
    expect((dive.single.target, dive.single.base), ('고양이', 'chat'));
  });

  test('the words named come in their order, without the ones deleted '
      'since', () async {
    final cat = await add('chat', '고양이');
    final dog = await add('chien', '개');
    final bird = await add('oiseau', '새');
    await words.deleteConcept(dog);
    final dive = await read(DiveArgs.words([bird, dog, cat], pair: _pair));
    expect([for (final word in dive) word.base], ['oiseau', 'chat']);
  });

  test('a word comes with its note and its sentence, when the device has '
      'them', () async {
    final water = await add('eau', '물', note: 'mul : se ferme comme un m');
    final plain = await add('chat', '고양이', note: ' ');
    for (final (lang, example) in [
      ('ko', '물 주세요.'),
      ('fr', 'De l’eau, s’il vous plaît.'),
    ]) {
      await (db.update(db.wordVariantsTable)
            ..where((t) => t.conceptId.equals(water) & t.langCode.equals(lang)))
          .write(WordVariantsTableCompanion(example: Value(example)));
    }
    final dive = await read(DiveArgs.words([water, plain], pair: _pair));
    expect(dive.first.note, 'mul : se ferme comme un m');
    expect(dive.first.example, '물 주세요.');
    expect(dive.first.exampleTranslation, 'De l’eau, s’il vous plaît.');
    expect(
      (dive.last.note, dive.last.example, dive.last.exampleTranslation),
      (null, null, null),
    );
  });

  test('the trail counts the answers of the last seven days, in both '
      'directions', () async {
    final cat = await add('chat', '고양이');
    final dog = await add('chien', '개');
    await answer(cat, 'fr', correct: false, daysAgo: 1);
    await answer(cat, 'ko', correct: false, daysAgo: 6);
    await answer(cat, 'ko', correct: true, daysAgo: 2);
    await answer(cat, 'fr', correct: false, daysAgo: 8);
    await answer(cat, 'fr', correct: false, daysAgo: 1, userId: 'other');
    await answer(dog, 'fr', correct: false, daysAgo: 30);
    final dive = await read(DiveArgs.words([cat, dog], pair: _pair));
    expect((dive.first.asked, dive.first.missed), (3, 2));
    expect((dive.last.asked, dive.last.missed), (0, 0));
  });

  test('the check accepts the declared forms of a starter word', () async {
    final thanks = await add('merci', '감사합니다');
    await db.conceptDao.stampSeedId(thanks, 'merci');
    final declared = await open()
        .read(declaredAnswersProvider)
        .forWord(seedId: 'merci', lang: 'ko', word: '감사합니다');
    expect(declared, contains('고맙습니다'));
    final dive = await read(DiveArgs.words([thanks], pair: _pair));
    expect(dive.single.acceptedAnswers, ['감사합니다', ...declared]);
  });

  test('cards that cannot be read are an error, not an empty dive', () async {
    await expectLater(
      read(
        DiveArgs.session(dueSource, cards: 20, pair: _pair),
        container: open(progress: _BrokenProgress()),
      ),
      throwsA(isA<StorageException>()),
    );
  });
}
