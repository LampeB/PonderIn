import 'dart:async';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show listEquals, mapEquals, setEquals;
import '../../../../core/utils/due_day.dart';
import '../../../../domain/entities/variant_progress.dart';
import '../app_database.dart';
import '../sync_snapshot.dart';
import '../tables/variant_progress_table.dart';
import '../tables/word_variants_table.dart';
import 'vocabulary_list_dao.dart';

part 'progress_dao.g.dart';

enum SmartQuizPool { due, inProgress }

enum _ListQuizPool { due, newCards, scheduled }

typedef ListQuizCardRow = ({
  String variantId,
  VariantProgressTableData? progress,
});

// String.trim() uses the Unicode White_Space property plus the BOM. SQLite's
// default trim only strips ASCII spaces, so supply the quiz validator's set.
const _quizWhitespace =
    '\u0009\u000A\u000B\u000C\u000D\u0020\u0085\u00A0'
    '\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009'
    '\u200A\u2028\u2029\u202F\u205F\u3000\uFEFF';

typedef ListProgress = ({int known, int total, bool started});

/// A word of the pond: its text in the two languages of its list, null when
/// it has none, and the first review date of its cards.
typedef PondWord = ({
  String id,
  String listId,
  String listName,
  String? base,
  String? target,
  bool known,
  DateTime? nextReview,
});

typedef GrammarDrillRow = ({
  String word,
  String contextTags,
  String category,
  String listId,
});
typedef GrammarPrerequisiteRow = ({
  String listId,
  String token,
  String name,
  String sourceLang,
  int known,
  int total,
});

@DriftAccessor(tables: [VariantProgressTable, WordVariantsTable])
class ProgressDao extends DatabaseAccessor<AppDatabase>
    with _$ProgressDaoMixin {
  ProgressDao(super.db);

  Set<ResultSetImplementation> get _grammarTables => {
    variantProgressTable,
    wordVariantsTable,
    db.conceptsTable,
    db.vocabularyListsTable,
  };

  /// One target word per graduated concept, ordered by FSRS confidence.
  /// Any active variant can establish that the concept was learned.
  /// Resolve alternate forms in their existing storage order.
  Stream<List<GrammarDrillRow>> watchGrammarDrillWords(
    String userId,
    String targetLang,
  ) => _grammarDrillWords(userId, targetLang).watch().distinct(listEquals);

  Future<List<GrammarDrillRow>> getGrammarDrillWords(
    String userId,
    String targetLang,
  ) => _grammarDrillWords(userId, targetLang).get();

  Selectable<GrammarDrillRow> _grammarDrillWords(
    String userId,
    String targetLang,
  ) =>
      customSelect(
        '''
    SELECT target.word, target.context_tags, c.category, c.list_id
    FROM variant_progress p
    JOIN word_variants source ON source.id = p.variant_id
    JOIN concepts c ON c.id = source.concept_id
    JOIN vocabulary_lists l ON l.id = c.list_id
    JOIN word_variants target ON target.id = (
      SELECT w.id FROM word_variants w
      WHERE w.concept_id = c.id AND w.lang_code = ? AND w.is_deleted = 0
      ORDER BY w.rowid LIMIT 1
    )
    WHERE p.user_id = ? AND p.state IN ('review', 'relearning')
      AND l.owner_id = p.user_id AND l.is_deleted = 0 AND c.is_deleted = 0
      AND source.is_deleted = 0
      AND c.category IS NOT NULL
    GROUP BY c.id
    ORDER BY MAX(p.scheduled_days) DESC, c.id
    ''',
        variables: [Variable(targetLang), Variable(userId)],
        readsFrom: _grammarTables,
      ).map(
        (row) => (
          word: row.read<String>('word'),
          contextTags: row.read<String>('context_tags'),
          category: row.read<String>('category'),
          listId: row.read<String>('list_id'),
        ),
      );

  /// Counts each live concept once, for the account's exact catalog copies.
  /// Content changes can change the denominator even before a card is reviewed.
  Stream<List<GrammarPrerequisiteRow>> watchGrammarPrerequisites({
    required String userId,
    required String targetLang,
    required Set<String> tokens,
  }) {
    if (tokens.isEmpty) return Stream.value(const []);
    return _grammarPrerequisites(
      userId,
      targetLang,
      tokens,
    ).watch().distinct(listEquals);
  }

  Future<List<GrammarPrerequisiteRow>> getGrammarPrerequisites({
    required String userId,
    required String targetLang,
    required Set<String> tokens,
  }) {
    if (tokens.isEmpty) return Future.value(const []);
    return _grammarPrerequisites(userId, targetLang, tokens).get();
  }

  Selectable<GrammarPrerequisiteRow> _grammarPrerequisites(
    String userId,
    String targetLang,
    Set<String> tokens,
  ) {
    final tokenValues = tokens.map((_) => '(?)').join(', ');
    return customSelect(
      '''
      WITH tokens(value) AS (VALUES $tokenValues)
      SELECT l.id, tokens.value AS token, l.name, l.lang_a, COUNT(c.id) AS total,
        COUNT(CASE WHEN EXISTS (
          SELECT 1 FROM word_variants w
          WHERE w.concept_id = c.id AND w.is_deleted = 0
            AND EXISTS (
              SELECT 1 FROM variant_progress p
              WHERE p.user_id = l.owner_id AND p.variant_id = w.id
                AND p.state IN ('review', 'relearning')
            )
        ) THEN 1 END) AS known
      FROM vocabulary_lists l
      JOIN tokens ON l.seed_id = tokens.value || ':' || l.lang_a || '>' || l.lang_b
      LEFT JOIN concepts c ON c.list_id = l.id AND c.is_deleted = 0
      WHERE l.owner_id = ? AND l.lang_b = ? AND l.is_deleted = 0
      GROUP BY l.id
      ORDER BY l.updated_at DESC, l.rowid
      ''',
      variables: [
        ...tokens.map(Variable<String>.new),
        Variable(userId),
        Variable(targetLang),
      ],
      readsFrom: _grammarTables,
    ).map(
      (row) => (
        listId: row.read<String>('id'),
        token: row.read<String>('token'),
        name: row.read<String>('name'),
        sourceLang: row.read<String>('lang_a'),
        known: row.read<int>('known'),
        total: row.read<int>('total'),
      ),
    );
  }

  Stream<int> watchDueCount(String userId) {
    return _watchLiveDueCount(userId);
  }

  /// List IDs the user has STUDIED — i.e. has at least one progress row on any
  /// variant of any concept in the list (a card reviewed at least once). Powers
  /// the "currently studying" vs "not yet studied" split in quiz setup. One
  /// query across all lists instead of per-list stats.
  ///
  /// A WATCH, not a one-shot get: on a fresh device the login sync inserts the
  /// progress rows AFTER the quiz-setup screen first computes, and a future
  /// would stay empty until an app restart (field report 2026-07-19).
  Stream<Set<String>> watchStudiedListIds(String userId) {
    return customSelect(
      '''
      SELECT l.id AS list_id FROM vocabulary_lists l
      WHERE l.owner_id = ?
        AND EXISTS (SELECT 1 FROM variant_progress p WHERE p.user_id = ?)
        AND EXISTS (
          SELECT 1 FROM concepts c
          CROSS JOIN word_variants w ON w.concept_id = c.id
          CROSS JOIN variant_progress p ON p.variant_id = w.id
          WHERE c.list_id = l.id AND p.user_id = ?
        )
      ''',
      // Only the owner's lists: another owner's (dormant in V1) are never
      // read, even through a progress row left on one of its variants.
      variables: [Variable(userId), Variable(userId), Variable(userId)],
      readsFrom: {
        variantProgressTable,
        wordVariantsTable,
        db.conceptsTable,
        db.vocabularyListsTable,
      },
    ).watch().map((rows) => rows.map((r) => r.read<String>('list_id')).toSet());
  }

  /// Due-card count for a single language pair (both directions), so the quiz
  /// setup's "to study now" badge reflects the CHOSEN language instead of every
  /// language's due cards (generic-language-pairs epic). A watch so the badge
  /// fills in live when the login sync lands on a fresh device.
  Stream<int> watchDueCountForPair(
    String userId,
    String langA,
    String langB, {
    Duration refreshEvery = const Duration(minutes: 1),
  }) {
    final forward = QuizDirection(questionLang: langA, answerLang: langB);
    return watchSmartQuizCardCount(
      userId: userId,
      directions: [forward, forward.reversed],
      pool: SmartQuizPool.due,
      langA: langA,
      langB: langB,
      refreshEvery: refreshEvery,
    );
  }

  Stream<int> _watchLiveDueCount(
    String userId, {
    Duration refreshEvery = const Duration(minutes: 1),
  }) {
    Selectable<int> query(DateTime dueUntil) => customSelect(
      'SELECT COUNT(*) AS due FROM variant_progress p '
      'JOIN word_variants w ON w.id=p.variant_id '
      'JOIN concepts c ON c.id=w.concept_id '
      'JOIN vocabulary_lists l ON l.id=c.list_id '
      'WHERE p.user_id=? AND l.owner_id=? AND w.is_deleted=0 '
      'AND c.is_deleted=0 AND l.is_deleted=0 '
      'AND (p.next_review IS NULL OR p.next_review < ?)',
      variables: [
        Variable<String>(userId),
        Variable<String>(userId),
        Variable<DateTime>(dueUntil),
      ],
      readsFrom: {
        variantProgressTable,
        wordVariantsTable,
        db.conceptsTable,
        db.vocabularyListsTable,
      },
    ).map((row) => row.read<int>('due'));
    return _watchCount(query, refreshEvery: refreshEvery);
  }

  /// Watches the count built by [query] for the current start of tomorrow
  /// ([dueBefore], computed in Dart). With [refreshEvery], the count is also
  /// read again on that period without a database notification, and the
  /// watch moves to the new bound once the local day has changed.
  Stream<int> _watchCount(
    Selectable<int> Function(DateTime dueUntil) query, {
    Duration? refreshEvery,
  }) {
    if (refreshEvery == null) {
      return query(dueBefore(DateTime.now())).watchSingle().distinct();
    }
    late StreamController<int> controller;
    StreamSubscription<int>? subscription;
    Timer? refresh;
    late DateTime bound;
    void emit(int count) {
      if (!controller.isClosed) controller.add(count);
    }

    void watch() {
      bound = dueBefore(DateTime.now());
      unawaited(subscription?.cancel());
      subscription = query(
        bound,
      ).watchSingle().listen(emit, onError: controller.addError);
    }

    controller = StreamController<int>(
      onListen: () {
        watch();
        refresh = Timer.periodic(refreshEvery, (_) async {
          if (dueBefore(DateTime.now()) != bound) return watch();
          try {
            emit(await query(bound).getSingle());
          } catch (error, stack) {
            if (!controller.isClosed) controller.addError(error, stack);
          }
        });
      },
      onCancel: () async {
        refresh?.cancel();
        await subscription?.cancel();
      },
    );
    return controller.stream.distinct();
  }

  Future<List<VariantProgressTableData>> getDueAcrossLists({
    required String userId,
    required QuizDirection direction,
    String? langA,
    String? langB,
    int limit = 20,
  }) => _loadSmartCards(
    userId: userId,
    direction: direction,
    pool: SmartQuizPool.due,
    langA: langA,
    langB: langB,
    limit: limit,
  );

  Future<List<VariantProgressTableData>> getInProgressAcrossLists({
    required String userId,
    required QuizDirection direction,
    String? langA,
    String? langB,
    int limit = 20,
  }) => _loadSmartCards(
    userId: userId,
    direction: direction,
    pool: SmartQuizPool.inProgress,
    langA: langA,
    langB: langB,
    limit: limit,
  );

  Future<List<VariantProgressTableData>> _loadSmartCards({
    required String userId,
    required QuizDirection direction,
    required SmartQuizPool pool,
    required String? langA,
    required String? langB,
    required int limit,
  }) {
    final progress = variantProgressTable;
    final query =
        _smartCards(
            userId: userId,
            directions: [direction],
            pool: pool,
            langA: langA,
            langB: langB,
            countOnly: false,
            dueUntil: dueBefore(DateTime.now()),
          )
          ..orderBy([
            OrderingTerm.asc(progress.nextReview),
            OrderingTerm.asc(progress.reps),
          ])
          ..limit(limit);
    return query.map((row) => row.readTable(progress)).get();
  }

  Stream<int> watchSmartQuizCardCount({
    required String userId,
    required List<QuizDirection> directions,
    required SmartQuizPool pool,
    required String langA,
    required String langB,
    Duration refreshEvery = const Duration(minutes: 1),
  }) {
    final count = countAll();
    Selectable<int> query(DateTime dueUntil) => (_smartCards(
      userId: userId,
      directions: directions,
      pool: pool,
      langA: langA,
      langB: langB,
      countOnly: true,
      dueUntil: dueUntil,
    )..addColumns([count])).map((row) => row.read(count)!);
    return _watchCount(
      query,
      refreshEvery: pool == SmartQuizPool.due ? refreshEvery : null,
    );
  }

  JoinedSelectStatement _smartCards({
    required String userId,
    required List<QuizDirection> directions,
    required SmartQuizPool pool,
    required String? langA,
    required String? langB,
    required bool countOnly,
    required DateTime dueUntil,
  }) {
    final progress = variantProgressTable;
    final variants = wordVariantsTable;
    final joins = [
      innerJoin(
        variants,
        variants.id.equalsExp(progress.variantId),
        useColumns: false,
      ),
      ..._contentJoins(),
    ];
    final query = countOnly
        ? selectOnly(progress).join(joins)
        : select(progress).join(joins);
    final poolFilter = switch (pool) {
      SmartQuizPool.due =>
        progress.nextReview.isNull() |
            progress.nextReview.isSmallerThanValue(dueUntil),
      SmartQuizPool.inProgress => progress.state.equals('newCard').not(),
    };
    final playable = directions.fold<Expression<bool>>(
      const Constant(false),
      (any, direction) =>
          any |
          (progress.direction.equals(direction.name) &
              _playableDirection(direction)),
    );
    return query..where(
      progress.userId.equals(userId) &
          _liveContent(userId, langA: langA, langB: langB) &
          poolFilter &
          playable,
    );
  }

  /// Fill only the requested places, in one content and progression snapshot.
  /// With [toStudyOnly], the known words of the list are left out.
  Future<List<ListQuizCardRow>> getListQuizCards({
    required String userId,
    required String listId,
    required QuizDirection direction,
    String? langA,
    String? langB,
    required DateTime now,
    required int limit,
    required bool includeScheduled,
    bool toStudyOnly = false,
  }) => transaction(() async {
    if (limit < 0) throw ArgumentError.value(limit, 'limit');
    if (limit == 0) return const [];
    final progress = variantProgressTable;
    final variant = wordVariantsTable;
    final match =
        progress.variantId.equalsExp(variant.id) &
        progress.userId.equals(userId) &
        progress.direction.equals(direction.name);

    Future<List<ListQuizCardRow>> load(_ListQuizPool pool, int remaining) {
      final (predicate, orderBy) = switch (pool) {
        _ListQuizPool.due => (
          progress.nextReview.isNull() |
              progress.nextReview.isSmallerThanValue(dueBefore(now)),
          [
            OrderingTerm.asc(progress.nextReview),
            OrderingTerm.asc(progress.reps),
            OrderingTerm.asc(progress.rowId),
          ],
        ),
        _ListQuizPool.newCards => (
          progress.id.isNull(),
          [
            OrderingTerm.asc(db.conceptsTable.position.isNull()),
            OrderingTerm.asc(db.conceptsTable.position),
            OrderingTerm.asc(db.conceptsTable.rowId),
            OrderingTerm.asc(variant.rowId),
          ],
        ),
        _ListQuizPool.scheduled => (
          progress.nextReview.isBiggerOrEqualValue(dueBefore(now)),
          [
            OrderingTerm.asc(progress.nextReview),
            OrderingTerm.asc(progress.rowId),
          ],
        ),
      };
      final query =
          _listCards(
              userId: userId,
              listId: listId,
              directions: [direction],
              langA: langA,
              langB: langB,
              progressJoin: pool == _ListQuizPool.newCards
                  ? leftOuterJoin(progress, match, useColumns: false)
                  : innerJoin(progress, match, useColumns: true),
            )
            ..where(toStudyOnly ? predicate & _isKnown.not() : predicate)
            ..orderBy(orderBy)
            ..limit(remaining)
            ..addColumns([variant.id]);
      return query
          .map(
            (row) => (
              variantId: row.read(variant.id)!,
              progress: pool == _ListQuizPool.newCards
                  ? null
                  : row.readTable(progress),
            ),
          )
          .get();
    }

    final selected = await load(_ListQuizPool.due, limit);
    if (selected.length == limit) return selected;
    selected.addAll(
      await load(_ListQuizPool.newCards, limit - selected.length),
    );
    if (selected.length < limit && (includeScheduled || selected.isEmpty)) {
      selected.addAll(
        await load(_ListQuizPool.scheduled, limit - selected.length),
      );
    }
    return selected;
  });

  Stream<int> watchListQuizCardCount({
    required String userId,
    required String listId,
    required List<QuizDirection> directions,
    required String langA,
    required String langB,
  }) {
    final count = countAll();
    final query = _listCards(
      userId: userId,
      listId: listId,
      directions: directions,
      langA: langA,
      langB: langB,
    )..addColumns([count]);
    return query.map((row) => row.read(count)!).watchSingle().distinct();
  }

  JoinedSelectStatement _listCards({
    required String userId,
    required String listId,
    required List<QuizDirection> directions,
    String? langA,
    String? langB,
    Join? progressJoin,
  }) {
    final resolved = db.vocabularyListDao.starterIdExpression(
      StarterAliasKind.list,
      userId,
      listId,
    );
    final playable = directions.fold<Expression<bool>>(
      const Constant(false),
      (any, direction) => any | _playableDirection(direction),
    );
    return selectOnly(
      wordVariantsTable,
    ).join([..._contentJoins(), ?progressJoin])..where(
      db.vocabularyListsTable.id.equalsExp(resolved) &
          _liveContent(userId, langA: langA, langB: langB) &
          playable,
    );
  }

  List<Join> _contentJoins() => [
    innerJoin(
      db.conceptsTable,
      db.conceptsTable.id.equalsExp(wordVariantsTable.conceptId),
      useColumns: false,
    ),
    innerJoin(
      db.vocabularyListsTable,
      db.vocabularyListsTable.id.equalsExp(db.conceptsTable.listId),
      useColumns: false,
    ),
  ];

  Expression<bool> _liveContent(
    String ownerId, {
    String? langA,
    String? langB,
  }) {
    final lists = db.vocabularyListsTable;
    return lists.ownerId.equals(ownerId) &
        lists.isDeleted.equals(false) &
        db.conceptsTable.isDeleted.equals(false) &
        wordVariantsTable.isDeleted.equals(false) &
        (langA == null ? const Constant(true) : lists.langA.equals(langA)) &
        (langB == null ? const Constant(true) : lists.langB.equals(langB));
  }

  Expression<bool> _playableDirection(QuizDirection direction) {
    final answer = alias(wordVariantsTable, 'answer_variant');
    final alternatives = selectOnly(answer)
      ..addColumns([answer.id])
      ..where(
        answer.conceptId.equalsExp(wordVariantsTable.conceptId) &
            answer.langCode.equals(direction.answerLang) &
            answer.isDeleted.equals(false) &
            _hasQuizWord(answer.word),
      );
    return wordVariantsTable.langCode.equals(direction.questionLang) &
        _hasQuizWord(wordVariantsTable.word) &
        existsQuery(alternatives);
  }

  Expression<bool> _hasQuizWord(Expression<String> word) => const Constant('')
      .equalsExp(
        FunctionCallExpression<String>('trim', [
          word,
          const Constant(_quizWhitespace),
        ]),
      )
      .not();

  Future<VariantProgressTableData?> getByVariantAndDirection(
    String variantId,
    String direction, {
    String? userId,
  }) =>
      (select(variantProgressTable)..where(
            (t) =>
                t.variantId.equals(variantId) &
                t.direction.equals(direction) &
                (userId == null
                    ? const Constant(true)
                    : t.userId.equals(userId)),
          ))
          .getSingleOrNull();

  Future<int> upsert(VariantProgressTableCompanion companion) => transaction(
    () async {
      // Remote legacy UUIDs and deterministic new UUIDs identify the same card.
      // Reconcile by the business key before inserting its canonical snapshot.
      if (companion.userId.present &&
          companion.variantId.present &&
          companion.direction.present) {
        await (delete(variantProgressTable)..where(
              (t) =>
                  t.userId.equals(companion.userId.value) &
                  t.variantId.equals(companion.variantId.value) &
                  t.direction.equals(companion.direction.value) &
                  t.id.equals(companion.id.value).not(),
            ))
            .go();
      }
      return into(variantProgressTable).insertOnConflictUpdate(companion);
    },
  );

  Future<int> upsertLocal(VariantProgressTableCompanion companion) =>
      db.writeOutbound(companion.userId.value, () => upsert(companion));

  Future<Set<String>> getLiveVariantIds(
    String userId, {
    required Set<String> variantIds,
  }) async {
    final ids = variantIds.toList(growable: false);
    final live = <String>{};
    for (var offset = 0; offset < ids.length; offset += 400) {
      live.addAll(
        await _liveVariantIds(
          userId,
          variantIds: ids.skip(offset).take(400),
        ).get(),
      );
    }
    return live;
  }

  Future<bool> isLiveVariant(String userId, String variantId) async =>
      (await _liveVariantIds(userId, variantId: variantId).getSingleOrNull()) !=
      null;

  Selectable<String> _liveVariantIds(
    String userId, {
    String? variantId,
    Iterable<String>? variantIds,
  }) {
    final variants = wordVariantsTable;
    final concepts = db.conceptsTable;
    final lists = db.vocabularyListsTable;
    final query = selectOnly(variants)..addColumns([variants.id]);
    final joined =
        query.join([
          innerJoin(
            concepts,
            concepts.id.equalsExp(variants.conceptId),
            useColumns: false,
          ),
          innerJoin(
            lists,
            lists.id.equalsExp(concepts.listId),
            useColumns: false,
          ),
        ])..where(
          lists.ownerId.equals(userId) &
              lists.isDeleted.equals(false) &
              concepts.isDeleted.equals(false) &
              variants.isDeleted.equals(false),
        );
    if (variantId != null) joined.where(variants.id.equals(variantId));
    if (variantIds != null) joined.where(variants.id.isIn(variantIds));
    return joined.map((row) => row.read(variants.id)!);
  }

  Future<void> applyPulledProgress(List<VariantProgressTableData> rows) async {
    if (rows.isEmpty) return;
    final progress = variantProgressTable;
    await batch((batch) {
      for (final row in rows) {
        batch.insert(
          progress,
          row,
          onConflict: DoUpdate(
            (_) => row,
            target: [progress.userId, progress.variantId, progress.direction],
          ),
        );
      }
    });
  }

  Future<VariantProgressTableData?> getById(String id) => (select(
    variantProgressTable,
  )..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<Map<String, int>> getListStats({
    required String userId,
    required String listId,
    required DateTime now,
  }) {
    final concepts = db.conceptsTable;
    final lists = db.vocabularyListsTable;
    final variants = wordVariantsTable;
    final progress = variantProgressTable;
    final resolved = db.vocabularyListDao.starterIdExpression(
      StarterAliasKind.list,
      userId,
      listId,
    );
    final counts = {
      'total': concepts.id.count(distinct: true),
      'mastered': concepts.id.count(
        distinct: true,
        filter:
            progress.state.equals('review') &
            progress.scheduledDays.isBiggerOrEqualValue(kMasteryThresholdDays),
      ),
      'known': concepts.id.count(
        distinct: true,
        filter: progress.state.equals('learning').not(),
      ),
      'due': concepts.id.count(
        distinct: true,
        filter:
            progress.id.isNotNull() &
            (progress.nextReview.isNull() |
                progress.nextReview.isSmallerThanValue(dueBefore(now))),
      ),
    };
    final query =
        selectOnly(concepts).join([
            innerJoin(
              lists,
              lists.id.equalsExp(concepts.listId),
              useColumns: false,
            ),
            leftOuterJoin(
              variants,
              variants.conceptId.equalsExp(concepts.id) &
                  variants.isDeleted.equals(false),
              useColumns: false,
            ),
            leftOuterJoin(
              progress,
              progress.variantId.equalsExp(variants.id) &
                  progress.userId.equals(userId),
              useColumns: false,
            ),
          ])
          ..where(
            lists.id.equalsExp(resolved) &
                lists.ownerId.equals(userId) &
                lists.isDeleted.equals(false) &
                concepts.isDeleted.equals(false),
          )
          ..addColumns(counts.values);
    return query
        .map(
          (row) => counts.map((key, count) => MapEntry(key, row.read(count)!)),
        )
        .getSingle();
  }

  Future<int> deleteProgressForList({
    required String userId,
    required String listId,
    bool includeDeleted = false,
  }) {
    final variants = wordVariantsTable;
    final lists = db.vocabularyListsTable;
    // Canonical tombstones already name the stored list, including old
    // identities. Learner-facing resets can start from a saved alias.
    final resolved = includeDeleted
        ? Variable(listId)
        : db.vocabularyListDao.starterIdExpression(
            StarterAliasKind.list,
            userId,
            listId,
          );
    final candidates = selectOnly(variants).join(_contentJoins())
      ..addColumns([variants.id])
      ..where(lists.id.equalsExp(resolved));
    candidates.where(
      includeDeleted ? lists.ownerId.equals(userId) : _liveContent(userId),
    );
    return (delete(variantProgressTable)..where(
          (p) => p.userId.equals(userId) & p.variantId.isInQuery(candidates),
        ))
        .go();
  }

  /// Test tools only (docs/test-tools.md): deletes every progress row of this
  /// user, synced or not, so every word becomes a NEW card again.
  Future<int> deleteAllProgress({required String userId}) => (delete(
    variantProgressTable,
  )..where((t) => t.userId.equals(userId))).go();

  /// Deletes this user's progress for the given variants — the "reset list
  /// progress" action. Rows are deleted (not zeroed) so the words become
  /// genuinely NEW cards again for the due/new quiz logic.
  Future<int> deleteProgressForVariants({
    required String userId,
    required List<String> variantIds,
  }) => (delete(
    variantProgressTable,
  )..where((t) => t.userId.equals(userId) & t.variantId.isIn(variantIds))).go();

  Future<int> deleteProgressForConcept({
    required String userId,
    required String conceptId,
  }) {
    final variants = selectOnly(wordVariantsTable)
      ..addColumns([wordVariantsTable.id])
      ..where(wordVariantsTable.conceptId.equals(conceptId));
    return (delete(variantProgressTable)..where(
          (t) => t.userId.equals(userId) & t.variantId.isInQuery(variants),
        ))
        .go();
  }

  Future<List<VariantProgressTableData>> getUnsyncedProgress({
    String? userId,
  }) =>
      (select(variantProgressTable)..where(
            (t) =>
                t.isSynced.equals(false) &
                (userId == null
                    ? const Constant(true)
                    : t.userId.equals(userId)),
          ))
          .get();

  /// Returns all rows the user has mastered: FSRS review state with
  /// scheduledDays ≥ [minScheduledDays]. Ordered by scheduledDays descending
  /// so the most confidently-known words come first.
  Future<List<VariantProgressTableData>> getMasteredProgress({
    required String userId,
    int minScheduledDays = 21,
  }) =>
      (select(variantProgressTable)
            ..where(
              (t) =>
                  t.userId.equals(userId) &
                  t.state.equals('review') &
                  t.scheduledDays.isBiggerOrEqualValue(minScheduledDays),
            )
            ..orderBy([(t) => OrderingTerm.desc(t.scheduledDays)]))
          .get();

  /// Distinct live concepts with at least one mastered direction: one word
  /// known both ways counts once (V1-13). Same mastery rule as
  /// [getMasteredProgress], restricted to the user's live lists, concepts and
  /// variants like the list statistics.
  Future<int> countMasteredConcepts({
    required String userId,
    int minScheduledDays = kMasteryThresholdDays,
  }) => _masteredConcepts(userId, minScheduledDays).getSingle();

  /// [countMasteredConcepts], again after each change: a list reset or
  /// deleted while a screen shows the figure.
  Stream<int> watchMasteredConcepts(String userId) =>
      _masteredConcepts(userId, kMasteryThresholdDays).watchSingle();

  Selectable<int> _masteredConcepts(String userId, int minScheduledDays) =>
      customSelect(
        'SELECT COUNT(DISTINCT c.id) AS n FROM variant_progress p '
        'JOIN word_variants v ON v.id = p.variant_id AND v.is_deleted = 0 '
        'JOIN concepts c ON c.id = v.concept_id AND c.is_deleted = 0 '
        'JOIN vocabulary_lists l ON l.id = c.list_id AND l.is_deleted = 0 '
        'AND l.owner_id = p.user_id '
        "WHERE p.user_id = ? AND p.state = 'review' AND p.scheduled_days >= ?",
        variables: [Variable(userId), Variable(minScheduledDays)],
        readsFrom: {
          variantProgressTable,
          wordVariantsTable,
          db.conceptsTable,
          db.vocabularyListsTable,
        },
      ).map((row) => row.read<int>('n'));

  /// A word `c` of a list `l` is known: one of its cards left the learning
  /// phase, the bar that also opens the lessons (`list_mastery.dart`). A word
  /// known both ways counts once.
  static const _knownWord = '''
      EXISTS (
        SELECT 1 FROM word_variants v
        -- CROSS keeps this order: from the word to its own cards, never
        -- through every card studied.
        CROSS JOIN variant_progress p ON p.variant_id = v.id
        WHERE v.concept_id = c.id AND v.is_deleted = 0
          AND p.user_id = l.owner_id AND p.state IN ('review', 'relearning')
      )''';

  /// The same rule, for the words that a session reads.
  Expression<bool> get _isKnown => CustomExpression<bool>(
    _knownWord
        .replaceAll('c.id', 'concepts.id')
        .replaceAll('l.owner_id', 'vocabulary_lists.owner_id'),
  );

  /// The live words of one language pair, and those already known.
  Stream<({int known, int total})> watchKnownWords(
    String userId,
    String langA,
    String langB,
  ) =>
      customSelect(
            '''
    SELECT COUNT(*) AS total, COUNT(CASE WHEN $_knownWord THEN 1 END) AS known
    FROM concepts c
    JOIN vocabulary_lists l ON l.id = c.list_id
    WHERE c.is_deleted = 0 AND l.is_deleted = 0
      AND l.owner_id = ? AND l.lang_a = ? AND l.lang_b = ?
    ''',
            variables: [Variable(userId), Variable(langA), Variable(langB)],
            readsFrom: _grammarTables,
          )
          .watchSingle()
          .map(
            (row) =>
                (known: row.read<int>('known'), total: row.read<int>('total')),
          )
          .distinct();

  /// The same words one by one, list by list, in the order of each list.
  Stream<List<PondWord>> watchPondWords(
    String userId,
    String langA,
    String langB,
  ) {
    String wordIn(String lang) =>
        '''
      (SELECT v.word FROM word_variants v
       WHERE v.concept_id = c.id AND v.lang_code = $lang AND v.is_deleted = 0
       ORDER BY v.position, v.rowid LIMIT 1)''';
    return customSelect(
          '''
    SELECT c.id, c.list_id, l.name AS list_name, $_knownWord AS known,
      ${wordIn('l.lang_a')} AS base, ${wordIn('l.lang_b')} AS target,
      (SELECT MIN(p.next_review) FROM word_variants v
       CROSS JOIN variant_progress p ON p.variant_id = v.id
       WHERE v.concept_id = c.id AND v.is_deleted = 0
         AND p.user_id = l.owner_id) AS next_review
    FROM concepts c
    JOIN vocabulary_lists l ON l.id = c.list_id
    WHERE c.is_deleted = 0 AND l.is_deleted = 0
      AND l.owner_id = ? AND l.lang_a = ? AND l.lang_b = ?
    ORDER BY l.created_at, l.rowid,
      c.position IS NULL, c.position, c.created_at, c.rowid
    ''',
          variables: [Variable(userId), Variable(langA), Variable(langB)],
          readsFrom: _grammarTables,
        )
        .watch()
        .map(
          (rows) => [
            for (final row in rows)
              (
                id: row.read<String>('id'),
                listId: row.read<String>('list_id'),
                listName: row.read<String>('list_name'),
                base: row.readNullable<String>('base'),
                target: row.readNullable<String>('target'),
                known: row.read<bool>('known'),
                nextReview: row.readNullable<DateTime>('next_review'),
              ),
          ],
        )
        .distinct(listEquals);
  }

  /// The live lists of [userId], by id, with their words and those already
  /// known. A list is started once one of its cards was graded.
  Stream<Map<String, ListProgress>> watchListProgress(String userId) =>
      customSelect(
            '''
    SELECT l.id, COUNT(c.id) AS total,
      COUNT(CASE WHEN $_knownWord THEN 1 END) AS known,
      COUNT(CASE WHEN EXISTS (
        SELECT 1 FROM word_variants v
        CROSS JOIN variant_progress p ON p.variant_id = v.id
        WHERE v.concept_id = c.id AND v.is_deleted = 0
          AND p.user_id = l.owner_id
      ) THEN 1 END) AS started
    FROM vocabulary_lists l
    LEFT JOIN concepts c ON c.list_id = l.id AND c.is_deleted = 0
    WHERE l.is_deleted = 0 AND l.owner_id = ?
    GROUP BY l.id
    ''',
            variables: [Variable(userId)],
            readsFrom: _grammarTables,
          )
          .watch()
          .map(
            (rows) => {
              for (final row in rows)
                row.read<String>('id'): (
                  known: row.read<int>('known'),
                  total: row.read<int>('total'),
                  started: row.read<int>('started') > 0,
                ),
            },
          )
          .distinct(mapEquals);

  /// The ids of the known words of one list.
  Stream<Set<String>> watchKnownConcepts(String userId, String listId) =>
      customSelect(
            '''
    SELECT c.id FROM concepts c
    JOIN vocabulary_lists l ON l.id = c.list_id
    WHERE c.is_deleted = 0 AND l.is_deleted = 0
      AND l.owner_id = ? AND l.id = ? AND $_knownWord
    ''',
            variables: [Variable(userId), Variable(listId)],
            readsFrom: _grammarTables,
          )
          .watch()
          .map((rows) => {for (final row in rows) row.read<String>('id')})
          .distinct(setEquals);

  Future<int> markProgressSynced(List<String> ids) =>
      (update(variantProgressTable)..where((t) => t.id.isIn(ids))).write(
        const VariantProgressTableCompanion(isSynced: Value(true)),
      );

  Future<int> acknowledge(VariantProgressTableData row) =>
      acknowledgeSyncSnapshot(this, variantProgressTable, row);
}
