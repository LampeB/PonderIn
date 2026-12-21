import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/errors/failure.dart';
import '../../../data/datasources/local/app_database.dart';
import '../../../data/datasources/local/daos/quiz_session_dao.dart';
import '../../../domain/entities/quiz_session.dart';
import 'quiz_provider.dart';
import '../profile/local_profile_provider.dart';
import '../lists/vocabulary_provider.dart' show appDatabaseProvider;

// ── DAO provider ──────────────────────────────────────────────────────────────

final quizSessionDaoProvider = Provider<QuizSessionDao>(
  (ref) => ref.watch(appDatabaseProvider).quizSessionDao,
);

// ── Totals over the whole history ────────────────────────────────────────────

final statsTotalsProvider =
    FutureProvider.autoDispose<({int sessions, int cards})>((ref) async {
      final userId = ref.watch(localOwnerIdProvider) ?? '';
      if (userId.isEmpty) return (sessions: 0, cards: 0);
      return ref.read(quizSessionDaoProvider).getTotals(userId);
    });

// ── Words mastered now ───────────────────────────────────────────────────────

/// Counted in the word progress each time the screen opens: a session's
/// summary would keep counting the words of a list reset or deleted since
/// (STAT-03). Null when the count cannot be read.
final masteredWordsProvider = FutureProvider.autoDispose<int?>((ref) async {
  final userId = ref.watch(localOwnerIdProvider) ?? '';
  if (userId.isEmpty) return 0;
  final count = await ref
      .read(progressRepositoryProvider)
      .countMasteredWords(userId);
  return count.valueOrNull;
});

// ── Lists studied most recently ──────────────────────────────────────────────

/// List ids by most recent session, for « Reprendre » on the home screen.
final recentlyStudiedListIdsProvider = StreamProvider.autoDispose<List<String>>(
  (ref) {
    final userId = ref.watch(localOwnerIdProvider) ?? '';
    if (userId.isEmpty) return Stream.value(const []);
    return ref
        .watch(quizSessionDaoProvider)
        .watchRecentlyStudiedListIds(userId);
  },
);

/// [lists] with the most recently studied first; lists never studied keep
/// their order after them. Without study history the order is unchanged.
List<T> orderByRecentStudy<T>(
  Iterable<T> lists,
  String Function(T) idOf,
  List<String>? recentIds,
) {
  final items = lists.toList();
  if (recentIds == null || recentIds.isEmpty) return items;
  final rank = {for (final (i, id) in recentIds.indexed) id: i};
  final indexed = items.indexed.toList()
    ..sort((a, b) {
      final ra = rank[idOf(a.$2)] ?? recentIds.length;
      final rb = rank[idOf(b.$2)] ?? recentIds.length;
      return ra != rb ? ra.compareTo(rb) : a.$1.compareTo(b.$1);
    });
  return [for (final (_, item) in indexed) item];
}

// ── Session list for history screen ──────────────────────────────────────────

final quizHistoryProvider = FutureProvider.autoDispose<List<QuizSession>>((
  ref,
) async {
  final userId = ref.watch(localOwnerIdProvider) ?? '';
  if (userId.isEmpty) return [];
  final rows = await ref.read(quizSessionDaoProvider).getSessionsByUser(userId);
  return rows.map(_rowToSession).toList();
});

// ── Mastered-over-time data for the line chart ────────────────────────────────

final masteredOverTimeProvider =
    FutureProvider.autoDispose<List<(DateTime, int)>>((ref) async {
      final userId = ref.watch(localOwnerIdProvider) ?? '';
      if (userId.isEmpty) return [];
      final rows = await ref
          .read(quizSessionDaoProvider)
          .getMasteredOverTime(userId);
      return rows.map((r) => (r.completedAt, r.masteredWordCount)).toList();
    });

// ── Helpers ───────────────────────────────────────────────────────────────────

QuizSession _rowToSession(QuizSessionsTableData r) => QuizSession(
  id: r.id,
  userId: r.userId,
  listId: r.listId,
  listName: r.listName,
  mode: QuizMode.values.firstWhere(
    (m) => m.name == r.mode,
    orElse: () => QuizMode.voice,
  ),
  direction: QuizDirectionChoice.values.firstWhere(
    (d) => d.name == r.direction,
    orElse: () => QuizDirectionChoice.frToKo,
  ),
  cardCount: r.cardCount,
  correctCount: r.correctCount,
  durationSeconds: r.durationSeconds,
  masteredWordCount: r.masteredWordCount,
  completedAt: r.completedAt,
);
