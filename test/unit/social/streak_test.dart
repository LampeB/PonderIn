import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:vocab_kr/core/utils/streak.dart';

/// Daily-streak day-boundary rules (extracted from the social datasource's
/// updateStreak). Pure → host-testable without Supabase.
void main() {
  setUpAll(tzdata.initializeTimeZones);
  test('warning unions overlapping civil ranges by both endpoints', () {
    final today = DateTime(2026, 11, 30);
    final sunday = DateTime(2026, 11, 29);
    for (final scenario in [
      (remoteDays: 1, first: 28, last: 29, expected: 2),
      (remoteDays: 2, first: 26, last: 28, expected: 4),
      (remoteDays: 5, first: 28, last: 29, expected: 5),
      (remoteDays: 1, first: 27, last: 28, expected: 3),
      (remoteDays: 1, first: 26, last: 27, expected: 1),
      (remoteDays: 1, first: 29, last: 30, expected: 0),
    ]) {
      expect(
        streakToProtect(
          today: today,
          currentStreak: scenario.remoteDays,
          lastStudyDate: sunday,
          localStudyRun: (
            first: DateTime(2026, 11, scenario.first),
            last: DateTime(2026, 11, scenario.last),
          ),
        ),
        scenario.expected,
        reason: '$scenario',
      );
    }
  });
  test('a warning protects only a civil chain ending yesterday', () {
    final monday = DateTime(2026, 11, 30, 10);
    final friday = DateTime(2026, 11, 27);
    final saturday = DateTime(2026, 11, 28);
    final sunday = DateTime(2026, 11, 29);
    expect(
      streakToProtect(today: monday, currentStreak: 5, lastStudyDate: sunday),
      5,
    );
    expect(
      streakToProtect(today: monday, currentStreak: 5, lastStudyDate: friday),
      0,
    );
    expect(streakToProtect(today: monday, currentStreak: 5), 0);
    expect(
      streakToProtect(today: monday, currentStreak: 5, lastStudyDate: monday),
      0,
    );
    expect(
      streakToProtect(
        today: monday,
        currentStreak: 5,
        lastStudyDate: friday,
        localStudyRun: (first: saturday, last: sunday),
      ),
      7,
    );
    expect(
      streakToProtect(
        today: monday,
        currentStreak: 5,
        lastStudyDate: friday,
        localStudyRun: (first: sunday, last: sunday),
      ),
      1,
    );
    expect(
      streakToProtect(
        today: monday,
        currentStreak: 5,
        lastStudyDate: friday,
        localStudyRun: (first: saturday, last: saturday),
      ),
      0,
    );
    expect(
      streakToProtect(
        today: monday,
        currentStreak: 0,
        localStudyRun: (first: sunday, last: sunday),
      ),
      1,
    );
    expect(
      streakToProtect(
        today: monday,
        currentStreak: 5,
        lastStudyDate: friday,
        localStudyRun: (first: saturday, last: monday),
      ),
      0,
    );
    for (final date in [(2026, 3, 30), (2026, 10, 26)]) {
      final paris = tz.getLocation('Europe/Paris');
      final today = tz.TZDateTime(paris, date.$1, date.$2, date.$3);
      final yesterday = tz.TZDateTime(paris, date.$1, date.$2, date.$3 - 1);
      expect(
        streakToProtect(
          today: today,
          currentStreak: 5,
          lastStudyDate: yesterday,
        ),
        5,
      );
    }
  });
  group('computeStreak', () {
    for (final date in [(2026, 3, 30), (2026, 10, 26)]) {
      test('Paris civil yesterday survives DST at $date', () {
        final paris = tz.getLocation('Europe/Paris');
        final today = tz.TZDateTime(paris, date.$1, date.$2, date.$3);
        final last = tz.TZDateTime(paris, date.$1, date.$2, date.$3 - 1);
        // The autumn pair has 25 hours between civil midnights.
        if (date.$2 == 10) {
          expect(today.difference(last), const Duration(hours: 25));
        }
        final result = computeStreak(
          today: today,
          lastStudyDate: last,
          currentStreak: 5,
        );
        expect(result.streak, 6);
        expect(result.alreadyCountedToday, isFalse);
      });
    }
    test('first ever study → streak 1', () {
      final u = computeStreak(
        today: DateTime(2026, 7, 2),
        lastStudyDate: null,
        currentStreak: 0,
      );
      expect(u.streak, 1);
      expect(u.alreadyCountedToday, isFalse);
    });

    test('already studied today → unchanged and flagged, ignoring time', () {
      final u = computeStreak(
        today: DateTime(2026, 7, 2, 22, 0),
        lastStudyDate: DateTime(2026, 7, 2, 8, 0),
        currentStreak: 5,
      );
      expect(u.streak, 5);
      expect(u.alreadyCountedToday, isTrue);
    });

    test('studied yesterday → streak grows by one', () {
      final u = computeStreak(
        today: DateTime(2026, 7, 2),
        lastStudyDate: DateTime(2026, 7, 1),
        currentStreak: 5,
      );
      expect(u.streak, 6);
      expect(u.alreadyCountedToday, isFalse);
    });

    test('a two-day gap resets the streak to 1', () {
      final u = computeStreak(
        today: DateTime(2026, 7, 2),
        lastStudyDate: DateTime(2026, 6, 30),
        currentStreak: 12,
      );
      expect(u.streak, 1);
    });

    test('yesterday across a month boundary still counts as consecutive', () {
      final u = computeStreak(
        today: DateTime(2026, 8, 1),
        lastStudyDate: DateTime(2026, 7, 31),
        currentStreak: 9,
      );
      expect(u.streak, 10);
    });
  });

  group('displayed streak', () {
    final today = DateTime(2026, 12, 4, 21, 30);
    ({DateTime first, DateTime last}) local(int first, int last) =>
        (first: DateTime(2026, 12, first), last: DateTime(2026, 12, last));

    test('no study anywhere shows 0, a first local day shows 1', () {
      expect(displayedStreak(today: today, currentStreak: 0), 0);
      expect(
        displayedStreak(
          today: today,
          currentStreak: 0,
          localStudyRun: local(4, 4),
        ),
        1,
      );
    });

    test('a local day today extends the chain the server confirmed '
        'yesterday', () {
      expect(
        displayedStreak(
          today: today,
          currentStreak: 5,
          lastStudyDate: DateTime(2026, 12, 3),
          localStudyRun: local(4, 4),
        ),
        6,
      );
    });

    test('a chain last studied yesterday is still shown, an older one '
        'is lost', () {
      expect(
        displayedStreak(
          today: today,
          currentStreak: 5,
          lastStudyDate: DateTime(2026, 12, 3),
        ),
        5,
      );
      expect(
        displayedStreak(
          today: today,
          currentStreak: 5,
          lastStudyDate: DateTime(2026, 12, 2),
        ),
        0,
      );
    });

    test('after a missed day, studying today restarts at 1', () {
      expect(
        displayedStreak(
          today: today,
          currentStreak: 5,
          lastStudyDate: DateTime(2026, 12, 1),
          localStudyRun: local(4, 4),
        ),
        1,
      );
    });

    test('days the server already counted are not counted twice', () {
      expect(
        displayedStreak(
          today: today,
          currentStreak: 6,
          lastStudyDate: DateTime(2026, 12, 4),
          localStudyRun: local(2, 4),
        ),
        6,
      );
    });

    test('several offline days join the server chain', () {
      expect(
        displayedStreak(
          today: today,
          currentStreak: 3,
          lastStudyDate: DateTime(2026, 12, 1),
          localStudyRun: local(2, 4),
        ),
        6,
      );
    });

    test('a profile dated after today keeps the confirmed streak', () {
      expect(
        displayedStreak(
          today: today,
          currentStreak: 5,
          lastStudyDate: DateTime(2026, 12, 5),
        ),
        5,
      );
    });
  });
}
