import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/domain/entities/app_user.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import 'package:ponderin/presentation/providers/notifications/notification_provider.dart';
import 'package:ponderin/presentation/providers/quiz/streak_provider.dart';
import '../../helpers/local_owner.dart';

void main() {
  testWidgets('a screen left open across midnight counts the new day', (
    tester,
  ) async {
    var now = DateTime(2026, 12, 4, 23, 50);
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => tester.runAsync(db.close));
    final user = AppUser(
      id: 'learner',
      email: 'learner@example.test',
      username: 'learner',
      createdAt: DateTime(2026),
    );

    Future<void> study(String day) async {
      await tester.runAsync(
        () => db
            .into(db.quizStudyDaysTable)
            .insert(
              QuizStudyDaysTableCompanion.insert(
                userId: 'learner',
                studyDate: day,
              ),
            ),
      );
    }

    Future<void> settle() async {
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump();
      }
    }

    // V1: the streak is the run of local study days (four up to yesterday).
    for (final day in [
      '2026-11-30',
      '2026-12-01',
      '2026-12-02',
      '2026-12-03',
    ]) {
      await study(day);
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          ...signedInAs(user),
          notificationClockProvider.overrideWithValue(() => now),
        ],
        child: Consumer(
          builder: (context, ref, _) => Text(
            '${ref.watch(displayedStreakProvider)}',
            textDirection: TextDirection.ltr,
          ),
        ),
      ),
    );
    await settle();
    expect(find.text('4'), findsOneWidget);

    await study('2026-12-04');
    await settle();
    expect(find.text('5'), findsOneWidget);

    // Midnight passes with the screen still open, then a session that day.
    now = DateTime(2026, 12, 5, 0, 10);
    await tester.pump(const Duration(minutes: 20));
    await study('2026-12-05');
    // A day after today (recorded in a time zone further east) does not
    // hide the days up to today.
    await study('2026-12-06');
    await settle();
    expect(find.text('6'), findsOneWidget);

    // Days later, still open: the chain is lost.
    now = DateTime(2026, 12, 8, 0, 10);
    await tester.pump(const Duration(days: 3));
    await settle();
    expect(find.text('0'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    // Drift closes the watched query on a short timer.
    await tester.pump(const Duration(seconds: 1));
  });
}
