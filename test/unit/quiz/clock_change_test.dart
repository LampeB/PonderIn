// SRS-10: a clock change (summer or winter time) and the card graded "good"
// the day before. The rule and the date it computes run in a child process
// whose time zone is Europe/Paris (see the probe), since a process reads its
// zone once. On Linux and macOS the TZ variable chooses the zone; on Windows
// it is ignored, and the probe runs in the machine's own zone, which must
// then change its clocks too (the test says so rather than passing).
//
// Known defect (V1-26): a "good" grade adds 24 hours, not one calendar day,
// so around a clock change the card lands a day late (spring) or the same
// day (autumn). These tests record today's behaviour; V1-26 inverts them.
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
    'graded late the evening before summer time, a card comes back a day late (defect V1-26)',
    () async {
      final review = _at(await _probe(['2026-03-28T23:30:00']), 0);
      // The 23-hour day: 24 hours later is already the day after next.
      expect(review['scheduled'], '2026-03-30T00:30:00.000');
      expect(review['dueNextDay'], isFalse);
    },
  );

  test(
    'graded just after midnight on winter time day, a card is due the same day (defect V1-26)',
    () async {
      final review = _at(await _probe(['2026-10-25T00:30:00']), 0);
      // The 25-hour day: 24 hours later is still the same day.
      expect(review['scheduled'], '2026-10-25T23:30:00.000');
      expect(review['dueSameDay'], isTrue);
    },
  );
}
