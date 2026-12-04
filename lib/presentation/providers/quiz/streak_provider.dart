import 'dart:async' show Timer;

import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/streak.dart';
import '../auth/auth_provider.dart';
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

/// The latest run of study days recorded on this device for an account, up
/// to a day, updated as sessions are recorded (offline too).
final _localStudyRunProvider = StreamProvider.autoDispose
    .family<({DateTime first, DateTime last})?, (String, DateTime)>(
      (ref, key) => ref
          .watch(appDatabaseProvider)
          .quizSessionDao
          .watchLatestStudyDayRun(key.$1, key.$2),
    );

/// The streak shown to the learner, computed on the device: the profile's
/// chain as the server last confirmed it, extended by the study days
/// recorded locally and not necessarily replayed yet. Decision of 4 December
/// 2026 (docs/decisions/2026-12-04-offline-streak.md).
final displayedStreakProvider = Provider.autoDispose<int>((ref) {
  final profile = ref.watch(
    currentUserProvider.select(
      (user) => user == null
          ? null
          : (user.id, user.currentStreak, user.lastStudyDate),
    ),
  );
  if (profile == null) return 0;
  final (userId, currentStreak, lastStudyDate) = profile;
  final today = ref.watch(currentStudyDayProvider);
  final localRun = ref
      .watch(_localStudyRunProvider((userId, today)))
      .valueOrNull;
  return displayedStreak(
    today: today,
    currentStreak: currentStreak,
    lastStudyDate: lastStudyDate,
    localStudyRun: localRun,
  );
});
