/// A word seen in detail, with all that the device holds about it.
class DiveWord {
  const DiveWord({
    required this.id,
    required this.target,
    required this.base,
    required this.acceptedAnswers,
    required this.asked,
    required this.missed,
    this.audioPath,
    this.note,
    this.example,
    this.exampleTranslation,
  });

  final String id;

  /// In the studied language, then in the other. Variants follow a « / ».
  final String target, base;

  /// What the written check accepts, in the studied language: the main form
  /// first, the one read aloud.
  final List<String> acceptedAnswers;
  final String? audioPath;

  /// How it is said and used, in the learner's language.
  final String? note;

  /// A sentence with the word, and its translation.
  final String? example, exampleTranslation;

  /// The answers given to this word lately, in both directions, and the wrong
  /// ones among them.
  final int asked, missed;
}
