import 'quiz_provider.dart';

/// A word of a finished session: in the studied language, then in the other.
typedef SessionWord = ({String target, String base});

/// The words of a finished session, in the order they came. A word asked
/// several times is known when every answer was right; one that was never
/// answered is still to study.
({List<SessionWord> toStudy, List<SessionWord> known}) sessionWords(
  QuizState quiz, {
  required String target,
}) {
  final words = <Object, SessionWord>{};
  final grades = <Object, List<bool>>{};
  for (final (index, card) in quiz.cards.indexed) {
    final answer = card.answerWords.join(' / ');
    words.putIfAbsent(
      card.wordKey,
      () => card.direction.questionLang == target
          ? (target: card.questionWord, base: answer)
          : (target: answer, base: card.questionWord),
    );
    final given = grades[card.wordKey] ??= [];
    if (quiz.grades[index] case final grade?) given.add(grade);
  }
  final toStudy = <SessionWord>[];
  final known = <SessionWord>[];
  for (final MapEntry(:key, :value) in words.entries) {
    (_isKnown(grades[key]!) ? known : toStudy).add(value);
  }
  return (toStudy: toStudy, known: known);
}

/// The cards missed or left without an answer, each once.
List<QuizCard> missedCards(QuizState quiz) {
  final cards = <Object, QuizCard>{};
  final grades = <Object, List<bool>>{};
  for (final (index, card) in quiz.cards.indexed) {
    // The first copy: a card that came back at the end is not the original.
    cards.putIfAbsent(card.cardKey, () => card);
    final given = grades[card.cardKey] ??= [];
    if (quiz.grades[index] case final grade?) given.add(grade);
  }
  return [
    for (final MapEntry(:key, :value) in cards.entries)
      if (!_isKnown(grades[key]!)) value,
  ];
}

bool _isKnown(List<bool> grades) =>
    grades.isNotEmpty && grades.every((right) => right);
