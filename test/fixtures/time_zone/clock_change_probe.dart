// Run by test/unit/quiz/clock_change_test.dart in its own process, with the
// TZ variable set to a zone that changes its clocks: a process's time zone is
// read once at start-up, so a test cannot switch it in place. Pure Dart, no
// Flutter: it only loads the scheduling rule and the due-day rule.
//
// Prints one JSON object: the zone's UTC offsets in January and July (they
// differ only where the clocks change), then, for each review, the date the
// card is scheduled for, whether it is due on the next calendar day, the
// date seven and thirty calendar days later (longer intervals, V1-26), and
// the date a learning, review or relearning card graded "again" or "good"
// is scheduled for, with its interval in days (every scheduling path).
import 'dart:convert';
import 'dart:io';

import 'package:ponderin/core/utils/due_day.dart';
import 'package:ponderin/core/utils/fsrs_algorithm.dart';

void main(List<String> reviews) {
  final year = DateTime.now().year;
  stdout.writeln(
    jsonEncode({
      'january': DateTime(year).timeZoneOffset.inMinutes,
      'july': DateTime(year, 7).timeZoneOffset.inMinutes,
      'reviews': [
        for (final review in reviews) _review(DateTime.parse(review)),
      ],
    }),
  );
}

Map<String, Object> _review(DateTime at) {
  // A new card graded "good" is scheduled one day later.
  final card = AppFsrs.schedule(const FsrsCard(), FsrsRating.good, at);
  final next = card.nextReview!;
  bool dueOn(DateTime day) => next.isBefore(dueBefore(day));
  return {
    'review': at.toIso8601String(),
    'scheduled': next.toIso8601String(),
    'dueSameDay': dueOn(DateTime(at.year, at.month, at.day, 23, 59)),
    'dueNextDay': dueOn(DateTime(at.year, at.month, at.day + 1, 8)),
    'inSevenDays': AppFsrs.addCalendarDays(at, 7).toIso8601String(),
    'inThirtyDays': AppFsrs.addCalendarDays(at, 30).toIso8601String(),
    'otherStates': [
      for (final state in [
        CardState.learning,
        CardState.review,
        CardState.relearning,
      ])
        for (final rating in [FsrsRating.again, FsrsRating.good])
          _scheduled(state, rating, at),
    ],
  };
}

Map<String, Object> _scheduled(
  CardState state,
  FsrsRating rating,
  DateTime at,
) {
  final card = AppFsrs.schedule(
    FsrsCard(
      stability: 10,
      difficulty: 5,
      reps: 3,
      state: state,
      lastReview: AppFsrs.addCalendarDays(at, -10),
    ),
    rating,
    at,
  );
  return {
    'state': state.name,
    'rating': rating.name,
    'days': card.scheduledDays,
    'scheduled': card.nextReview!.toIso8601String(),
  };
}
