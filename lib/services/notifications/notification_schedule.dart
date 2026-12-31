import 'package:timezone/timezone.dart' as tz;

/// The next occurrence of [hour]:[minute] at or after [now]. If today's slot has
/// already passed, rolls to the same time tomorrow.
tz.TZDateTime nextDailyReminder(tz.TZDateTime now, int hour, int minute) {
  final slotToday = tz.TZDateTime(
    now.location,
    now.year,
    now.month,
    now.day,
    hour,
    minute,
  );
  return slotToday.isBefore(now)
      ? tz.TZDateTime(
          now.location,
          now.year,
          now.month,
          now.day + 1,
          hour,
          minute,
        )
      : slotToday;
}

/// The hour of the "streak at risk" warning.
const streakWarningHour = 20;

/// When to fire the "streak at risk" warning, or null to skip. Skipped when the
/// user has no streak ([streakDays] <= 0) or the cutoff ([hour]:00, default 8 PM)
/// has already passed today — no point warning about a streak after the deadline.
tz.TZDateTime? streakWarningSlot(
  tz.TZDateTime now,
  int streakDays, {
  int hour = streakWarningHour,
}) {
  if (streakDays <= 0) return null;
  final warning = tz.TZDateTime(
    now.location,
    now.year,
    now.month,
    now.day,
    hour,
  );
  return warning.isBefore(now) ? null : warning;
}

/// When the "test notification" fires: one minute after [now], on the real
/// clock, so 09:59:30 gives 10:00:30 and 23:59:30 gives 00:00:30 the next day
/// (M11: the minute used to wrap without moving the hour).
tz.TZDateTime testNotificationSlot(tz.TZDateTime now) =>
    now.add(const Duration(minutes: 1));
