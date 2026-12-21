import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/domain/entities/app_user.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import 'package:ponderin/presentation/providers/notifications/notification_provider.dart';
import 'package:ponderin/services/notifications/notification_service.dart';
import '../../helpers/local_owner.dart';

class _Reminders implements NotificationService {
  final warnings = <(int, String?)>[];
  int cancelled = 0;
  int daily = 0;
  bool exactAllowed = true;
  @override
  Future<bool> exactAlarmsAllowed() async => exactAllowed;
  bool failNextCancel = false;
  @override
  Future<void> scheduleStreakWarning(int streakDays, {Locale? locale}) async =>
      warnings.add((streakDays, locale?.languageCode));
  @override
  Future<void> cancelStreakWarning() async {
    cancelled++;
    if (failNextCancel) {
      failNextCancel = false;
      throw StateError('temporary native cancellation failure');
    }
  }

  @override
  Future<void> cancelDailyReminder() async {}
  @override
  Future<void> scheduleDailyReminder({
    int hour = 9,
    int minute = 0,
    Locale? locale,
  }) async => daily++;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final monday = DateTime(2026, 11, 30, 10);
  final friday = DateTime(2026, 11, 27);
  final sunday = DateTime(2026, 11, 29);
  setUp(
    () => SharedPreferences.setMockInitialValues({
      'notif_daily_enabled': false,
      'notif_streak_enabled': true,
    }),
  );

  test(
    'a locally completed day retries a failed native cancellation',
    () async {
      final reminders = _Reminders()..failNextCancel = true;
      final container = ProviderContainer(
        overrides: [
          notificationServiceProvider.overrideWithValue(reminders),
          notificationClockProvider.overrideWithValue(() => monday),
          ...signedInAs(
            AppUser(
              id: 'u',
              email: '',
              username: 'u',
              createdAt: friday,
              currentStreak: 1,
              lastStudyDate: sunday,
            ),
          ),
        ],
      );
      try {
        container.read(localStudyDayProvider('u').notifier).state = monday;
        final provider = authenticatedRemindersProvider(const Locale('fr'));
        final listener = container.listen(provider, (_, _) {});
        await expectLater(container.read(provider.future), throwsStateError);
        expect(reminders.cancelled, 1);
        container.invalidate(provider);
        await container.read(provider.future);
        expect(reminders.cancelled, 2);
        expect(reminders.warnings, isEmpty);
        listener.close();
      } finally {
        container.dispose();
      }
    },
  );

  Future<void> runScenario(
    ({
      String label,
      DateTime? last,
      int streak,
      List<String> dates,
      bool ack,
      int expected,
    })
    scenario,
  ) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final reminders = _Reminders();
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        notificationServiceProvider.overrideWithValue(reminders),
        notificationClockProvider.overrideWithValue(() => monday),
        ...signedInAs(
          AppUser(
            id: 'u',
            email: '',
            username: 'u',
            createdAt: friday,
            currentStreak: scenario.streak,
            lastStudyDate: scenario.last,
          ),
        ),
      ],
    );
    try {
      for (final day in scenario.dates) {
        await db
            .into(db.quizStudyDaysTable)
            .insert(
              QuizStudyDaysTableCompanion.insert(
                userId: 'u',
                studyDate: day,
                isSynced: Value(scenario.ack),
              ),
            );
      }
      // Other-account and future dates must not protect this account today.
      for (final (owner, day) in [('v', '2026-11-30'), ('u', '2026-12-01')]) {
        await db
            .into(db.quizStudyDaysTable)
            .insert(
              QuizStudyDaysTableCompanion.insert(userId: owner, studyDate: day),
            );
      }
      // A legacy instant is not a preserved civil day.
      await db
          .into(db.quizSessionsTable)
          .insert(
            QuizSessionsTableCompanion.insert(
              id: 'legacy',
              userId: 'u',
              listName: 'old',
              mode: 'typing',
              direction: 'frToKo',
              cardCount: 1,
              correctCount: 1,
              durationSeconds: 1,
              masteredWordCount: 0,
              completedAt: sunday,
            ),
          );
      for (final locale in ['fr', 'en', 'ko']) {
        final provider = authenticatedRemindersProvider(Locale(locale));
        final listener = container.listen(provider, (_, _) {});
        await container.read(provider.future);
        if (scenario.expected == 0) {
          expect(reminders.warnings, isEmpty);
          expect(reminders.cancelled, greaterThan(0));
        } else {
          expect(reminders.warnings.last, (scenario.expected, locale));
        }
        listener.close();
      }
    } finally {
      container.dispose();
      await db.close();
    }
  }

  // REM-06 and REM-13: a streak not studied today arms its warning, in the
  // interface language (the service sets it for 20:00 and writes its text,
  // notification_schedule_test). In V1 the streak is the run of local study
  // days of the local profile (decision 3 of the local identity page).
  test('a streak not studied today arms its warning in each language', () {
    return runScenario((
      label: '',
      last: null,
      streak: 0,
      dates: const [
        '2026-11-25',
        '2026-11-26',
        '2026-11-27',
        '2026-11-28',
        '2026-11-29',
      ],
      ack: false,
      expected: 5,
    ));
  });

  // REM-19: allowed, neither reminder stays approximate; refused, Android has
  // cancelled the exact ones and both come back approximate.
  for (final allowed in [true, false]) {
    test('exact alarms ${allowed ? 'allowed' : 'refused'} since the last '
        'check: both reminders are armed again', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      await db
          .into(db.quizStudyDaysTable)
          .insert(
            QuizStudyDaysTableCompanion.insert(
              userId: 'u',
              studyDate: '2026-11-29',
            ),
          );
      final reminders = _Reminders()..exactAllowed = !allowed;
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          notificationServiceProvider.overrideWithValue(reminders),
          notificationClockProvider.overrideWithValue(() => monday),
          ...signedInAs(
            AppUser(id: 'u', email: '', username: 'u', createdAt: friday),
          ),
        ],
      );
      addTearDown(container.dispose);
      final provider = authenticatedRemindersProvider(const Locale('en'));
      container.listen(provider, (_, _) {});
      await container.read(provider.future);
      expect(reminders.warnings, [(1, 'en')]);
      expect(await container.read(exactAlarmsAllowedProvider.future), !allowed);
      final daily = reminders.daily;

      reminders.exactAllowed = allowed;
      container.invalidate(exactAlarmsAllowedProvider);
      expect(await container.read(exactAlarmsAllowedProvider.future), allowed);
      await pumpEventQueue();
      await container.read(provider.future);

      expect(reminders.daily, daily + 1);
      expect(reminders.warnings, [(1, 'en'), (1, 'en')]);
    });
  }

  // REM-08: no streak, or one that expired, arms no warning.
  test('no streak or an expired one arms no warning', () async {
    await runScenario((
      label: '',
      last: null,
      streak: 0,
      dates: const <String>[],
      ack: false,
      expected: 0,
    ));
    await runScenario((
      label: '',
      last: null,
      streak: 0,
      dates: const ['2026-11-26', '2026-11-27'],
      ack: false,
      expected: 0,
    ));
  });

  for (final scenario in [
    (
      label: 'a server streak is ignored without local days (V1)',
      last: sunday,
      streak: 5,
      dates: <String>[],
      ack: false,
      expected: 0,
    ),
    (
      label: 'a local weekend run is protected',
      last: null,
      streak: 0,
      dates: ['2026-11-28', '2026-11-29'],
      ack: false,
      expected: 2,
    ),
    (
      label: 'synced days count like pending ones',
      last: null,
      streak: 0,
      dates: ['2026-11-28', '2026-11-29'],
      ack: true,
      expected: 2,
    ),
    (
      label: 'a stale server chain does not lengthen the local run',
      last: friday,
      streak: 5,
      dates: ['2026-11-28', '2026-11-29'],
      ack: false,
      expected: 2,
    ),
    (
      label: 'missing Saturday starts a new chain',
      last: null,
      streak: 0,
      dates: ['2026-11-26', '2026-11-27', '2026-11-29'],
      ack: false,
      expected: 1,
    ),
    (
      label: 'today already studied',
      last: null,
      streak: 0,
      dates: ['2026-11-29', '2026-11-30'],
      ack: false,
      expected: 0,
    ),
    (
      label: 'pending first study protects a one-day chain',
      last: null,
      streak: 0,
      dates: ['2026-11-29'],
      ack: false,
      expected: 1,
    ),
  ]) {
    test(scenario.label, () => runScenario(scenario));
  }

  test('civil run query covers long chains with two endpoints', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    try {
      await db.batch((batch) {
        for (var n = 1; n <= 1500; n++) {
          final day = DateTime.utc(2026, 11, 30).subtract(Duration(days: n));
          batch.insert(
            db.quizStudyDaysTable,
            QuizStudyDaysTableCompanion.insert(
              userId: 'u',
              studyDate: day.toIso8601String().split('T').first,
            ),
          );
        }
      });
      final run = await db.quizSessionDao.latestStudyDayRun('u', monday);
      expect(run!.last, sunday);
      expect(run.last.difference(run.first).inDays, 1499);
      expect(
        await db.quizSessionDao.latestStudyDayRun('nobody', monday),
        isNull,
      );
    } finally {
      await db.close();
    }
  });
}
