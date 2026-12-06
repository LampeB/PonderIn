import '../../core/utils/answer_validator.dart';

/// Hands-free HF-11 (Thomas, 6 December): « elle dit qu'elle a pas compris
/// quand la réponse est fausse et que le résultat de l'analyse est pas 100 %
/// sûr ». The recognizers do not report a usable confidence, so "not sure"
/// is read on the analysis itself: something heard scores close to the
/// answer ([floor] or more) without reaching the tolerance.
///
/// [heard] holds the final transcripts and their alternatives. Grammar is
/// graded on the exact form, so a grammar answer is never "close".
bool isUnsureMiss({
  required Iterable<String> heard,
  required List<String> acceptedAnswers,
  required String langCode,
  required bool grammar,
  double floor = unsureMissFloor,
}) {
  if (grammar) return false;
  return heard.any(
    (text) =>
        text.trim().isNotEmpty &&
        AnswerValidator.validate(
              userAnswer: text,
              acceptedAnswers: acceptedAnswers,
              langCode: langCode,
              isDrivingMode: true,
            ).score >=
            floor,
  );
}

/// The lowest score that still counts as close (the Souple tolerance).
const unsureMissFloor = 0.55;
