import 'dart:async' show Timer;

import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/streak.dart';
import '../profile/local_profile_provider.dart';
import '../lists/vocabulary_provider.dart';
import '../notifications/notification_provider.dart';

/// Today's civil date, read again at midnight and when the app comes back
/// to the foreground, so that a screen left open across the day change
/// shows the streak of the new day.
final currentStudyDayProvider = Provider.autoDispose<DateTime>((ref) {
  final now = ref.watch(notificationClockProvider)();
  final midnight = DateTime(now.year, now.month, now.day + 1);
  final timer = Timer(midnight.difference(now), ref.invalidateSelf);
  final resumed = AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(() {
    timer.cancel();
    resumed.dispose();
  });
  return civilDate(now);
});

/// The latest run of study days recorded on this device for an owner, up
/// to a day, updated as sessions are recorded (offline too).
final _localStudyRunProvider = StreamProvider.autoDispose
    .family<({DateTime first, DateTime last})?, (String, DateTime)>(
      (ref, key) => ref
          .watch(appDatabaseProvider)
          .quizSessionDao
          .watchLatestStudyDayRun(key.$1, key.$2),
    );

/// The streak shown to the learner, computed on the device from the study
/// days recorded locally for the local profile, and only from them: V1 keeps
/// no server chain (decision 3 of Thomas, 18 December 2026,
/// docs/plans/2026-12-18-local-identity.md; the server chain of the
/// [offline streak decision](docs/decisions/2026-12-04-offline-streak.md)
/// comes back with V2 accounts). The same days give the same streak after a
/// relaunch, with or without network (LIFE-05).
final displayedStreakProvider = Provider.autoDispose<int>((ref) {
  final ownerId = ref.watch(localOwnerIdProvider);
  if (ownerId == null) return 0;
  final today = ref.watch(currentStudyDayProvider);
  final localRun = ref
      .watch(_localStudyRunProvider((ownerId, today)))
      .valueOrNull;
  return displayedStreak(
    today: today,
    currentStreak: 0,
    localStudyRun: localRun,
  );
});

/// The longest streak ever reached, from the same local study days as
/// [displayedStreakProvider]: it stays after a break, and grows with the
/// current streak once that one is the longest (STRK-07). An error when the
/// days cannot be read.
final bestStreakProvider = StreamProvider.autoDispose<int>((ref) {
  final ownerId = ref.watch(localOwnerIdProvider);
  if (ownerId == null) return Stream.value(0);
  return ref
      .watch(appDatabaseProvider)
      .quizSessionDao
      .watchLongestStudyDayRun(ownerId, ref.watch(currentStudyDayProvider));
});
