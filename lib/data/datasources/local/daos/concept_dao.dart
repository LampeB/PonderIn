import 'package:drift/drift.dart';
import '../app_database.dart';
import '../sync_snapshot.dart';
import '../tables/concepts_table.dart';
import '../tables/word_variants_table.dart';
import 'vocabulary_list_dao.dart';

part 'concept_dao.g.dart';

typedef ListWordRow = ({
  ConceptsTableData concept,
  List<WordVariantsTableData> variants,
});

@DriftAccessor(tables: [ConceptsTable, WordVariantsTable])
class ConceptDao extends DatabaseAccessor<AppDatabase> with _$ConceptDaoMixin {
  ConceptDao(super.db);

  SimpleSelectStatement<$ConceptsTableTable, ConceptsTableData> _conceptsByList(
    String listId, {
    String? ownerId,
    bool includeDeleted = false,
  }) {
    final query = select(conceptsTable)
      ..orderBy([
        (t) => OrderingTerm.asc(t.position.isNull()),
        (t) => OrderingTerm.asc(t.position),
        (t) => OrderingTerm.asc(t.createdAt),
        (t) => OrderingTerm.asc(t.rowId),
      ]);
    if (!includeDeleted) query.where((t) => t.isDeleted.equals(false));
    if (ownerId == null) {
      query.where((t) => t.listId.equals(listId));
    } else {
      query.where((t) => _belongsToLiveList(t.listId, listId, ownerId));
    }
    return query;
  }

  Stream<List<ConceptsTableData>> watchByList(
    String listId, {
    String? ownerId,
  }) => _conceptsByList(listId, ownerId: ownerId).watch();

  Expression<bool> _belongsToLiveList(
    Expression<String> conceptListId,
    String listId,
    String ownerId,
  ) {
    final lists = db.vocabularyListsTable;
    final resolved = db.vocabularyListDao.starterIdExpression(
      StarterAliasKind.list,
      ownerId,
      listId,
    );
    final ownedList = selectOnly(lists)
      ..addColumns([lists.id])
      ..where(
        lists.id.equalsExp(resolved) &
            lists.ownerId.equals(ownerId) &
            lists.isDeleted.equals(false),
      );
    return conceptListId.isInQuery(ownedList);
  }

  /// One reactive query supplies the rows and variants of the active list.
  Stream<List<ListWordRow>> watchListWords(
    String listId, {
    required String ownerId,
  }) => _listWords(listId, ownerId: ownerId).watch().map(_groupListWords);

  Future<List<ListWordRow>> getListWordsForExport(
    String listId, {
    required String ownerId,
  }) async => _groupListWords(
    await _listWords(listId, ownerId: ownerId, forExport: true).get(),
  );

  Selectable<TypedResult> _listWords(
    String listId, {
    required String ownerId,
    bool forExport = false,
  }) {
    final concepts = conceptsTable;
    final variants = wordVariantsTable;
    return select(concepts).join([
        leftOuterJoin(
          variants,
          variants.conceptId.equalsExp(concepts.id) &
              variants.isDeleted.equals(false),
        ),
      ])
      ..where(
        concepts.isDeleted.equals(false) &
            _belongsToLiveList(concepts.listId, listId, ownerId),
      )
      ..orderBy([
        OrderingTerm.asc(concepts.position.isNull()),
        OrderingTerm.asc(concepts.position),
        OrderingTerm.asc(concepts.createdAt),
        OrderingTerm.asc(concepts.rowId),
        OrderingTerm.asc(variants.position),
        // The export's previous per-concept query visits the
        // (concept_id, lang_code) index before sorting by position.
        if (forExport) OrderingTerm.asc(variants.langCode),
        OrderingTerm.asc(variants.rowId),
      ]);
  }

  List<ListWordRow> _groupListWords(List<TypedResult> rows) {
    final words = <ConceptsTableData, List<WordVariantsTableData>>{};
    for (final row in rows) {
      final concept = row.readTable(conceptsTable);
      final siblings = words.putIfAbsent(concept, () => []);
      if (row.readTableOrNull(wordVariantsTable) case final variant?) {
        siblings.add(variant);
      }
    }
    return [
      for (final entry in words.entries)
        (concept: entry.key, variants: entry.value),
    ];
  }

  Future<ConceptsTableData?> getById(String id) =>
      (select(conceptsTable)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<List<ConceptsTableData>> getConceptsByIds(List<String> ids) => (select(
    conceptsTable,
  )..where((t) => t.id.isIn(ids) & t.isDeleted.equals(false))).get();

  Future<List<WordVariantsTableData>> getVariantsByIds(List<String> ids) =>
      (select(
        wordVariantsTable,
      )..where((t) => t.id.isIn(ids) & t.isDeleted.equals(false))).get();

  /// Every live word, in any language, of the live lists of [ownerId].
  Future<List<WordVariantsTableData>> getWordsOfOwner(String ownerId) {
    final variants = wordVariantsTable;
    final concepts = conceptsTable;
    final lists = db.vocabularyListsTable;
    final query =
        select(variants).join([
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
          variants.isDeleted.equals(false) &
              concepts.isDeleted.equals(false) &
              lists.isDeleted.equals(false) &
              lists.ownerId.equals(ownerId),
        );
    return query.map((row) => row.readTable(variants)).get();
  }

  /// Gives the words of [listId] the order of [conceptIds]. A word that is not
  /// named keeps its place among the others, or stays last. The order is not
  /// sent to the account server: the rows do not become pending.
  Future<void> reorder(String listId, List<String> conceptIds) =>
      batch((batch) {
        for (final (place, id) in conceptIds.indexed) {
          batch.update(
            conceptsTable,
            ConceptsTableCompanion(position: Value(place)),
            where: (t) => t.id.equals(id) & t.listId.equals(listId),
          );
        }
      });

  Future<int> upsert(ConceptsTableCompanion companion) =>
      into(conceptsTable).insertOnConflictUpdate(companion);

  Future<int> softDelete(String id) =>
      (update(conceptsTable)..where((t) => t.id.equals(id))).write(
        ConceptsTableCompanion(
          isDeleted: const Value(true),
          isSynced: const Value(false),
          updatedAt: Value(DateTime.now()),
        ),
      );

  Future<List<ConceptsTableData>> getConceptsByList(
    String listId, {
    int? limit,
    bool includeDeleted = false,
  }) {
    final query = _conceptsByList(listId, includeDeleted: includeDeleted);
    if (limit != null) query.limit(limit);
    return query.get();
  }

  SimpleSelectStatement<$WordVariantsTableTable, WordVariantsTableData>
  _variantsByConcept(
    String conceptId, {
    String? ownerId,
    bool includeDeleted = false,
  }) {
    final query = select(wordVariantsTable)
      ..orderBy([(t) => OrderingTerm.asc(t.position)]);
    if (!includeDeleted) query.where((t) => t.isDeleted.equals(false));
    if (ownerId == null) {
      query.where((t) => t.conceptId.equals(conceptId));
    } else {
      final lists = db.vocabularyListsTable;
      final concepts = conceptsTable;
      final resolved = db.vocabularyListDao.starterIdExpression(
        StarterAliasKind.concept,
        ownerId,
        conceptId,
      );
      final ownedConcept =
          (selectOnly(concepts)..addColumns([concepts.id])).join([
            innerJoin(
              lists,
              lists.id.equalsExp(concepts.listId),
              useColumns: false,
            ),
          ])..where(
            concepts.id.equalsExp(resolved) &
                concepts.isDeleted.equals(false) &
                lists.ownerId.equals(ownerId) &
                lists.isDeleted.equals(false),
          );
      query.where((t) => t.conceptId.isInQuery(ownedConcept));
    }
    return query;
  }

  Future<List<WordVariantsTableData>> getVariantsByConcept(
    String conceptId, {
    String? ownerId,
    bool includeDeleted = false,
  }) => _variantsByConcept(
    conceptId,
    ownerId: ownerId,
    includeDeleted: includeDeleted,
  ).get();

  Stream<List<WordVariantsTableData>> watchVariantsByConcept(
    String conceptId, {
    String? ownerId,
  }) => _variantsByConcept(conceptId, ownerId: ownerId).watch();

  Future<List<WordVariantsTableData>> getVariantsByConceptIds(
    List<String> conceptIds,
    String langCode, {
    bool firstPerConcept = false,
  }) {
    final variants = wordVariantsTable;
    final query = select(variants)
      ..where(
        (t) =>
            t.conceptId.isIn(conceptIds) &
            t.langCode.equals(langCode) &
            t.isDeleted.equals(false),
      );
    if (firstPerConcept) {
      final preferred = alias(variants, 'preferred_variant');
      final preferredIds = selectOnly(preferred)
        ..addColumns([preferred.id])
        ..where(
          preferred.conceptId.equalsExp(variants.conceptId) &
              preferred.langCode.equals(langCode) &
              preferred.isDeleted.equals(false),
        )
        ..orderBy([
          OrderingTerm.asc(preferred.position),
          OrderingTerm.asc(preferred.rowId),
        ])
        ..limit(1);
      query.where(
        (t) => t.id.equalsExp(subqueryExpression<String>(preferredIds)),
      );
    }
    return query.get();
  }

  Future<WordVariantsTableData?> getVariantById(String id) => (select(
    wordVariantsTable,
  )..where((t) => t.id.equals(id))).getSingleOrNull();

  /// Apply the rendered content's path without creating an outbound edit.
  /// The comparison and ancestor liveness check belong to the same write.
  Future<int> applyProvisionedAudio({
    required String variantId,
    required String? ownerId,
    required String word,
    required String langCode,
    required String path,
  }) {
    final lists = db.vocabularyListsTable;
    final liveConcepts = selectOnly(conceptsTable)
      ..addColumns([conceptsTable.id]);
    final live =
        liveConcepts.join([
          innerJoin(
            lists,
            lists.id.equalsExp(conceptsTable.listId),
            useColumns: false,
          ),
        ])..where(
          conceptsTable.isDeleted.equals(false) & lists.isDeleted.equals(false),
        );
    if (ownerId != null) live.where(lists.ownerId.equals(ownerId));

    return (update(wordVariantsTable)..where(
          (t) =>
              t.id.equals(variantId) &
              t.word.equals(word) &
              t.langCode.equals(langCode) &
              t.isDeleted.equals(false) &
              t.conceptId.isInQuery(live) &
              (t.audioPath.isNull() | t.audioPath.equals(path).not()),
        ))
        .write(WordVariantsTableCompanion(audioPath: Value(path)));
  }

  Future<int> upsertVariant(WordVariantsTableCompanion companion) =>
      into(wordVariantsTable).insertOnConflictUpdate(companion);

  Future<int> softDeleteVariant(String id) =>
      (update(wordVariantsTable)..where((t) => t.id.equals(id))).write(
        WordVariantsTableCompanion(
          isDeleted: const Value(true),
          isSynced: const Value(false),
          updatedAt: Value(DateTime.now()),
        ),
      );

  /// Retro-tags a pre-catalog concept with its registry seed id
  /// (legacy adoption — see StarterSeeder).
  Future<int> stampSeedId(String conceptId, String seedId) =>
      (update(conceptsTable)..where((t) => t.id.equals(conceptId))).write(
        ConceptsTableCompanion(
          seedId: Value(seedId),
          isSynced: const Value(false),
          updatedAt: Value(DateTime.now()),
        ),
      );

  Future<int> countByList(String listId) async {
    final count = countAll();
    final query = selectOnly(conceptsTable)
      ..addColumns([count])
      ..where(
        conceptsTable.listId.equals(listId) &
            conceptsTable.isDeleted.equals(false),
      );
    final row = await query.getSingle();
    return row.read(count) ?? 0;
  }

  // Acknowledged descendants are evidence for lists persisted by an older app
  // version which had not yet recorded established starter identities.
  Future<bool> hasSyncedContents(String listId) => customSelect(
    'SELECT EXISTS (SELECT 1 FROM concepts c WHERE c.list_id = ? '
    'AND (c.is_synced = 1 OR EXISTS (SELECT 1 FROM word_variants w '
    'WHERE w.concept_id = c.id AND w.is_synced = 1))) AS synced',
    variables: [Variable(listId)],
  ).map((row) => row.read<bool>('synced')).getSingle();

  /// Resolve candidate variants through their local parent keys, including
  /// tombstones that still carry review references.
  Future<Map<String, String>> getListIdsByVariant(
    Set<String> variantIds,
  ) async {
    final ids = variantIds.toList();
    final result = <String, String>{};
    final variants = wordVariantsTable;
    final concepts = conceptsTable;
    for (var offset = 0; offset < ids.length; offset += 400) {
      final batch = ids.sublist(offset, (offset + 400).clamp(0, ids.length));
      final query =
          (selectOnly(variants)..addColumns([variants.id, concepts.listId]))
              .join([crossJoin(concepts, useColumns: false)])
            ..where(
              variants.id.isIn(batch) &
                  concepts.id.equalsExp(variants.conceptId),
            );
      for (final row in await query.get()) {
        result[row.read(variants.id)!] = row.read(concepts.listId)!;
      }
    }
    return result;
  }

  Future<void> refreshListWordCount(String listId) async {
    await db.vocabularyListDao.refreshWordCount(
      listId,
      await countByList(listId),
    );
  }

  // ── Push-sync support (the isSynced flags are the outbound queue) ──────────

  Future<List<ConceptsTableData>> getUnsyncedConcepts({
    String? ownerId,
    String? listId,
  }) {
    final pending =
        conceptsTable.isSynced.equals(false) &
        (listId == null
            ? const Constant(true)
            : conceptsTable.listId.equals(listId));
    if (ownerId == null) {
      return (select(conceptsTable)..where((_) => pending)).get();
    }
    final query = select(conceptsTable).join([
      innerJoin(
        db.vocabularyListsTable,
        db.vocabularyListsTable.id.equalsExp(conceptsTable.listId),
      ),
    ])..where(pending);
    query.where(db.vocabularyListsTable.ownerId.equals(ownerId));
    return query.map((row) => row.readTable(conceptsTable)).get();
  }

  Future<List<WordVariantsTableData>> getUnsyncedVariants({
    String? ownerId,
    String? listId,
  }) {
    if (ownerId == null && listId == null) {
      return (select(
        wordVariantsTable,
      )..where((t) => t.isSynced.equals(false))).get();
    }
    final query = select(wordVariantsTable).join([
      innerJoin(
        conceptsTable,
        conceptsTable.id.equalsExp(wordVariantsTable.conceptId),
      ),
      innerJoin(
        db.vocabularyListsTable,
        db.vocabularyListsTable.id.equalsExp(conceptsTable.listId),
      ),
    ])..where(wordVariantsTable.isSynced.equals(false));
    if (ownerId != null) {
      query.where(db.vocabularyListsTable.ownerId.equals(ownerId));
    }
    if (listId != null) query.where(conceptsTable.listId.equals(listId));
    return query.map((row) => row.readTable(wordVariantsTable)).get();
  }

  Future<int> markConceptsSynced(List<String> ids) =>
      (update(conceptsTable)..where((t) => t.id.isIn(ids))).write(
        const ConceptsTableCompanion(isSynced: Value(true)),
      );

  Future<int> markVariantsSynced(List<String> ids) =>
      (update(wordVariantsTable)..where((t) => t.id.isIn(ids))).write(
        const WordVariantsTableCompanion(isSynced: Value(true)),
      );

  Future<int> acknowledgeConcept(ConceptsTableData row) =>
      acknowledgeSyncSnapshot(this, conceptsTable, row);

  Future<int> acknowledgeVariant(WordVariantsTableData row) =>
      acknowledgeSyncSnapshot(this, wordVariantsTable, row);

  /// Mark the active descendants of a local delete, leaving them pending.
  /// The caller writes the list tombstone and deletes progress in the same
  /// transaction.
  Future<void> softDeleteListContents(String listId) async {
    final concepts = conceptsTable;
    final variants = wordVariantsTable;
    final liveConcepts = selectOnly(concepts)
      ..addColumns([concepts.id])
      ..where(
        concepts.listId.equals(listId) & concepts.isDeleted.equals(false),
      );
    final now = Value(DateTime.now());
    await (update(variants)..where(
          (v) =>
              v.conceptId.isInQuery(liveConcepts) & v.isDeleted.equals(false),
        ))
        .write(
          WordVariantsTableCompanion(
            isDeleted: const Value(true),
            isSynced: const Value(false),
            updatedAt: now,
          ),
        );
    await (update(
      concepts,
    )..where((c) => c.listId.equals(listId) & c.isDeleted.equals(false))).write(
      ConceptsTableCompanion(
        isDeleted: const Value(true),
        isSynced: const Value(false),
        updatedAt: now,
      ),
    );
  }

  /// The caller applies the parent tombstone in the same transaction.
  Future<void> tombstoneListContents(String listId, String userId) async {
    final concepts = conceptsTable;
    final variants = wordVariantsTable;
    final conceptIds = selectOnly(concepts)
      ..addColumns([concepts.id])
      ..where(concepts.listId.equals(listId));
    final variantIds = selectOnly(variants)
      ..addColumns([variants.id])
      ..where(variants.conceptId.isInQuery(conceptIds));
    await (update(concepts)..where((c) => c.listId.equals(listId))).write(
      const ConceptsTableCompanion(
        isDeleted: Value(true),
        isSynced: Value(true),
      ),
    );
    await (update(
      variants,
    )..where((v) => v.conceptId.isInQuery(conceptIds))).write(
      const WordVariantsTableCompanion(
        isDeleted: Value(true),
        isSynced: Value(true),
      ),
    );
    await (delete(db.sharedImportBootstrapTable)..where(
          (b) => b.id.isInQuery(conceptIds) | b.id.isInQuery(variantIds),
        ))
        .go();
    await db.progressDao.deleteProgressForList(
      userId: userId,
      listId: listId,
      includeDeleted: true,
    );
  }

  Future<void> tombstoneConceptContents(
    List<String> conceptIds,
    String userId,
  ) async {
    final ids =
        await (selectOnly(wordVariantsTable)
              ..addColumns([wordVariantsTable.id])
              ..where(wordVariantsTable.conceptId.isIn(conceptIds)))
            .map((row) => row.read(wordVariantsTable.id)!)
            .get();
    if (ids.isEmpty) return;
    await (update(wordVariantsTable)..where((t) => t.id.isIn(ids))).write(
      const WordVariantsTableCompanion(
        isDeleted: Value(true),
        isSynced: Value(true),
      ),
    );
    await db.vocabularyListDao.forgetSharedImportBases(ids);
    await db.vocabularyListDao.forgetWordRewritten(ids);
    await db.progressDao.deleteProgressForVariants(
      userId: userId,
      variantIds: ids,
    );
  }
}
