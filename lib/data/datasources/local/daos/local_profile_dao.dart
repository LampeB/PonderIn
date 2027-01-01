import 'package:drift/drift.dart';
import '../app_database.dart';
import '../tables/local_profile_table.dart';

part 'local_profile_dao.g.dart';

/// Where the local profile's id came from.
enum LocalProfileSource {
  /// A random id created on this install: no earlier data was found.
  created('new'),

  /// The id of an owner whose rows were already in the database, adopted at
  /// the first V1 launch. No row is rewritten.
  takenOver('taken_over');

  const LocalProfileSource(this.value);

  /// The value stored in `local_profile.source`.
  final String value;
}

/// An owner id as logs and the test tools may show it: its first 8
/// characters, never the whole id.
String shortOwnerId(String ownerId) =>
    ownerId.length <= 8 ? ownerId : '${ownerId.substring(0, 8)}…';

/// What one owner holds in the database, counted without reading any content
/// (no list name, no word, no e-mail): step 1 of the takeover.
class OwnerInventory {
  const OwnerInventory({
    required this.ownerId,
    required this.listsByOrigin,
    required this.words,
    required this.progressRows,
    required this.reviewEvents,
    required this.lastActivity,
  });

  final String ownerId;

  /// Lists not deleted, by origin (`user`, `starter`, `premium`).
  final Map<String, int> listsByOrigin;

  /// Words (concepts) not deleted, in the owner's lists not deleted.
  final int words;
  final int progressRows;
  final int reviewEvents;

  /// The most recent date written for this owner in any table.
  final DateTime? lastActivity;

  /// The owner id as logs may show it: its first 8 characters.
  String get shortId => shortOwnerId(ownerId);

  @override
  String toString() =>
      'owner $shortId: lists $listsByOrigin, words $words, '
      'progress $progressRows, reviews $reviewEvents, '
      'last activity ${lastActivity?.toIso8601String() ?? 'none'}';
}

/// The local identity of V1 (docs/plans/2026-12-18-local-identity.md): one
/// profile row, created at the first launch, never rewritten afterwards.
@DriftAccessor(tables: [LocalProfileTable])
class LocalProfileDao extends DatabaseAccessor<AppDatabase>
    with _$LocalProfileDaoMixin {
  LocalProfileDao(super.db);

  /// The profile of this install, or null before the first V1 launch.
  Future<LocalProfileTableData?> current() =>
      (select(localProfileTable)
            ..orderBy([(t) => OrderingTerm.asc(t.createdAt)])
            ..limit(1))
          .getSingleOrNull();

  /// Returns the profile, creating it when the table is empty.
  ///
  /// In one transaction: counts what each owner holds ([inventory]), picks
  /// the owner to take over ([chooseOwner]) and writes the profile with that
  /// id, or with [newId] when no owner has any row. An interruption before
  /// the commit leaves no profile, and the next call starts again; once the
  /// profile exists, this only reads it. No data row and no owner-keyed
  /// metadata entry is read for content, rewritten or deleted.
  ///
  /// [lastSessionOwner] is the user id of the last signed-in session still
  /// stored on the device, if any. [onInventory] receives the counts and the
  /// chosen owner, for the log.
  Future<LocalProfileTableData> ensureProfile({
    required String? lastSessionOwner,
    required String Function() newId,
    required DateTime now,
    void Function(List<OwnerInventory> owners, String? chosen)? onInventory,
  }) => transaction(() async {
    final existing = await current();
    if (existing != null) return existing;
    final owners = await inventory();
    final chosen = chooseOwner(owners, lastSessionOwner: lastSessionOwner);
    onInventory?.call(owners, chosen);
    final profile = LocalProfileTableData(
      id: chosen ?? newId(),
      createdAt: now,
      source:
          (chosen == null
                  ? LocalProfileSource.created
                  : LocalProfileSource.takenOver)
              .value,
      linkedAccountId: null,
    );
    await into(localProfileTable).insert(profile);
    return profile;
  });

  /// The owner a first V1 launch takes over (decision 2 of Thomas, 18
  /// December 2026): the owner of the last signed-in session when it still
  /// owns rows, otherwise the owner with the most recent activity. Null when
  /// no owner has any row. An empty owner value is never an owner.
  static String? chooseOwner(
    List<OwnerInventory> owners, {
    required String? lastSessionOwner,
  }) {
    final candidates = [
      for (final owner in owners)
        if (owner.ownerId.isNotEmpty) owner,
    ];
    if (candidates.isEmpty) return null;
    if (lastSessionOwner != null &&
        candidates.any((owner) => owner.ownerId == lastSessionOwner)) {
      return lastSessionOwner;
    }
    candidates.sort((a, b) {
      final byActivity = (b.lastActivity?.millisecondsSinceEpoch ?? -1)
          .compareTo(a.lastActivity?.millisecondsSinceEpoch ?? -1);
      return byActivity != 0 ? byActivity : a.ownerId.compareTo(b.ownerId);
    });
    return candidates.first.ownerId;
  }

  /// Whether [owner] has done anything here: an answer given, a session
  /// finished, a list of their own, deleted or not. The starter lists alone do
  /// not count.
  Future<bool> hasOwnData(String owner) async {
    final row = await customSelect(
      'SELECT EXISTS(SELECT 1 FROM vocabulary_lists '
      "WHERE owner_id = ?1 AND origin = 'user') "
      'OR EXISTS(SELECT 1 FROM review_events WHERE user_id = ?1) '
      'OR EXISTS(SELECT 1 FROM variant_progress WHERE user_id = ?1) '
      'OR EXISTS(SELECT 1 FROM grammar_progress WHERE user_id = ?1) '
      'OR EXISTS(SELECT 1 FROM quiz_sessions WHERE user_id = ?1) AS found',
      variables: [Variable.withString(owner)],
    ).getSingle();
    return row.read<bool>('found');
  }

  /// Counts, for each distinct owner value, what it holds: lists by origin,
  /// words, progress rows, review events and its most recent activity date.
  Future<List<OwnerInventory>> inventory() async {
    final lists = <String, Map<String, int>>{};
    final words = <String, int>{};
    final progress = <String, int>{};
    final reviews = <String, int>{};
    final activity = <String, DateTime>{};
    final owners = <String>{};

    void active(String owner, DateTime? at) {
      owners.add(owner);
      if (at == null) return;
      final known = activity[owner];
      if (known == null || at.isAfter(known)) activity[owner] = at;
    }

    Future<List<QueryRow>> rows(String sql) => customSelect(sql).get();

    // Drift stores DateTime columns as Unix seconds (INTEGER); a raw MAX()
    // returns that integer, decoded here explicitly.
    DateTime? instant(QueryRow row, String column) {
      final seconds = row.readNullable<int>(column);
      return seconds == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
    }

    for (final row in await rows(
      'SELECT owner_id AS owner, origin, '
      'SUM(CASE WHEN is_deleted = 0 THEN 1 ELSE 0 END) AS live, '
      'MAX(updated_at) AS at '
      'FROM vocabulary_lists GROUP BY owner_id, origin',
    )) {
      final owner = row.read<String>('owner');
      active(owner, instant(row, 'at'));
      final live = row.read<int>('live');
      if (live > 0) {
        (lists[owner] ??= {})[row.read<String>('origin')] = live;
      }
    }
    for (final row in await rows(
      'SELECT l.owner_id AS owner, COUNT(*) AS n FROM concepts c '
      'JOIN vocabulary_lists l ON l.id = c.list_id '
      'WHERE c.is_deleted = 0 AND l.is_deleted = 0 GROUP BY l.owner_id',
    )) {
      words[row.read<String>('owner')] = row.read<int>('n');
    }
    // Editing a word only touches its concept or variant row: their dates
    // count for the owner of their list, deleted rows included.
    for (final row in await rows(
      'SELECT l.owner_id AS owner, MAX(c.updated_at) AS at FROM concepts c '
      'JOIN vocabulary_lists l ON l.id = c.list_id GROUP BY l.owner_id',
    )) {
      active(row.read<String>('owner'), instant(row, 'at'));
    }
    for (final row in await rows(
      'SELECT l.owner_id AS owner, MAX(w.updated_at) AS at '
      'FROM word_variants w JOIN concepts c ON c.id = w.concept_id '
      'JOIN vocabulary_lists l ON l.id = c.list_id GROUP BY l.owner_id',
    )) {
      active(row.read<String>('owner'), instant(row, 'at'));
    }
    for (final (table, at, counts) in [
      ('variant_progress', 'updated_at', progress),
      ('review_events', 'created_at', reviews),
      ('quiz_sessions', 'completed_at', null),
      ('grammar_progress', 'updated_at', null),
    ]) {
      for (final row in await rows(
        'SELECT user_id AS owner, COUNT(*) AS n, MAX($at) AS at '
        'FROM $table GROUP BY user_id',
      )) {
        final owner = row.read<String>('owner');
        active(owner, instant(row, 'at'));
        counts?[owner] = row.read<int>('n');
      }
    }
    for (final row in await rows(
      'SELECT user_id AS owner, MAX(study_date) AS day '
      'FROM quiz_study_days GROUP BY user_id',
    )) {
      final day = DateTime.tryParse(row.read<String>('day'));
      active(row.read<String>('owner'), day);
    }

    return [
      for (final owner in owners.toList()..sort())
        OwnerInventory(
          ownerId: owner,
          listsByOrigin: lists[owner] ?? const {},
          words: words[owner] ?? 0,
          progressRows: progress[owner] ?? 0,
          reviewEvents: reviews[owner] ?? 0,
          lastActivity: activity[owner],
        ),
    ];
  }
}
