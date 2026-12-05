import '../../core/errors/failure.dart';
import '../../core/utils/fsrs_algorithm.dart' show CardState;
import '../../domain/entities/variant_progress.dart';
import '../../domain/entities/vocabulary_list.dart';
import '../../domain/repositories/progress_repository.dart';
import '../../domain/repositories/vocabulary_repository.dart';

/// Test tools (docs/test-tools.md): marks every word of one list as known for
/// the signed-in account, in the list's direction. Each card goes to review,
/// 21 days, 3 reps — past the graduated bar that lesson prerequisites read
/// (core/utils/list_mastery.dart). Writes go through the progress repository,
/// so they sync with the account's own session like any answer.
///
/// Shared by the hidden test tools screen and the Patrol step
/// `theStarterListIsKnown`, so both prepare an account the same way.
class MarkListKnown {
  MarkListKnown(this._vocabulary, this._progress, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final VocabularyRepository _vocabulary;
  final ProgressRepository _progress;
  final DateTime Function() _now;

  static const scheduledDays = 21;
  static const reps = 3;

  /// Returns the number of words marked. Throws a [StateError] naming the
  /// first word that has no variant or could not be saved.
  Future<int> call(VocabularyList list) async {
    final concepts = await _vocabulary.watchConcepts(list.id).first;
    if (concepts.isEmpty) {
      throw StateError('List ${list.name} has no words.');
    }
    final direction = QuizDirection(
      questionLang: list.langA,
      answerLang: list.langB,
    );
    final now = _now();
    for (final concept in concepts) {
      // As in a quiz, the question-language variant carries the card of the
      // langA→langB direction (ProgressDao._playableDirection).
      final variant = (await _vocabulary.getVariants(
        concept.id,
      )).valueOrNull?.where((v) => v.langCode == list.langA).firstOrNull;
      if (variant == null) {
        throw StateError(
          'Word ${concept.id} of ${list.name} has no ${list.langA} variant.',
        );
      }
      final saved = await _progress.mutateProgress(
        variantId: variant.id,
        direction: direction,
        mutate: (current) => current.copyWith(
          state: CardState.review,
          scheduledDays: scheduledDays,
          reps: reps,
          lastReview: now,
          nextReview: now.add(const Duration(days: scheduledDays)),
          updatedAt: now,
        ),
      );
      if (!saved.isSuccess) {
        throw StateError('Could not save progress for ${variant.word}.');
      }
    }
    return concepts.length;
  }
}
