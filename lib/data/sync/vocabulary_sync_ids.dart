import 'dart:convert' show jsonDecode, jsonEncode;

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../datasources/local/app_database.dart';
import '../datasources/remote/vocabulary_remote_datasource.dart';

enum SyncedVocabularyRow { list, concept, variant, progress }

/// PostgreSQL qualifies the wire UUID with an owner. SQLite can have several
/// signed-in accounts' cached rows in the same file, where IDs remain primary
/// keys by themselves. Keep a local UUID only when a wire ID already belongs
/// to a different account in this file.
class VocabularySyncIds {
  VocabularySyncIds._(this._db, this._owner, this._localByWire) {
    for (final entry in _localByWire.entries) {
      _wireByLocal[entry.key] = {
        for (final alias in entry.value.entries) alias.value: alias.key,
      };
    }
  }

  static const _uuid = Uuid();
  final AppDatabase _db;
  final String _owner;
  final Map<SyncedVocabularyRow, Map<String, String>> _localByWire;
  final _wireByLocal = <SyncedVocabularyRow, Map<String, String>>{};

  static String _keyFor(String owner) => 'vocabulary-wire-ids:$owner';

  static Future<VocabularySyncIds> load(AppDatabase db, String owner) async {
    final table = db.sharedImportBootstrapTable;
    final stored = await (db.select(
      table,
    )..where((row) => row.id.equals(_keyFor(owner)))).getSingleOrNull();
    final decoded = stored == null
        ? const <String, dynamic>{}
        : jsonDecode(stored.snapshot) as Map<String, dynamic>;
    return VocabularySyncIds._(db, owner, {
      for (final kind in SyncedVocabularyRow.values)
        if (decoded[kind.name] case final Map<String, dynamic> values)
          kind: values.cast<String, String>(),
    });
  }

  String localId(SyncedVocabularyRow kind, String wireId) =>
      _localByWire[kind]?[wireId] ?? wireId;

  String wireId(SyncedVocabularyRow kind, String localId) =>
      _wireByLocal[kind]?[localId] ?? localId;

  /// Allocate in the transaction that inserts a row using this ID.
  Future<String> reserve(SyncedVocabularyRow kind, String wireId) async {
    await reserveContents(kind, {wireId});
    return localId(kind, wireId);
  }

  /// One new review only needs the owner of its candidate primary key.
  Future<String> reserveProgress(String wireId) =>
      reserve(SyncedVocabularyRow.progress, wireId);

  /// Reserve incoming content IDs using only their candidate primary keys.
  Future<void> reserveContents(
    SyncedVocabularyRow kind,
    Set<String> wireIds,
  ) async {
    final (row, source, owner) = switch (kind) {
      SyncedVocabularyRow.list => ('l', 'vocabulary_lists l', 'l.owner_id'),
      SyncedVocabularyRow.concept => (
        'c',
        'concepts c CROSS JOIN vocabulary_lists l ON l.id = c.list_id',
        'l.owner_id',
      ),
      SyncedVocabularyRow.variant => (
        'w',
        'word_variants w CROSS JOIN concepts c ON c.id = w.concept_id '
            'CROSS JOIN vocabulary_lists l ON l.id = c.list_id',
        'l.owner_id',
      ),
      SyncedVocabularyRow.progress => ('p', 'variant_progress p', 'p.user_id'),
    };
    final unknown = wireIds.where((id) => !_hasWireAlias(kind, id)).toList();
    for (var offset = 0; offset < unknown.length; offset += 400) {
      final batch = unknown.sublist(
        offset,
        (offset + 400).clamp(0, unknown.length),
      );
      final foreign = await _db
          .customSelect(
            'SELECT $row.id FROM $source WHERE $row.id IN '
            '(${List.filled(batch.length, '?').join(',')}) AND $owner <> ?',
            variables: [...batch.map(Variable.new), Variable(_owner)],
          )
          .get();
      final foreignIds = {for (final r in foreign) r.read<String>('id')};
      for (final id in batch) {
        if (_wireByLocal[kind]?.containsKey(id) == true ||
            foreignIds.contains(id)) {
          _rememberAlias(kind, id);
        }
      }
    }
  }

  bool _hasWireAlias(SyncedVocabularyRow kind, String id) =>
      _localByWire[kind]?.containsKey(id) == true;

  void _rememberAlias(SyncedVocabularyRow kind, String wireId) {
    final local = _uuid.v4();
    (_localByWire[kind] ??= {})[wireId] = local;
    (_wireByLocal[kind] ??= {})[local] = wireId;
    _dirty = true;
  }

  bool _dirty = false;

  Future<void> save() async {
    if (!_dirty) return;
    await _db
        .into(_db.sharedImportBootstrapTable)
        .insertOnConflictUpdate(
          SharedImportBootstrapTableCompanion.insert(
            id: _keyFor(_owner),
            snapshot: jsonEncode({
              for (final entry in _localByWire.entries)
                entry.key.name: entry.value,
            }),
          ),
        );
    _dirty = false;
  }

  Map<String, dynamic> encode(
    SyncedVocabularyRow kind,
    Map<String, dynamic> row,
  ) => _mapRow(kind, row, wireId);

  Map<String, dynamic> decode(
    SyncedVocabularyRow kind,
    Map<String, dynamic> row,
  ) => _mapRow(kind, row, localId);

  Map<String, dynamic> _mapRow(
    SyncedVocabularyRow kind,
    Map<String, dynamic> row,
    String Function(SyncedVocabularyRow, String) transform,
  ) => {
    ...row,
    'id': transform(kind, row['id'] as String),
    if (kind == SyncedVocabularyRow.concept)
      'list_id': transform(SyncedVocabularyRow.list, row['list_id'] as String),
    if (kind == SyncedVocabularyRow.variant)
      'concept_id': transform(
        SyncedVocabularyRow.concept,
        row['concept_id'] as String,
      ),
    if (kind == SyncedVocabularyRow.progress)
      'variant_id': transform(
        SyncedVocabularyRow.variant,
        row['variant_id'] as String,
      ),
    if (row[VocabularyRemoteDataSource.deletedListKey]
        case final Map<String, dynamic> list)
      VocabularyRemoteDataSource.deletedListKey: _mapRow(
        SyncedVocabularyRow.list,
        list,
        transform,
      ),
    if (row[VocabularyRemoteDataSource.deletedConceptKey]
        case final Map<String, dynamic> concept)
      VocabularyRemoteDataSource.deletedConceptKey: _mapRow(
        SyncedVocabularyRow.concept,
        concept,
        transform,
      ),
  };
}
