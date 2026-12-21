import '../../core/errors/failure.dart';
import '../../core/utils/fsrs_algorithm.dart' show AppFsrs, CardState;
import '../../domain/entities/variant_progress.dart';
import '../../domain/entities/vocabulary_list.dart';
import '../../domain/repositories/progress_repository.dart';

/// Test tools (docs/test-tools.md): marks every card that the list quiz
/// serves, in the list's direction, as known for the signed-in account. Each
/// card goes to review, 21 days, 3 reps — past the graduated bar that lesson
/// prerequisites read (core/utils/list_mastery.dart). The cards come from the
/// quiz's own selection (`getDueCards`, scheduled ones included), so a word
/// with several variants or a variant the quiz cannot serve is handled as the
/// quiz handles it. Writes go through the progress repository, so they sync
/// with the account's own session like any answer.
///
/// Shared by the hidden test tools screen and the Patrol step
/// `theStarterListIsKnown`, so both prepare an account the same way.
class MarkListKnown {
  MarkListKnown(this._progress, this._userId, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final ProgressRepository _progress;
  final String _userId;
  final DateTime Function() _now;

  static const scheduledDays = 21;
  static const reps = 3;

  /// Upper bound on the cards of one list; far above any real list.
  static const _allCards = 100000;

  /// Returns the number of cards marked. Throws a [StateError] when the list
  /// has no quiz card or a card could not be saved; cards saved before the
  /// failure stay marked, and running it again rewrites the same values.
  Future<int> call(VocabularyList list) async {
    final direction = QuizDirection(
      questionLang: list.langA,
      answerLang: list.langB,
    );
    final cards = switch (await _progress.getDueCards(
      userId: _userId,
      listId: list.id,
      direction: direction,
      langA: list.langA,
      langB: list.langB,
      limit: _allCards,
      includeScheduled: true,
    )) {
      Success(:final value) => value,
      Failure(:final exception) => throw StateError(
        'Could not read the cards of ${list.name}: $exception',
      ),
    };
    if (cards.isEmpty) {
      throw StateError('List ${list.name} has no quiz card.');
    }
    final now = _now();
    var marked = 0;
    for (final card in cards) {
      final saved = await _progress.mutateProgress(
        variantId: card.variantId,
        direction: direction,
        mutate: (current) => current.copyWith(
          state: CardState.review,
          scheduledDays: scheduledDays,
          reps: reps,
          lastReview: now,
          nextReview: AppFsrs.addCalendarDays(now, scheduledDays),
          updatedAt: now,
        ),
      );
      if (!saved.isSuccess) {
        throw StateError(
          'Could not save card ${card.variantId} of ${list.name} '
          '($marked of ${cards.length} marked).',
        );
      }
      marked++;
    }
    return marked;
  }
}
