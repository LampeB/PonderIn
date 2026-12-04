// Daily-streak arithmetic shared by auth and social updates, testable without
// hitting Supabase.

/// Represents a calendar day without DST or time zone conversions.
DateTime civilDate(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day);

/// The latest chain of study days known on this device: the profile's chain
/// as the server last confirmed it, joined with the latest run of local study
/// days (recorded offline too, and replayed to the server later). Days after
/// [today] are ignored. Null when neither side has a chain.
({DateTime first, DateTime last})? latestStudyChain({
  required DateTime today,
  required int currentStreak,
  DateTime? lastStudyDate,
  ({DateTime first, DateTime last})? localStudyRun,
}) {
  final day = civilDate(today);
  var last = lastStudyDate == null ? null : civilDate(lastStudyDate);
  var first = last != null && currentStreak > 0
      ? last.subtract(Duration(days: currentStreak - 1))
      : null;
  if (first == null || last!.isAfter(day)) {
    first = null;
    last = null;
  }
  if (localStudyRun != null) {
    final firstLocal = civilDate(localStudyRun.first);
    final lastLocal = civilDate(localStudyRun.last);
    if (!lastLocal.isAfter(day) && !firstLocal.isAfter(lastLocal)) {
      if (last == null || first == null) {
        first = firstLocal;
        last = lastLocal;
      } else if (!firstLocal.isAfter(last.add(const Duration(days: 1))) &&
          !first.isAfter(lastLocal.add(const Duration(days: 1)))) {
        if (firstLocal.isBefore(first)) first = firstLocal;
        if (lastLocal.isAfter(last)) last = lastLocal;
      } else if (lastLocal.isAfter(last)) {
        first = firstLocal;
        last = lastLocal;
      }
    }
  }
  return first == null || last == null ? null : (first: first, last: last);
}

int _length(({DateTime first, DateTime last}) chain) =>
    chain.last.difference(chain.first).inDays + 1;

/// The existing chain that today's study could still preserve. Local civil
/// dates can extend an older remote profile before their replay is confirmed.
int streakToProtect({
  required DateTime today,
  required int currentStreak,
  DateTime? lastStudyDate,
  ({DateTime first, DateTime last})? localStudyRun,
}) {
  final chain = latestStudyChain(
    today: today,
    currentStreak: currentStreak,
    lastStudyDate: lastStudyDate,
    localStudyRun: localStudyRun,
  );
  return chain != null &&
          chain.last == civilDate(today).subtract(const Duration(days: 1))
      ? _length(chain)
      : 0;
}

/// The streak the learner sees on [today]: the latest chain while it is
/// still alive (last studied today or yesterday), 0 once a day was missed.
/// Computed on the device, so a study day counts at once, offline too; the
/// server's figure catches up when the day is replayed.
int displayedStreak({
  required DateTime today,
  required int currentStreak,
  DateTime? lastStudyDate,
  ({DateTime first, DateTime last})? localStudyRun,
}) {
  final day = civilDate(today);
  // A profile dated after today (a trip west across time zones, a clock
  // behind) keeps the length the server confirmed, as if studied today.
  final confirmed =
      lastStudyDate != null && civilDate(lastStudyDate).isAfter(day)
      ? day
      : lastStudyDate;
  final chain = latestStudyChain(
    today: today,
    currentStreak: currentStreak,
    lastStudyDate: confirmed,
    localStudyRun: localStudyRun,
  );
  return chain != null &&
          !chain.last.isBefore(day.subtract(const Duration(days: 1)))
      ? _length(chain)
      : 0;
}

/// Outcome of a streak recomputation.
class StreakUpdate {
  const StreakUpdate({required this.streak, required this.alreadyCountedToday});

  final int streak;

  /// True when the user already studied today — the caller should skip the write.
  final bool alreadyCountedToday;
}

/// Recomputes the streak for a study session happening on [today].
///
/// - Studied again the same day → unchanged, [StreakUpdate.alreadyCountedToday].
/// - Last study was yesterday → streak grows by one (kept the chain).
/// - Any older gap, or first ever study → streak resets to one.
///
/// [lastStudyDate] and [today] may carry a time component; only the calendar day
/// is compared.
StreakUpdate computeStreak({
  required DateTime today,
  DateTime? lastStudyDate,
  required int currentStreak,
}) {
  // Civil dates use UTC only as a zone-free calendar representation. A local
  // day can span 23 or 25 hours at a daylight-saving transition.
  final todayDate = civilDate(today);

  if (lastStudyDate == null) {
    return const StreakUpdate(streak: 1, alreadyCountedToday: false);
  }

  final lastDay = civilDate(lastStudyDate);
  if (lastDay == todayDate) {
    return StreakUpdate(streak: currentStreak, alreadyCountedToday: true);
  }

  final yesterday = todayDate.subtract(const Duration(days: 1));
  return StreakUpdate(
    streak: lastDay == yesterday ? currentStreak + 1 : 1,
    alreadyCountedToday: false,
  );
}
