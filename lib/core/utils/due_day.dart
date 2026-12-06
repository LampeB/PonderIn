/// A card is due from the start of the local day of its review date
/// (decision of 4 December 2026, docs/decisions/2026-12-04-word-forms-edits-and-due-day.md):
/// every card scheduled before the start of tomorrow is due now.
DateTime dueBefore(DateTime now) => DateTime(now.year, now.month, now.day + 1);

/// [dueBefore] computed by SQLite at each read, in Unix seconds, for the
/// cross-list due cards and their counters (one-off loads too). A watched
/// count moves to the new day at its next periodic read after midnight
/// (`refreshEvery` in the progress DAO), without a database write.
const dueBeforeSql =
    "CAST(strftime('%s','now','localtime','start of day','+1 day','utc') "
    'AS INTEGER)';
