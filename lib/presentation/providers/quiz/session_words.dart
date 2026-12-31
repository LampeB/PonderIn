import 'dart:convert';

import 'quiz_provider.dart';
import 'session_assembly.dart';

/// A word of a finished session: in the studied language, then in the other.
typedef SessionWord = ({String target, String base});

typedef SessionWords = ({List<SessionWord> toStudy, List<SessionWord> known});

/// The words of a finished session, in the order they came. A word is known
/// when none of its cards is in [missedCards].
SessionWords sessionWords(QuizState quiz, {required String target}) {
  final missed = {for (final card in missedCards(quiz)) card.wordKey};
  final seen = <Object>{};
  final toStudy = <SessionWord>[];
  final known = <SessionWord>[];
  for (final card in quiz.cards) {
    if (!seen.add(card.wordKey)) continue;
    final answer = card.answerWords.join(' / ');
    (missed.contains(card.wordKey) ? toStudy : known).add(
      card.direction.questionLang == target
          ? (target: card.questionWord, base: answer)
          : (target: answer, base: card.questionWord),
    );
  }
  return (toStudy: toStudy, known: known);
}

/// [words] as kept in the history.
String encodeSessionWords(SessionWords words) {
  List<List<String>> pairs(List<SessionWord> words) => [
    for (final word in words) [word.target, word.base],
  ];
  return jsonEncode({
    'toStudy': pairs(words.toStudy),
    'known': pairs(words.known),
  });
}

/// The words kept in the history, or null when there are none to read.
SessionWords? decodeSessionWords(String? saved) {
  if (saved == null) return null;
  List<SessionWord> words(Object? pairs) => [
    for (final pair in pairs! as List<Object?>)
      if (pair case [final String target, final String base])
        (target: target, base: base),
  ];
  try {
    final json = jsonDecode(saved) as Map<String, Object?>;
    return (toStudy: words(json['toStudy']), known: words(json['known']));
  } catch (_) {
    return null;
  }
}

/// The cards with a wrong answer or none at all, each once. Without the known
/// cards between them, the two directions of a word are kept apart again: the
/// first would give the answer of the second.
List<QuizCard> missedCards(QuizState quiz) {
  final cards = <Object, QuizCard>{};
  final grades = <Object, List<bool>>{};
  for (final (index, card) in quiz.cards.indexed) {
    // The first copy: a card that came back at the end is not the original.
    cards.putIfAbsent(card.cardKey, () => card);
    final given = grades[card.cardKey] ??= [];
    if (quiz.grades[index] case final grade?) given.add(grade);
  }
  bool missed(List<bool> given) => given.isEmpty || given.contains(false);
  return spaceOutDuplicates([
    for (final MapEntry(:key, :value) in cards.entries)
      if (missed(grades[key]!)) value,
  ], (card) => card.wordKey);
}
