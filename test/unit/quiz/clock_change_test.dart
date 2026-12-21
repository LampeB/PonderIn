// SRS-10: a clock change (summer or winter time) and the card graded "good"
// the day before. The rule and the date it computes run in a child process
// whose time zone is Europe/Paris (see the probe), since a process reads its
// zone once. On Linux and macOS the TZ variable chooses the zone; on Windows
// it is ignored, and the probe runs in the machine's own zone, which must
// then change its clocks too (the test says so rather than passing).
//
// V1-26: an interval of n days lands on the n-th calendar day at the same
// local time. Until then a "good" grade added 24 hours, so around a clock
// change the card landed a day late (spring) or the same day (autumn).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Future<Map<String, dynamic>> _probe(List<String> reviews) async {
  final result = await Process.run(
    'dart',
    ['test/fixtures/time_zone/clock_change_probe.dart', ...reviews],
    environment: {'TZ': 'Europe/Paris'},
  );
  expect(result.exitCode, 0, reason: '${result.stderr}');
  final out = jsonDecode(result.stdout as String) as Map<String, dynamic>;
  expect(
    out['january'],
    isNot(out['july']),
    reason:
        'the probe needs a time zone that changes its clocks; this '
        'platform ignored TZ=Europe/Paris and its own zone does not',
  );
  return out;
}

Map<String, dynamic> _at(Map<String, dynamic> out, int index) =>
    (out['reviews'] as List)[index] as Map<String, dynamic>;

void main() {
  test(
    'around the clock changes, a card graded at midday is due the next day',
    () async {
      final out = await _probe([
        '2026-03-28T12:00:00', // the day before summer time
        '2026-10-24T12:00:00', // the day before winter time
        '2026-03-29T12:00:00', // the day of summer time
        '2026-10-25T12:00:00', // the day of winter time
      ]);
      for (var i = 0; i < 4; i++) {
        expect(_at(out, i)['dueSameDay'], isFalse, reason: '${_at(out, i)}');
        expect(_at(out, i)['dueNextDay'], isTrue, reason: '${_at(out, i)}');
      }
    },
  );

  test(
    'graded late the evening before summer time, a card is due the next day',
    () async {
      final review = _at(await _probe(['2026-03-28T23:30:00']), 0);
      // The 23-hour day: one calendar day later, not 24 hours later.
      expect(review['scheduled'], '2026-03-29T23:30:00.000');
      expect(review['dueSameDay'], isFalse);
      expect(review['dueNextDay'], isTrue);
    },
  );

  test(
    'graded just after midnight on winter time day, a card is due the next day',
    () async {
      final review = _at(await _probe(['2026-10-25T00:30:00']), 0);
      // The 25-hour day: one calendar day later, not 24 hours later.
      expect(review['scheduled'], '2026-10-26T00:30:00.000');
      expect(review['dueSameDay'], isFalse);
      expect(review['dueNextDay'], isTrue);
    },
  );

  test(
    'an interval of n days across a clock change lands on the n-th calendar day',
    () async {
      final out = await _probe([
        '2026-03-28T23:30:00', // the evening before summer time
        '2026-10-24T23:30:00', // the evening before winter time
        '2026-03-22T02:30:00', // seven days later is the skipped hour
      ]);
      expect(_at(out, 0)['inSevenDays'], '2026-04-04T23:30:00.000');
      expect(_at(out, 0)['inThirtyDays'], '2026-04-27T23:30:00.000');
      expect(_at(out, 1)['inSevenDays'], '2026-10-31T23:30:00.000');
      expect(_at(out, 1)['inThirtyDays'], '2026-11-23T23:30:00.000');
      // 02:30 does not exist on 29 March: one hour later, the same day.
      expect(_at(out, 2)['inSevenDays'], '2026-03-29T03:30:00.000');
    },
  );

  test(
    'every card state and grade across a clock change lands on the n-th calendar day',
    () async {
      final out = await _probe([
        '2026-03-28T23:30:00', // the evening before summer time
        '2026-10-25T00:30:00', // just after midnight on winter time day
      ]);
      for (var i = 0; i < 2; i++) {
        final review = DateTime.parse(_at(out, i)['review'] as String);
        final scheduled = _at(out, i)['otherStates'] as List;
        expect(scheduled, hasLength(6));
        for (final entry in scheduled.cast<Map<String, dynamic>>()) {
          // Calendar arithmetic in UTC, which has no clock change.
          final day = DateTime.utc(
            review.year,
            review.month,
            review.day + (entry['days'] as int),
            review.hour,
            review.minute,
          );
          expect(
            entry['scheduled'],
            day.toIso8601String().replaceFirst('Z', ''),
            reason: '$entry',
          );
        }
      }
    },
  );
}
