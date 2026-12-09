/// A card is due from the start of the local day of its review date
/// (decision of 4 December 2026, docs/decisions/2026-12-04-word-forms-edits-and-due-day.md):
/// every card scheduled before the start of tomorrow is due now.
///
/// Always computed in Dart and passed to SQL as a value: SQLite's
/// `'localtime'` modifier is not reliable everywhere (the SQLite shipped with
/// Windows answers NULL to it, so no card was ever due in tests run there).
DateTime dueBefore(DateTime now) => DateTime(now.year, now.month, now.day + 1);
