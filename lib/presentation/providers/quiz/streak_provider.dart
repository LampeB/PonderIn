import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/streak.dart';
import '../auth/auth_provider.dart';
import '../lists/vocabulary_provider.dart';
import '../notifications/notification_provider.dart';

/// The latest run of study days recorded on this device for an account, up
/// to today, updated as sessions are recorded (offline too).
final _localStudyRunProvider = StreamProvider.autoDispose
    .family<({DateTime first, DateTime last})?, String>((ref, userId) {
      final today = civilDate(ref.read(notificationClockProvider)());
      return ref
          .watch(appDatabaseProvider)
          .quizSessionDao
          .watchLatestStudyDayRun(userId, today);
    });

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
  final localRun = ref.watch(_localStudyRunProvider(userId)).valueOrNull;
  return displayedStreak(
    today: ref.read(notificationClockProvider)(),
    currentStreak: currentStreak,
    lastStudyDate: lastStudyDate,
    localStudyRun: localRun,
  );
});
