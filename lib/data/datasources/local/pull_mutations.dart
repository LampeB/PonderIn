import 'package:drift/drift.dart';

import 'app_database.dart';

enum PullMutationScope {
  list,
  concept,
  variant,
  progress,
  listBranch,
  conceptBranch,
  variantBranch,
}

typedef PullMutationKey = ({
  PullMutationScope scope,
  String entityId,
  String ownerId,
  String direction,
});

/// Latest committed SQLite revision per affected entity. Branch keys include
/// their descendants, so a tombstone can check its entire branch by one key.
/// Nothing here publishes an outbound or UI table update.
class PullMutations {
  const PullMutations(this.db);

  final AppDatabase db;

  static PullMutationKey entity(
    PullMutationScope scope,
    String entityId, {
    String ownerId = '',
  }) => (scope: scope, entityId: entityId, ownerId: ownerId, direction: '');

  static PullMutationKey progress(
    String ownerId,
    String variantId,
    String direction,
  ) => (
    scope: PullMutationScope.progress,
    entityId: variantId,
    ownerId: ownerId,
    direction: direction,
  );

  Future<int> readRevision() async =>
      (await db
              .customSelect(
                'SELECT revision FROM pull_mutation_clock WHERE id = 1',
              )
              .getSingle())
          .read<int>('revision');

  Future<Map<PullMutationKey, int>> readLatest(
    Set<PullMutationKey> keys,
  ) async {
    final groups = <(PullMutationScope, String), Set<String>>{};
    for (final key in keys) {
      (groups[(key.scope, key.ownerId)] ??= {}).add(key.entityId);
    }
    return {
      for (final MapEntry(key: (scope, owner), value: entities)
          in groups.entries)
        for (final row in await _readGroup(scope, owner, entities))
          if (keys.contains(row.$1)) row.$1: row.$2,
    };
  }

  Future<List<(PullMutationKey, int)>> _readGroup(
    PullMutationScope scope,
    String owner,
    Set<String> ids,
  ) async {
    final rows = <(PullMutationKey, int)>[];
    final entities = ids.toList(growable: false);
    for (var offset = 0; offset < entities.length; offset += 400) {
      final batch = entities.skip(offset).take(400).toList();
      final result = await db
          .customSelect(
            'SELECT entity_id, direction, revision FROM pull_last_mutation '
            'WHERE scope = ? AND owner_id = ? AND entity_id IN (${List.filled(batch.length, '?').join(',')})',
            variables: [
              Variable(scope.name),
              Variable(owner),
              ...batch.map(Variable.new),
            ],
          )
          .get();
      rows.addAll(
        result.map(
          (row) => (
            (
              scope: scope,
              entityId: row.read<String>('entity_id'),
              ownerId: owner,
              direction: row.read<String>('direction'),
            ),
            row.read<int>('revision'),
          ),
        ),
      );
    }
    return rows;
  }

  static Future<void> install(AppDatabase db) async {
    await db.customStatement('''
      CREATE TABLE IF NOT EXISTS pull_mutation_clock (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        revision INTEGER NOT NULL
      )
    ''');
    await db.customStatement(
      'INSERT OR IGNORE INTO pull_mutation_clock(id, revision) VALUES (1, 0)',
    );
    await db.customStatement('''
      CREATE TABLE IF NOT EXISTS pull_last_mutation (
        scope TEXT NOT NULL,
        owner_id TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        direction TEXT NOT NULL,
        revision INTEGER NOT NULL,
        PRIMARY KEY (scope, owner_id, entity_id, direction)
      ) WITHOUT ROWID
    ''');
    for (final table in <TableInfo<Table, DataClass>>[
      db.vocabularyListsTable,
      db.conceptsTable,
      db.wordVariantsTable,
      db.variantProgressTable,
    ]) {
      final name = table.actualTableName;
      for (final operation in ['INSERT', 'UPDATE', 'DELETE']) {
        final when = operation != 'UPDATE'
            ? ''
            // The place of a word in its list stays on the device: a pull
            // never carries it, so a change of it conflicts with none.
            : 'WHEN ${table.$columns.where((column) => column != db.conceptsTable.position).map((column) => 'OLD."${column.$name}" IS NOT NEW."${column.$name}"').join(' OR ')}';
        final sides = [
          if (operation != 'DELETE') 'NEW',
          if (operation != 'INSERT') 'OLD',
        ];
        await db.customStatement('''
          CREATE TRIGGER IF NOT EXISTS pull_mutation_${name}_${operation.toLowerCase()}
          AFTER $operation ON "$name"
          $when
          BEGIN
            UPDATE pull_mutation_clock SET revision = revision + 1 WHERE id = 1;
            ${sides.map((side) => _changesFor(name, side)).join('\n')}
          END
        ''');
      }
    }
  }

  static String _changesFor(String table, String row) => switch (table) {
    'vocabulary_lists' =>
      '''
      ${_record('list', '$row.id')}
      ${_record('listBranch', '$row.id')}
    ''',
    'concepts' =>
      '''
      ${_record('concept', '$row.id')}
      ${_record('conceptBranch', '$row.id')}
      ${_record('listBranch', '$row.list_id')}
    ''',
    'word_variants' =>
      '''
      ${_record('variant', '$row.id')}
      ${_record('variantBranch', '$row.id')}
      ${_record('conceptBranch', '$row.concept_id')}
      ${_record('listBranch', 'c.list_id', from: 'FROM concepts c WHERE c.id = $row.concept_id')}
    ''',
    'variant_progress' =>
      '''
      ${_record('progress', '$row.variant_id', owner: '$row.user_id', direction: '$row.direction')}
      ${_record('variantBranch', '$row.variant_id', owner: '$row.user_id')}
      ${_progressBranch('conceptBranch', 'c.id', row)}
      ${_progressBranch('listBranch', 'l.id', row)}
    ''',
    _ => throw ArgumentError.value(table),
  };

  static String _progressBranch(String scope, String id, String row) => _record(
    scope,
    id,
    from:
        '''
      FROM word_variants w
      JOIN concepts c ON c.id = w.concept_id
      JOIN vocabulary_lists l ON l.id = c.list_id
      WHERE w.id = $row.variant_id AND l.owner_id = $row.user_id
    ''',
  );

  static String _record(
    String scope,
    String id, {
    String owner = "''",
    String direction = "''",
    String from = 'WHERE 1',
  }) =>
      '''
    INSERT INTO pull_last_mutation (scope, owner_id, entity_id, direction, revision)
    SELECT '$scope', $owner, $id, $direction,
      (SELECT revision FROM pull_mutation_clock WHERE id = 1)
    $from
    ON CONFLICT(scope, owner_id, entity_id, direction) DO UPDATE
      SET revision = excluded.revision
      WHERE pull_last_mutation.revision < excluded.revision;
  ''';
}
