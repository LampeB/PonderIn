// SRS-11: the learner grades a card in one time zone and opens the app in
// another. A review date is stored as an instant and the due day is the one of
// the zone the phone is in: wherever the learner lands, the card is due on the
// next local day, neither the same day nor a day late.
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/utils/due_day.dart';
import 'package:ponderin/core/utils/fsrs_algorithm.dart';

import '../../helpers/time_zone.dart';

const _zones = ['Europe/Paris', 'Asia/Tokyo', 'America/New_York'];

/// Away from the clock changes (SRS-10 covers them): every hour of a winter
/// day and of a summer day.
final _instants = [
  for (final day in [DateTime.utc(2026, 12, 21), DateTime.utc(2026, 6, 21)])
    for (var hour = 0; hour < 24; hour++) day.add(Duration(hours: hour)),
];

/// [date] as the database gives it back: the same instant, read in the zone
/// the phone is in now.
DateTime _reread(DateTime date) =>
    DateTime.fromMillisecondsSinceEpoch(date.millisecondsSinceEpoch);

void main() {
  test('a card graded in one time zone is due on the next local day in every '
      'other', () {
    if (!canChangeTimeZone) return markTestSkipped('no TZ on this platform');
    for (final from in _zones) {
      for (final to in _zones) {
        for (final instant in _instants) {
          travelTo(from);
          final next = AppFsrs.schedule(
            const FsrsCard(),
            FsrsRating.good,
            instant.toLocal(),
          ).nextReview!;

          // For example 21 December 00:00 UTC: graded at 09:00 on the 21st in
          // Tokyo, it is due at 00:00 UTC on the 22nd. In New York it is then
          // 19:00 on the 20th, and the card is due on the 21st there.
          travelTo(to);
          final here = instant.toLocal();
          final reason = 'graded at $instant in $from, opened in $to';
          expect(
            _reread(next).isBefore(dueBefore(here)),
            isFalse,
            reason: 'due the same day: $reason',
          );
          final tomorrow = DateTime(here.year, here.month, here.day + 1);
          expect(
            _reread(next).isBefore(dueBefore(tomorrow)),
            isTrue,
            reason: 'due a day late: $reason',
          );
        }
      }
    }
  });

  test('a card graded again after the trip counts the days elapsed and lands '
      'on a local day of the zone of arrival', () {
    if (!canChangeTimeZone) return markTestSkipped('no TZ on this platform');
    for (final from in _zones) {
      for (final to in _zones) {
        for (final instant in _instants) {
          travelTo(from);
          final before = AppFsrs.schedule(
            const FsrsCard(),
            FsrsRating.good,
            instant.toLocal(),
          );

          travelTo(to);
          final now = instant.add(const Duration(days: 2)).toLocal();
          final after = AppFsrs.schedule(
            before.copyWith(
              lastReview: _reread(before.lastReview!),
              nextReview: _reread(before.nextReview!),
            ),
            FsrsRating.good,
            now,
          );
          final reason = 'graded at $instant in $from, again in $to';
          expect(after.elapsedDays, 2, reason: reason);
          expect(after.scheduledDays, greaterThan(0), reason: reason);
          expect(
            after.nextReview,
            DateTime(
              now.year,
              now.month,
              now.day + after.scheduledDays,
              now.hour,
            ),
            reason: reason,
          );
        }
      }
    }
  });
}
