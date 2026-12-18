import 'package:drift/drift.dart';

/// The V1 local identity: one row per install, the owner of every list and
/// every progress row the app reads (docs/plans/2026-12-18-local-identity.md).
/// It lives in the same file as the data, so the profile and the rows it owns
/// are written in one transaction.
class LocalProfileTable extends Table {
  @override
  String get tableName => 'local_profile';

  /// The owner value written in `owner_id` and every `user_id` column.
  TextColumn get id => text()();
  DateTimeColumn get createdAt => dateTime().named('created_at')();

  /// `new` (random id created on this install) or `taken_over` (the id of
  /// the existing owner adopted at the first V1 launch).
  TextColumn get source => text()();

  /// The V2 account this profile is linked to. Always null in V1.
  TextColumn get linkedAccountId =>
      text().named('linked_account_id').nullable()();

  @override
  Set<Column> get primaryKey => {id};
}
