import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/domain/entities/session_words.dart';
import 'package:ponderin/domain/entities/variant_progress.dart';
import 'package:ponderin/presentation/providers/quiz/quiz_provider.dart';
import 'package:ponderin/presentation/providers/quiz/session_words.dart';

QuizCard _card(
  String question,
  String answer, {
  required String word,
  QuizDirection direction = QuizDirection.frToKo,
  bool requeue = false,
}) => QuizCard(
  progress: VariantProgress(
    id: '$word-$direction',
    userId: 'u',
    variantId: '$word-${direction.questionLang}',
    direction: direction,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  ),
  conceptId: word,
  questionWord: question,
  answerWords: [answer],
  isRequeue: requeue,
);

void main() {
  final cat = _card('chat', '고양이', word: 'cat');
  final catBack = _card(
    '고양이',
    'chat',
    word: 'cat',
    direction: QuizDirection.koToFr,
  );
  final dog = _card('개', 'chien', word: 'dog', direction: QuizDirection.koToFr);

  test('a word asked in both directions is one word, known when every answer '
      'was right', () {
    final quiz = QuizState(
      cards: [cat, dog, catBack],
      grades: const {0: true, 1: true, 2: false},
    );
    final words = sessionWords(quiz, target: 'ko');
    expect(words.toStudy, [(target: '고양이', base: 'chat')]);
    expect(words.known, [(target: '개', base: 'chien')]);
    // Only the direction that was missed comes back.
    expect(missedCards(quiz), [catBack]);
  });

  test('a word with a direction passed without an answer is still to '
      'study', () {
    final quiz = QuizState(cards: [cat, dog, catBack], grades: const {0: true});
    expect(sessionWords(quiz, target: 'ko').toStudy, [
      (target: '고양이', base: 'chat'),
      (target: '개', base: 'chien'),
    ]);
    expect(missedCards(quiz), [dog, catBack]);
  });

  test('the missed directions of a word do not follow each other', () {
    final apple = _card('pomme', '사과', word: 'apple');
    final quiz = QuizState(
      cards: [cat, dog, catBack, apple],
      grades: const {0: false, 1: true, 2: false, 3: false},
    );
    expect(missedCards(quiz), [cat, apple, catBack]);
  });

  test('a card repeated in a session comes back once', () {
    final quiz = QuizState(
      cards: [cat, dog, cat, dog],
      grades: const {0: false, 1: true, 2: true, 3: true},
    );
    expect(missedCards(quiz), [cat]);
  });

  test('a card passed then answered counts by its answer, a card never '
      'answered is still to study', () {
    final catAgain = _card('chat', '고양이', word: 'cat', requeue: true);
    final passed = QuizState(
      cards: [cat, dog, catAgain],
      grades: const {1: true, 2: true},
    );
    expect(sessionWords(passed, target: 'ko').toStudy, isEmpty);
    expect(missedCards(passed), isEmpty);

    final never = QuizState(
      cards: [cat, dog, catAgain],
      grades: const {1: true},
    );
    expect(sessionWords(never, target: 'ko').toStudy, [
      (target: '고양이', base: 'chat'),
    ]);
    // The planned card, not its copy: the copy does not count in the score.
    expect(missedCards(never).single.isRequeue, isFalse);
  });

  group('kept in the history', () {
    test('the words of a session come back as they were', () {
      final words = (
        toStudy: [(target: '고양이', base: 'chat / "minou"')],
        known: [(target: '개', base: 'chien')],
      );
      final read = decodeSessionWords(encodeSessionWords(words))!;
      expect(read.toStudy, words.toStudy);
      expect(read.known, words.known);
    });

    for (final saved in [null, '', 'not json', '[]', '{"toStudy": 1}']) {
      test('nothing to read in $saved gives no words, not an error', () {
        expect(decodeSessionWords(saved), isNull);
      });
    }
  });
}
