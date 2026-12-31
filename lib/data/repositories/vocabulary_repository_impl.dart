import 'dart:convert' show jsonDecode, jsonEncode;
import 'package:flutter/foundation.dart' show listEquals;
import 'package:uuid/uuid.dart';
import '../../domain/entities/concept.dart';
import '../../domain/entities/vocabulary_list.dart';
import '../../domain/entities/word_variant.dart';
import '../../domain/repositories/vocabulary_repository.dart';
import '../../core/errors/failure.dart';
import '../../core/errors/app_exception.dart';
import '../../core/extensions/string_ext.dart';
import '../datasources/local/daos/vocabulary_list_dao.dart';
import '../datasources/local/daos/concept_dao.dart';
import '../datasources/local/app_database.dart';
import '../datasources/local/pull_mutations.dart';
import '../datasources/remote/vocabulary_remote_datasource.dart';
import '../models/concept_dto.dart';
import '../models/variant_progress_dto.dart';
import '../models/vocabulary_list_dto.dart';
import '../models/word_variant_dto.dart';
import '../seed/starter_draft_reconciliation.dart';
import '../seed/starter_identity.dart';
import '../sync/legacy_share_reconciliation.dart';
import '../sync/vocabulary_sync_ids.dart';
import '../../services/audio/audio_asset_path.dart';
import 'package:drift/drift.dart'
    show
        BooleanExpressionOperators,
        Expression,
        GeneratedColumn,
        Table,
        TableInfo,
        Value,
        Variable;

const _uuid = Uuid();
const _accountRequired = AuthException('Sign in to save vocabulary');
const _deferredDeletion = StorageException(
  'A remote deletion needs another pull',
);

class VocabularyRepositoryImpl implements VocabularyRepository {
  VocabularyRepositoryImpl(
    this._listDao,
    this._conceptDao,
    this._remote,
    this._userId,
    this._database, {
    this._restoreTimeout = const Duration(seconds: 15),
  });

  final VocabularyListDao _listDao;
  final ConceptDao _conceptDao;
  final VocabularyRemoteDataSource _remote;
  final String _userId;
  final AppDatabase _database;
  final Duration _restoreTimeout;
  Future<void>? _activeRestoration;
  bool _starterIdentityReady = false;

  @override
  Stream<List<VocabularyList>> watchMyLists() => _listDao
      .watchByOwner(_userId)
      .map((rows) => rows.map((r) => r.toDomain()).toList());

  @override
  Future<Result<VocabularyList>> createList({
    required String name,
    String? description,
    String langA = 'fr',
    String langB = 'ko',
  }) async {
    if (_userId.isEmpty) return const Failure(_accountRequired);
    final now = DateTime.now();
    final list = VocabularyList(
      id: _uuid.v4(),
      ownerId: _userId,
      name: name,
      description: description,
      langA: langA,
      langB: langB,
      createdAt: now,
      updatedAt: now,
    );
    try {
      await _database.writeOutbound(
        _userId,
        () => _listDao.upsert(list.toLocalCompanion()),
      );
      return Success(list);
    } catch (e) {
      return Failure(StorageException(e.toString()));
    }
  }

  @override
  Future<Result<VocabularyList>> updateList(VocabularyList list) =>
      _write(() async {
        final current = await _requireList(list.id);
        if (current.visibility != list.visibility.name ||
            current.shareToken != list.shareToken) {
          await LegacyShareReconciliation(_database).beforeSharingEdit(current);
        } else {
          await _listDao.captureLegacyListBase(current);
        }
        return _updateList(
          list.copyWith(
            id: current.id,
            ownerId: current.ownerId,
            wordCount: current.wordCount,
            origin: current.origin,
            seedId: current.seedId,
            importedFromShareToken: current.importedFromShareToken,
            createdAt: current.createdAt,
            isDeleted: false,
          ),
        );
      });

  @override
  Future<Result<VocabularyList>> renameList(String listId, String name) =>
      _write(() async {
        final list = await _requireList(listId);
        await _listDao.captureLegacyListBase(list);
        return _updateList(list.toDomain().copyWith(name: name));
      });

  Future<VocabularyList> _updateList(VocabularyList list) async {
    final updated = list.copyWith(updatedAt: DateTime.now(), isSynced: false);
    await _listDao.upsert(updated.toLocalCompanion());
    return updated;
  }

  @override
  Future<Result<void>> deleteList(String listId) => _write(() async {
    final list = await _requireList(listId);
    await LegacyShareReconciliation(_database).beforeSharingEdit(list);
    // Deleting a list frees a quota slot but the user LOSES its mastery
    // (product decision 2026-07-04): soft-delete the words so they vanish
    // from smart lists, and delete their progress rows outright.
    await _database.progressDao.deleteProgressForList(
      userId: _userId,
      listId: listId,
    );
    await _listDao.softDelete(list.id);
    await _conceptDao.softDeleteListContents(list.id);
  });

  @override
  Future<Result<VocabularyList>> getListById(String listId) async {
    final row = await _database.transaction(() => _findList(listId));
    if (row == null) return const Failure(NotFoundException('List not found'));
    return Success(row.toDomain());
  }

  @override
  Stream<VocabularyList?> watchListById(String listId) => _listDao
      .watchById(listId, ownerId: _userId)
      .map((row) => row?.isDeleted == false ? row!.toDomain() : null)
      .distinct(
        (previous, next) =>
            previous?.copyWith(isSynced: false) ==
            next?.copyWith(isSynced: false),
      );

  @override
  Future<Result<VocabularyList?>> getListByShareToken(String token) async {
    final row = await _listDao.getByShareToken(token, ownerId: _userId);
    return Success(row?.toDomain());
  }

  @override
  Stream<List<Concept>> watchConcepts(String listId) => _conceptDao
      .watchByList(listId, ownerId: _userId)
      .map((rows) => rows.map(_toActiveConcept).toList())
      .distinct(listEquals);

  static Concept _toActiveConcept(ConceptsTableData row) => Concept(
    id: row.id,
    listId: row.listId,
    category: row.category,
    notes: row.notes,
    imageUrl: row.imageUrl,
    exampleFr: row.exampleFr,
    exampleKo: row.exampleKo,
    seedId: row.seedId,
    createdAt: row.createdAt,
    updatedAt: row.updatedAt,
  );

  @override
  Stream<List<ListWord>> watchListWords(String listId) => _conceptDao
      .watchListWords(listId, ownerId: _userId)
      .map(
        (rows) => <ListWord>[
          for (final row in rows)
            (
              concept: _toActiveConcept(row.concept),
              variants: [
                for (final variant in row.variants)
                  variant.toDomain().copyWith(isSynced: false),
              ],
            ),
        ],
      )
      .distinct((previous, next) {
        if (previous.length != next.length) return false;
        for (final (index, word) in next.indexed) {
          final before = previous[index];
          if (before.concept != word.concept ||
              !listEquals(before.variants, word.variants)) {
            return false;
          }
        }
        return true;
      });

  @override
  Future<Result<Concept>> createConcept({
    required String listId,
    String? category,
    String? notes,
    String? exampleFr,
    String? exampleKo,
  }) => _write(() async {
    final list = await _requireList(listId);
    final now = DateTime.now();
    final concept = Concept(
      id: _uuid.v4(),
      listId: list.id,
      category: category,
      notes: notes,
      exampleFr: exampleFr,
      exampleKo: exampleKo,
      createdAt: now,
      updatedAt: now,
    );
    await _saveConcept(concept);
    await _updateWordCount(list.id, 1);
    return concept;
  });

  @override
  Future<Result<Concept>> addConceptWithVariants({
    required String listId,
    required String wordA,
    required String wordB,
    String langA = 'fr',
    String langB = 'ko',
    String? notes,
    String? category,
  }) => _write(() async {
    // WORD-04: words are saved in the composed Unicode form (NFC).
    wordA = wordA.nfc;
    wordB = wordB.nfc;
    final list = await _requireList(listId);
    _requireListPair(list, (langA, langB));
    if (await _hasWordPair(list.id, (langA, wordA), (langB, wordB))) {
      throw const DuplicateException();
    }
    final now = DateTime.now();
    final concept = Concept(
      id: _uuid.v4(),
      listId: list.id,
      category: category,
      notes: notes,
      createdAt: now,
      updatedAt: now,
    );
    final frVariantId = _uuid.v4();
    final frVariant = WordVariant(
      id: frVariantId,
      conceptId: concept.id,
      word: wordA,
      langCode: langA,
      isPrimary: true,
      audioPath: AudioAssetPath.user(
        userId: _userId,
        variantId: frVariantId,
        text: wordA,
        langCode: langA,
      ),
      createdAt: now,
      updatedAt: now,
    );
    final koVariantId = _uuid.v4();
    final koVariant = WordVariant(
      id: koVariantId,
      conceptId: concept.id,
      word: wordB,
      langCode: langB,
      isPrimary: true,
      audioPath: AudioAssetPath.user(
        userId: _userId,
        variantId: koVariantId,
        text: wordB,
        langCode: langB,
      ),
      createdAt: now,
      updatedAt: now,
    );
    await _saveConcept(concept);
    await _conceptDao.upsertVariant(frVariant.toLocalCompanion());
    await _conceptDao.upsertVariant(koVariant.toLocalCompanion());
    await _updateWordCount(list.id, 1);
    return concept;
  });

  @override
  Future<Result<Concept>> updateConcept(Concept concept) => _write(() async {
    final current = await _requireConcept(concept.id);
    final updated = concept.copyWith(
      id: current.id,
      listId: current.listId,
      seedId: current.seedId,
      createdAt: current.createdAt,
      updatedAt: DateTime.now(),
      isSynced: false,
      isDeleted: false,
    );
    await _saveConcept(updated);
    return updated;
  });

  Future<void> _saveConcept(Concept concept) => _conceptDao.upsert(
    ConceptsTableCompanion(
      id: Value(concept.id),
      listId: Value(concept.listId),
      category: Value(concept.category),
      notes: Value(concept.notes),
      imageUrl: Value(concept.imageUrl),
      exampleFr: Value(concept.exampleFr),
      exampleKo: Value(concept.exampleKo),
      seedId: Value(concept.seedId),
      isSynced: const Value(false),
      createdAt: Value(concept.createdAt),
      updatedAt: Value(concept.updatedAt),
    ),
  );

  @override
  Future<Result<void>> deleteConcept(String conceptId) => _write(() async {
    final row = await _requireConcept(conceptId);
    await _conceptDao.softDelete(row.id);
    await _database.progressDao.deleteProgressForConcept(
      userId: _userId,
      conceptId: row.id,
    );
    await _conceptDao.refreshListWordCount(row.listId);
  });

  @override
  Future<Result<void>> reorderWords(String listId, List<String> conceptIds) =>
      _write(() async {
        final list = await _requireList(listId);
        await _conceptDao.reorder(list.id, conceptIds);
      });

  @override
  Future<Result<List<WordVariant>>> getVariants(String conceptId) async {
    try {
      final rows = await _conceptDao.getVariantsByConcept(
        conceptId,
        ownerId: _userId,
      );
      return Success(rows.map((r) => r.toDomain()).toList());
    } catch (e) {
      return Failure(StorageException(e.toString()));
    }
  }

  @override
  Stream<List<WordVariant>> watchVariants(String conceptId) => _conceptDao
      .watchVariantsByConcept(conceptId, ownerId: _userId)
      .map(
        (rows) =>
            rows.map((r) => r.toDomain().copyWith(isSynced: false)).toList(),
      )
      .distinct(listEquals);

  @override
  Future<List<({String source, String target})>?> getWordPairSample(
    String listId, {
    required int limit,
    required (String, String) expectedPair,
  }) => _database.transaction(() async {
    final list = await _findList(listId);
    if (list == null || (list.langA, list.langB) != expectedPair) return null;
    final concepts = await _conceptDao.getConceptsByList(list.id, limit: limit);
    if (concepts.isEmpty) return [];
    final ids = concepts.map((concept) => concept.id).toList();
    final sourceVariants = await _conceptDao.getVariantsByConceptIds(
      ids,
      list.langA,
      firstPerConcept: true,
    );
    final targetVariants = await _conceptDao.getVariantsByConceptIds(
      ids,
      list.langB,
      firstPerConcept: true,
    );
    final sources = {for (final row in sourceVariants) row.conceptId: row.word};
    final targets = {for (final row in targetVariants) row.conceptId: row.word};
    return [
      for (final id in ids)
        if ((sources[id], targets[id]) case (final source?, final target?))
          (source: source, target: target),
    ];
  });

  @override
  Future<Result<WordVariant>> createVariant({
    required String conceptId,
    required String word,
    required String langCode,
    String registerTag = 'neutral',
    bool isPrimary = false,
  }) => _write(() async {
    word = word.nfc;
    final concept = await _requireConcept(conceptId);
    final now = DateTime.now();
    final variantId = _uuid.v4();
    final variant = WordVariant(
      id: variantId,
      conceptId: concept.id,
      word: word,
      langCode: langCode,
      registerTag: registerTag,
      isPrimary: isPrimary,
      audioPath: AudioAssetPath.user(
        userId: _userId,
        variantId: variantId,
        text: word,
        langCode: langCode,
      ),
      createdAt: now,
      updatedAt: now,
    );
    await _conceptDao.upsertVariant(variant.toLocalCompanion());
    return variant;
  });

  @override
  Future<Result<WordVariant>> updateVariant(WordVariant variant) =>
      _write(() async {
        final current = await _requireVariant(variant.id);
        return _updateVariant(current, variant);
      });

  @override
  Future<Result<WordVariant>> updateVariantWord(
    String variantId,
    String word,
  ) => _write(() async {
    final current = await _requireVariant(variantId);
    return _updateVariant(current, current.toDomain().copyWith(word: word));
  });

  @override
  Future<Result<void>> updateWordPair({
    required String listId,
    required WordVariant variantA,
    required WordVariant variantB,
    required String wordA,
    required String wordB,
  }) => _write(() async {
    wordA = wordA.nfc;
    wordB = wordB.nfc;
    final list = await _requireList(listId);
    _requireListPair(list, (variantA.langCode, variantB.langCode));
    final currentA = await _requireVariant(variantA.id);
    final currentB = await _requireVariant(variantB.id);
    final concept = await _requireActiveConcept(currentA.conceptId);
    if (concept.listId != list.id ||
        currentB.conceptId != concept.id ||
        currentA.id == currentB.id ||
        (currentA.langCode, currentB.langCode) != (list.langA, list.langB)) {
      throw const ValidationException('Variants no longer match the list pair');
    }
    await _saveWordSide(currentA, variantA.word, wordA);
    await _saveWordSide(currentB, variantB.word, wordB);
  });

  /// Saves one side of an edited pair. The side is rewritten when the learner
  /// changed it ([shown] is the text the edit screen started from) and the
  /// stored text differs. A word stored decomposed before WORD-04 and saved
  /// unchanged is not an edit: it is only rewritten in NFC, and
  /// [_updateVariant] keeps its progress and audio.
  Future<void> _saveWordSide(
    WordVariantsTableData current,
    String shown,
    String word,
  ) async {
    final edited = shown.nfc != word && current.word.nfc != word;
    if (edited || current.word != current.word.nfc) {
      await _updateVariant(
        current,
        current.toDomain().copyWith(word: edited ? word : current.word.nfc),
      );
    }
  }

  Future<WordVariant> _updateVariant(
    WordVariantsTableData current,
    WordVariant variant,
  ) async {
    variant = variant.copyWith(word: variant.word.nfc);
    // A word stored decomposed before WORD-04 and saved again in NFC keeps
    // its progress and audio: only its Unicode form changes.
    final textChanged = current.word.nfc != variant.word;
    final rewritten = textChanged || current.langCode != variant.langCode;
    final updated = variant.copyWith(
      id: current.id,
      conceptId: current.conceptId,
      createdAt: current.createdAt,
      audioPath: rewritten
          ? AudioAssetPath.user(
              userId: _userId,
              variantId: current.id,
              text: variant.word,
              langCode: variant.langCode,
            )
          : current.audioPath,
      audioHash: rewritten ? null : current.audioHash,
      audioVoiceId: rewritten ? null : current.audioVoiceId,
      updatedAt: DateTime.now(),
      isSynced: false,
      isDeleted: false,
    );
    await _conceptDao.upsertVariant(updated.toLocalCompanion());
    if (textChanged) {
      // WORD-08 (ADR of 4 December 2026): an edited word counts as deleted
      // then added, so the whole pair starts again from zero, like a new
      // word. The review history is kept, as when a word is deleted.
      await _database.progressDao.deleteProgressForConcept(
        userId: _userId,
        conceptId: current.conceptId,
      );
      // A starter copy edited offline carries the edit to its server copy
      // (StarterDraftReconciliation), even if a later edit restores the text.
      if (await _listDao.getSharedImportBase(current.id) != null) {
        await _listDao.markWordRewritten(current.id);
      }
    }
    return updated;
  }

  @override
  Future<Result<void>> deleteVariant(String variantId) => _write(() async {
    final variant = await _requireVariant(variantId);
    await _conceptDao.softDeleteVariant(variant.id);
    await _database.progressDao.deleteProgressForVariants(
      userId: _userId,
      variantIds: [variant.id],
    );
  });

  @override
  Future<Result<Map<String, dynamic>>> exportToJson(String listId) async {
    try {
      return await _database.transaction(() async {
        final listRow = await _requireList(listId);
        final words = await _conceptDao.getListWordsForExport(
          listId,
          ownerId: _userId,
        );
        final conceptsJson = <Map<String, dynamic>>[];

        for (final (concept: c, :variants) in words) {
          conceptsJson.add({
            'category': c.category,
            'notes': c.notes,
            'exampleFr': c.exampleFr,
            'exampleKo': c.exampleKo,
            'variants': variants
                .map(
                  (v) => {
                    'word': v.word,
                    'langCode': v.langCode,
                    'registerTag': v.registerTag,
                    'contextTags': jsonDecode(v.contextTags),
                    'isPrimary': v.isPrimary,
                    'position': v.position,
                    'example': v.example,
                  },
                )
                .toList(),
          });
        }

        return Success({
          'version': 1,
          'exportedAt': DateTime.now().toIso8601String(),
          'list': {
            'name': listRow.name,
            'description': listRow.description,
            'langA': listRow.langA,
            'langB': listRow.langB,
            'seedId': listRow.seedId,
            'concepts': conceptsJson,
          },
        });
      });
    } on AppException catch (e) {
      return Failure(e);
    } catch (e) {
      return Failure(StorageException(e.toString()));
    }
  }

  /// Reads [camel] from [map], falling back to its snake_case alias.
  /// Import payloads come in two shapes: app exports (camelCase) and
  /// seed/remote rows (snake_case).
  static T? _field<T>(Map<String, dynamic> map, String camel, String snake) =>
      (map[camel] ?? map[snake]) as T?;

  @override
  Future<Result<VocabularyList>> importFromJson(
    Map<String, dynamic> json, {
    String origin = 'user',
  }) => _importFromJson(json, origin: origin);

  Future<Result<VocabularyList>> _importFromJson(
    Map<String, dynamic> json, {
    String origin = 'user',
    String? sharedListId,
    String? shareToken,
  }) async {
    if (_userId.isEmpty) return const Failure(_accountRequired);
    try {
      final listData = json['list'] as Map<String, dynamic>?;
      if (listData == null) {
        return const Failure(ValidationException('Invalid export format'));
      }

      final now = DateTime.now();
      final name = listData['name'] as String? ?? 'Imported List';
      final description = listData['description'] as String?;
      final langA = _field<String>(listData, 'langA', 'lang_a') ?? 'fr';
      final langB = _field<String>(listData, 'langB', 'lang_b') ?? 'ko';
      final listSeedId = _field<String>(listData, 'seedId', 'seed_id');
      final starter = origin == 'starter' && listSeedId != null;
      final wireListId =
          sharedListId ??
          (starter
              ? _uuid.v5(
                  Namespace.url.value,
                  jsonEncode([
                    'ponderin',
                    'starter',
                    _userId,
                    langA,
                    langB,
                    listSeedId,
                  ]),
                )
              : _uuid.v4());
      final rememberBase = sharedListId != null || starter;
      final concepts =
          (listData['concepts'] as List?)?.cast<Map<String, dynamic>>() ?? [];

      // Atomic: if any concept/variant insert fails the whole import rolls back.
      final listId = await _database.writeOutbound(_userId, () async {
        final ids = await VocabularySyncIds.load(_database, _userId);
        final listId = await ids.reserve(SyncedVocabularyRow.list, wireListId);
        if (starter && (await _listDao.getById(listId))?.isDeleted == true) {
          return listId;
        }
        await _listDao.upsert(
          VocabularyListsTableCompanion(
            id: Value(listId),
            ownerId: Value(_userId),
            name: Value(name),
            description: Value(description),
            wordCount: Value(concepts.length),
            langA: Value(langA),
            langB: Value(langB),
            origin: Value(origin),
            seedId: Value(listSeedId),
            importedFromShareToken: Value(shareToken),
            isSynced: const Value(false),
            isDeleted: const Value(false),
            createdAt: Value(now),
            updatedAt: Value(now),
          ),
        );
        if (starter && !_starterIdentityReady) {
          await _listDao.holdStarterDraft(listId);
        }
        if (rememberBase) {
          await _listDao.rememberSharedImport(
            listId,
            (await _listDao.getById(listId))!,
          );
        }

        // Resolve the import's candidates in groups before writing children.
        final contents = concepts.indexed.map((entry) {
          final (index, cData) = entry;
          final seedId = _field<String>(cData, 'seedId', 'seed_id');
          final wireConceptId = starter
              ? starterConceptId(wireListId, seedId ?? index)
              : sharedListId != null
              ? _uuid.v5(
                  wireListId,
                  jsonEncode(['concept', cData['id'] ?? index]),
                )
              : _uuid.v4();
          final variants =
              (_field<List>(
                cData,
                'variants',
                'word_variants',
              ))?.cast<Map<String, dynamic>>() ??
              [];
          final seenSlots = <(String, int), int>{};
          final words = variants.indexed.map((entry) {
            final (index, vData) = entry;
            final langCode =
                _field<String>(vData, 'langCode', 'lang_code') ?? langA;
            final position = vData['position'] as int? ?? 0;
            final occurrence = seenSlots.update(
              (langCode, position),
              (n) => n + 1,
              ifAbsent: () => 0,
            );
            final wireId = starter
                ? starterVariantId(
                    wireConceptId,
                    langCode,
                    position,
                    occurrence,
                  )
                : sharedListId != null
                ? _uuid.v5(
                    wireConceptId,
                    jsonEncode(['variant', vData['id'] ?? index]),
                  )
                : _uuid.v4();
            return (
              data: vData,
              wireId: wireId,
              langCode: langCode,
              position: position,
            );
          }).toList();
          return (
            data: cData,
            seedId: seedId,
            wireId: wireConceptId,
            words: words,
          );
        }).toList();
        await ids.reserveContents(SyncedVocabularyRow.concept, {
          for (final concept in contents) concept.wireId,
        });
        await ids.reserveContents(SyncedVocabularyRow.variant, {
          for (final concept in contents)
            for (final word in concept.words) word.wireId,
        });
        for (final concept in contents) {
          final cData = concept.data;
          final conceptId = ids.localId(
            SyncedVocabularyRow.concept,
            concept.wireId,
          );
          await _conceptDao.upsert(
            ConceptsTableCompanion(
              id: Value(conceptId),
              listId: Value(listId),
              category: Value(cData['category'] as String?),
              notes: Value(cData['notes'] as String?),
              exampleFr: Value(
                _field<String>(cData, 'exampleFr', 'example_fr'),
              ),
              exampleKo: Value(
                _field<String>(cData, 'exampleKo', 'example_ko'),
              ),
              seedId: Value(concept.seedId),
              isDeleted: const Value(false),
              createdAt: Value(now),
              updatedAt: Value(now),
            ),
          );
          if (rememberBase) {
            await _listDao.rememberSharedImport(
              conceptId,
              (await _conceptDao.getById(conceptId))!,
            );
          }

          for (final variant in concept.words) {
            final vData = variant.data;
            final word = (vData['word'] as String? ?? '').nfc;
            final langCode = variant.langCode;
            final variantId = ids.localId(
              SyncedVocabularyRow.variant,
              variant.wireId,
            );
            final audioPath = origin == 'starter'
                ? AudioAssetPath.seed(text: word, langCode: langCode)
                : AudioAssetPath.user(
                    userId: _userId,
                    variantId: variantId,
                    text: word,
                    langCode: langCode,
                  );
            await _conceptDao.upsertVariant(
              WordVariantsTableCompanion(
                id: Value(variantId),
                conceptId: Value(conceptId),
                word: Value(word),
                langCode: Value(langCode),
                registerTag: Value(
                  _field<String>(vData, 'registerTag', 'register_tag') ??
                      'neutral',
                ),
                contextTags: Value(
                  jsonEncode(
                    _field<List>(vData, 'contextTags', 'context_tags') ??
                        const [],
                  ),
                ),
                isPrimary: Value(
                  _field<bool>(vData, 'isPrimary', 'is_primary') ?? false,
                ),
                position: Value(variant.position),
                example: Value(vData['example'] as String?),
                audioPath: Value(audioPath),
                isDeleted: const Value(false),
                createdAt: Value(now),
                updatedAt: Value(now),
              ),
            );
            if (rememberBase) {
              await _listDao.rememberSharedImport(
                variantId,
                (await _conceptDao.getVariantById(variantId))!,
              );
            }
          }
        }
        await ids.save();
        return listId;
      });

      final imported = VocabularyList(
        id: listId,
        ownerId: _userId,
        name: name,
        description: description,
        wordCount: concepts.length,
        langA: langA,
        langB: langB,
        origin: origin,
        seedId: listSeedId,
        importedFromShareToken: shareToken,
        createdAt: now,
        updatedAt: now,
      );

      return Success(imported);
    } on TypeError {
      // A field of the wrong type: not a list export this app can read. The
      // write transaction has rolled back. Deliberately broad: a cast bug in
      // this method would also read as "not an export", still translated.
      return const Failure(ValidationException('Invalid export format'));
    } catch (e) {
      return Failure(StorageException(e.toString()));
    }
  }

  @override
  Future<Result<String>> generateShareLink(String listId) async {
    return _write(() async {
      final list = await _requireList(listId);
      await LegacyShareReconciliation(_database).beforeSharingEdit(list);
      final token = _uuid.v4().replaceAll('-', '');
      await _listDao.setShareToken(list.id, token, publish: true);
      return 'ponderin://import?token=$token';
    });
  }

  @override
  Future<Result<VocabularyList>> importFromShareToken(String token) async {
    if (_userId.isEmpty) return const Failure(_accountRequired);
    // Return existing local copy if already imported (dedup by share token).
    final existing = await _listDao.getImportedCopy(token, _userId);
    if (existing != null) return Success(existing.toDomain());
    final candidates = (await _listDao.legacyShareLists(
      ownerId: _userId,
      token: token,
    )).where((candidate) => !candidate.list.isDeleted).toList();
    if (candidates.isEmpty) {
      final published = await _listDao.getByShareToken(token, ownerId: _userId);
      if (published != null) return Success(published.toDomain());
    }

    final remoteResult = await _remote.fetchPublicListByToken(token);
    if (remoteResult case Failure(:final exception)) return Failure(exception);
    final data = (remoteResult as Success).value;
    if (data == null) {
      return const Failure(NotFoundException('Shared list not found'));
    }

    final legacy = LegacyShareReconciliation(_database);
    final ids = await VocabularySyncIds.load(_database, _userId);
    String? recoveredPublication;
    for (final (list: row, :pending) in candidates) {
      final wireId = ids.wireId(SyncedVocabularyRow.list, row.id);
      final result = await legacy.reconcileByToken(
        row,
        pending,
        wireId,
        _remote,
        publicMetadata: data,
      );
      if (result case Failure(:final exception)) return Failure(exception);
      if (result.valueOrNull != true) {
        // The copy changed during evidence collection. Leave that edit and
        // the hold intact rather than inserting a second copy.
        if (await _listDao.getLegacyShare(row.id) != null) {
          return const Failure(
            StorageException('Shared list needs another import attempt'),
          );
        }
      } else {
        if (data['owner_id'] == _userId && data['id'] == wireId) {
          recoveredPublication = row.id;
        }
        _database.notifyOutboundMutation(_userId);
      }
    }

    final reconciled =
        await _listDao.getImportedCopy(token, _userId) ??
        await _listDao.getByShareToken(token, ownerId: _userId) ??
        (recoveredPublication == null
            ? null
            : await _findList(recoveredPublication));
    if (reconciled != null) return Success(reconciled.toDomain());

    final remoteConcepts =
        (data['concepts'] as List?)?.cast<Map<String, dynamic>>() ?? [];
    final conceptsJson = remoteConcepts
        .where((c) => c['is_deleted'] != true)
        .map((c) {
          final variants =
              (c['word_variants'] as List?)?.cast<Map<String, dynamic>>() ?? [];
          return {
            'id': c['id'],
            'category': c['category'],
            'notes': c['notes'],
            'exampleFr': c['example_fr'],
            'exampleKo': c['example_ko'],
            'variants': variants
                .where((v) => v['is_deleted'] != true)
                .map(
                  (v) => {
                    'id': v['id'],
                    'word': v['word'],
                    'langCode': v['lang_code'],
                    'registerTag': v['register_tag'],
                    'contextTags': v['context_tags'],
                    'isPrimary': v['is_primary'],
                    'position': v['position'],
                    'example': v['example'],
                  },
                )
                .toList(),
          };
        })
        .toList();

    return _database.transaction(() async {
      final copy =
          await _listDao.getImportedCopy(token, _userId) ??
          await _listDao.getByShareToken(token, ownerId: _userId);
      if (copy != null) return Success(copy.toDomain());

      // A deliberate reimport after deletion gets a fresh deterministic
      // generation, keeping the deleted copy and its children untouched.
      var generation = 0;
      String idForGeneration() => _uuid.v5(
        Namespace.url.value,
        jsonEncode(['ponderin', 'share-import', _userId, token, generation]),
      );
      var listId = idForGeneration();
      final ids = await VocabularySyncIds.load(_database, _userId);
      while ((await _listDao.getById(
            ids.localId(SyncedVocabularyRow.list, listId),
          ))?.ownerId ==
          _userId) {
        generation++;
        listId = idForGeneration();
      }
      return _importFromJson(
        {
          'list': {
            'name': data['name'],
            'description': data['description'],
            'lang_a': data['lang_a'],
            'lang_b': data['lang_b'],
            'seed_id': data['seed_id'],
            'concepts': conceptsJson,
          },
        },
        sharedListId: listId,
        shareToken: token,
      );
    });
  }

  @override
  Future<void> syncFromRemote() {
    if (_userId.isEmpty) return Future.value();
    return _activeRestoration ??= _restore().whenComplete(() {
      _activeRestoration = null;
    });
  }

  Future<void> _restore() async {
    final budget = VocabularyNetworkBudget(_restoreTimeout);
    if (!_starterIdentityReady) {
      await _database.transaction(() async {
        // A previous build may have created a random-ID starter before it
        // could pull. Keep its queued snapshot on the device until we know
        // whether the server already has a copy under another ID.
        for (final list in await _listDao.getStarterLists(_userId)) {
          if (await _listDao.isStarterEstablished(list.id)) continue;
          final held = await _listDao.isStarterDraftHeld(list.id);
          // Keep modern drafts held through real concurrent FSRS conflicts.
          // Older acknowledged starters no longer have a creation baseline.
          if (held && await _listDao.getSharedImportBase(list.id) != null) {
            continue;
          }
          if (list.isSynced || await _conceptDao.hasSyncedContents(list.id)) {
            await _listDao.establishStarterIdentity(list.id);
          } else if (!held) {
            await _listDao.holdStarterDraft(list.id);
          }
        }
      });
    }
    while (!await _restoreSlice(budget)) {}
    _starterIdentityReady = true;
  }

  /// A full walk and each catch-up window use the same budget in this attempt.
  /// SQLite records completed pages before requesting the next server fence.
  Future<bool> _restoreSlice(VocabularyNetworkBudget budget) async {
    final traversal = await _RestoreTraversal.load(_database, _userId);
    if (traversal.throughRevision == null || traversal.progressComplete) {
      final result = await _remote.fetchPullRevision(_userId, budget: budget);
      if (result.exceptionOrNull case final error?) throw error;
      final revision = result.valueOrNull!;
      final previous = traversal.throughRevision;
      if (previous == null) {
        traversal.throughRevision = revision;
      } else if (revision == previous) {
        await _database.transaction(() async {
          final ids = await VocabularySyncIds.load(_database, _userId);
          await StarterDraftReconciliation(_database).reconcile(
            _userId,
            [
              for (final list in traversal.catalog.values)
                list.copyWith(
                  id: ids.localId(SyncedVocabularyRow.list, list.id),
                ),
            ],
            conflictingProgressVariantIds:
                traversal.conflictingProgressVariantIds,
          );
          await traversal.clear(_database, _userId);
        });
        return true;
      } else if (revision < previous) {
        // An account reset can remove the journal. A new full walk is needed.
        await traversal.clear(_database, _userId);
        return false;
      } else {
        traversal.startCatchup(revision);
      }
    }
    // An edit can be acknowledged during HTTP, leaving isSynced true again.
    final since = await PullMutations(_database).readRevision();
    final receivedLists = <String>{};
    final touchedLists = <String>{};
    final contents = <String, List<Map<String, dynamic>>>{};
    final completeContents = <String>{};
    AppException? incomplete;
    if (!traversal.listsComplete) {
      budget.resumeAfter(traversal.afterId, changes: traversal.changeWindow);
      final result = await _remote.fetchLists(_userId, budget: budget);
      final rows = result.valueOrNull ?? budget.takePartialRows();
      for (final map in rows) {
        final list = map.toVocabularyListDomain();
        if (list.ownerId != _userId) continue;
        traversal.recordList(list);
        receivedLists.add(list.id);
        touchedLists.add(list.id);
      }
      incomplete = result.exceptionOrNull;
      traversal.advancePage(rows, complete: incomplete == null);
      traversal.listsComplete = incomplete == null;
    }
    if (incomplete == null) {
      for (final list in traversal.lists.values.skip(traversal.contentsDone)) {
        if (list.isDeleted) {
          traversal.contentsDone++;
          continue;
        }
        budget.resumeAfter(traversal.afterId);
        final fetched = await _remote.fetchConcepts(
          list.id,
          ownerId: _userId,
          budget: budget,
        );
        final rows = fetched.valueOrNull ?? budget.takePartialRows();
        touchedLists.add(list.id);
        contents[list.id] = rows;
        incomplete = fetched.exceptionOrNull;
        traversal.advancePage(rows, complete: incomplete == null);
        if (incomplete != null) break;
        completeContents.add(list.id);
        traversal.contentsDone++;
      }
    }
    var progress = const <Map<String, dynamic>>[];
    if (incomplete == null) {
      budget.resumeAfter(traversal.afterId, changes: traversal.changeWindow);
      final received = await _remote.fetchProgress(_userId, budget: budget);
      incomplete = received.exceptionOrNull;
      progress = received.valueOrNull ?? budget.takePartialRows();
      traversal.advancePage(progress, complete: incomplete == null);
      traversal.progressComplete = incomplete == null;
    }

    await _database.transaction(() async {
      final ids = await VocabularySyncIds.load(_database, _userId);
      final scope = await _readPullScope(
        traversal,
        ids,
        since,
        touchedLists,
        contents,
        progress,
      );
      final legacy = LegacyShareReconciliation(_database);
      for (final wireListId in touchedLists) {
        final remoteList = traversal.lists[wireListId]!;
        final list = remoteList.copyWith(
          id: ids.localId(SyncedVocabularyRow.list, remoteList.id),
        );
        if (list.origin == 'starter' && list.seedId != null) {
          await _listDao.setStarterContentsPending(
            list.id,
            !list.isDeleted && !completeContents.contains(remoteList.id),
          );
          if (!await _listDao.isStarterDraftHeld(list.id)) {
            await _listDao.establishStarterIdentity(list.id);
          }
        }
        final localList = scope.lists[list.id];
        final listChanged = scope.changed(PullMutationScope.list, list.id);
        final keepLocalList =
            listChanged ||
            (localList != null && !localList.isSynced && !list.isDeleted);
        if (list.isDeleted &&
            scope.changed(PullMutationScope.listBranch, list.id)) {
          incomplete ??= _deferredDeletion;
          traversal.deletionDeferred = true;
          continue;
        }
        final pending = localList == null
            ? null
            : await _listDao.getLegacyShare(list.id);
        final confirmsLegacyPublication =
            receivedLists.contains(wireListId) &&
            localList != null &&
            !localList.isDeleted &&
            pending != null &&
            !listChanged &&
            legacy.confirmsPublication(
              localList,
              pending,
              remoteList,
              wireListId,
            );
        if (receivedLists.contains(wireListId)) {
          final missingContents =
              !list.isDeleted && !completeContents.contains(remoteList.id);
          final metadata = missingContents && localList != null
              ? list.copyWith(wordCount: localList.wordCount)
              : list;
          if (confirmsLegacyPublication) {
            await legacy.applyEvidence(
              localList,
              pending,
              metadata,
              imported: false,
            );
          } else if (!keepLocalList) {
            // Older server migrations may also have guessed this provenance.
            var restored = pending != null && !list.isDeleted
                ? metadata.copyWith(
                    importedFromShareToken: localList!.importedFromShareToken,
                    shareToken: localList.shareToken,
                    visibility: localList.toDomain().visibility,
                  )
                : metadata;
            final inboundToken = restored.importedFromShareToken;
            if (!list.isDeleted &&
                pending == null &&
                VocabularyListDao.isLegacyShareWireId(wireListId)) {
              final establishedToken = localList?.importedFromShareToken;
              if (establishedToken == null && inboundToken != null) {
                await _listDao.rememberLegacyShare(list.id, (
                  token: inboundToken,
                  edited:
                      list.visibility != ListVisibility.private ||
                      list.shareToken != null,
                ));
              }
              restored = restored.copyWith(
                importedFromShareToken: establishedToken,
              );
            }
            final fields = localList == null || list.isDeleted
                ? restored.toRemoteMap()
                : await _listDao.retainLegacyMetadata(
                    list.id,
                    restored.toRemoteMap(),
                    localList.toDomain().toRemoteMap(),
                  );
            await _listDao.upsert(
              fields.toVocabularyListDomain().toLocalCompanion(),
            );
          } else if (localList == null || localList.isDeleted) {
            continue;
          }
        } else if (localList == null || localList.isDeleted) {
          continue;
        }
        if (list.isDeleted) {
          await _listDao.forgetSharedImportBases([list.id]);
          await _listDao.forgetLegacyShare(list.id);
          await _listDao.forgetLegacyMetadata(list.id);
          await _conceptDao.tombstoneListContents(list.id, _userId);
          continue;
        }

        for (final raw
            in contents[remoteList.id] ?? const <Map<String, dynamic>>[]) {
          final conceptId = ids.localId(
            SyncedVocabularyRow.concept,
            raw['id'] as String,
          );
          final c = ids.decode(SyncedVocabularyRow.concept, raw);
          final localConcept = scope.concepts[conceptId];
          final remoteConceptDeleted = c['is_deleted'] as bool? ?? false;
          final keepLocalConcept =
              scope.changed(PullMutationScope.concept, conceptId) ||
              (localConcept != null &&
                  !localConcept.isSynced &&
                  !remoteConceptDeleted);
          if (remoteConceptDeleted &&
              scope.changed(PullMutationScope.conceptBranch, conceptId)) {
            incomplete ??= _deferredDeletion;
            traversal.deletionDeferred = true;
            continue;
          }
          if (keepLocalConcept &&
              (localConcept == null || localConcept.isDeleted)) {
            continue;
          }
          if (!keepLocalConcept) {
            await _conceptDao.upsert(conceptCompanionFromRemote(c));
          }
          if (remoteConceptDeleted) {
            await _listDao.forgetSharedImportBases([conceptId]);
            await _conceptDao.tombstoneConceptContents([conceptId], _userId);
            continue;
          }
          final variants =
              (c['word_variants'] as List?)?.cast<Map<String, dynamic>>() ?? [];
          for (final rawVariant in variants) {
            final variantId = ids.localId(
              SyncedVocabularyRow.variant,
              rawVariant['id'] as String,
            );
            final v = ids.decode(SyncedVocabularyRow.variant, rawVariant);
            final localVariant = scope.variants[variantId];
            final remoteVariantDeleted = v['is_deleted'] as bool? ?? false;
            if (remoteVariantDeleted &&
                scope.changed(
                  PullMutationScope.variantBranch,
                  variantId,
                  ownerId: _userId,
                )) {
              incomplete ??= _deferredDeletion;
              traversal.deletionDeferred = true;
              continue;
            }
            if (scope.changed(PullMutationScope.variant, variantId) ||
                (localVariant != null &&
                    !localVariant.isSynced &&
                    !remoteVariantDeleted)) {
              continue;
            }
            await _conceptDao.upsertVariant(wordVariantCompanionFromRemote(v));
            if (remoteVariantDeleted) {
              await _listDao.forgetSharedImportBases([variantId]);
              await _database.progressDao.deleteProgressForVariants(
                userId: _userId,
                variantIds: [variantId],
              );
            }
          }
        }
        // The count follows the surviving concepts even when a pending rename
        // or other local edit prevents replacing the list metadata.
        if (completeContents.contains(remoteList.id)) {
          await _conceptDao.refreshListWordCount(list.id);
        }
      }

      await _restoreProgress(traversal, ids, scope);
      if (traversal.deletionDeferred) incomplete ??= _deferredDeletion;
      await ids.save();
      if (traversal.deletionDeferred && traversal.progressComplete) {
        // A later attempt starts over for the tombstone we deferred.
        await traversal.clear(_database, _userId);
      } else {
        await traversal.save(_database, _userId);
      }
    });
    if (incomplete case final error?) throw error;
    return false;
  }

  Future<_PullScope> _readPullScope(
    _RestoreTraversal traversal,
    VocabularySyncIds ids,
    int since,
    Set<String> touchedLists,
    Map<String, List<Map<String, dynamic>>> contents,
    List<Map<String, dynamic>> progress,
  ) async {
    final targets = <PullMutationKey>{};
    final listIds = <String>{};
    final conceptIds = <String>{};
    final variantIds = <String>{};
    final progressVariants = <String>{};

    final wireRows = <SyncedVocabularyRow, Map<String, bool>>{};
    void note(SyncedVocabularyRow kind, String wireId, bool deleted) {
      final rows = wireRows[kind] ??= {};
      rows[wireId] = deleted || rows[wireId] == true;
    }

    for (final wireListId in touchedLists) {
      final list = traversal.lists[wireListId]!;
      note(SyncedVocabularyRow.list, wireListId, list.isDeleted);
      for (final concept
          in contents[wireListId] ?? const <Map<String, dynamic>>[]) {
        final conceptDeleted = concept['is_deleted'] == true;
        note(
          SyncedVocabularyRow.concept,
          concept['id'] as String,
          conceptDeleted,
        );
        if (conceptDeleted) continue;
        final words =
            (concept['word_variants'] as List?)?.cast<Map<String, dynamic>>() ??
            const [];
        for (final variant in words) {
          note(
            SyncedVocabularyRow.variant,
            variant['id'] as String,
            variant['is_deleted'] == true,
          );
        }
      }
    }
    for (final MapEntry(key: kind, value: rows) in wireRows.entries) {
      await ids.reserveContents(kind, rows.keys.toSet());
      final (keys, rowScope, branchScope) = switch (kind) {
        SyncedVocabularyRow.list => (
          listIds,
          PullMutationScope.list,
          PullMutationScope.listBranch,
        ),
        SyncedVocabularyRow.concept => (
          conceptIds,
          PullMutationScope.concept,
          PullMutationScope.conceptBranch,
        ),
        SyncedVocabularyRow.variant => (
          variantIds,
          PullMutationScope.variant,
          PullMutationScope.variantBranch,
        ),
        SyncedVocabularyRow.progress => throw StateError(
          'Progress uses a business key',
        ),
      };
      for (final MapEntry(key: wireId, value: deleted) in rows.entries) {
        final id = ids.localId(kind, wireId);
        keys.add(id);
        targets.add(PullMutations.entity(rowScope, id));
        if (deleted) {
          targets.add(PullMutations.entity(branchScope, id));
          if (branchScope == PullMutationScope.variantBranch) {
            // Restored progress may precede its variant.
            targets.add(
              PullMutations.entity(branchScope, id, ownerId: _userId),
            );
          }
        }
      }
    }
    for (final map in progress) {
      if (map['user_id'] != _userId) continue;
      try {
        final row = variantProgressFromRemote(map);
        traversal.waitingProgress[(row.variantId, row.direction)] =
            _WaitingPullProgress(row, readRevision: since);
      } catch (_) {
        // Skip malformed rows and continue restoring the other cards.
      }
    }
    for (final waiting in traversal.waitingProgress.values) {
      final id = ids.localId(
        SyncedVocabularyRow.variant,
        waiting.remote.variantId,
      );
      progressVariants.add(id);
      targets.add(
        PullMutations.progress(_userId, id, waiting.remote.direction),
      );
    }

    // Freeze both rows and revisions before applying even the first remote
    // change. That transaction's triggers must not protect its own writes.
    final db = _database;
    final lists = db.vocabularyListsTable;
    final concepts = db.conceptsTable;
    final variants = db.wordVariantsTable;
    final progressTable = db.variantProgressTable;
    return _PullScope(
      since,
      await PullMutations(db).readLatest(targets),
      {
        for (final row in await _readPullRows(
          lists,
          lists.id,
          listIds,
          filter: lists.ownerId.equals(_userId),
        ))
          row.id: row,
      },
      {
        for (final row in await _readPullRows(
          concepts,
          concepts.id,
          conceptIds,
        ))
          row.id: row,
      },
      {
        for (final row in await _readPullRows(
          variants,
          variants.id,
          variantIds,
        ))
          row.id: row,
      },
      {
        for (final row in await _readPullRows(
          progressTable,
          progressTable.variantId,
          progressVariants,
          filter: progressTable.userId.equals(_userId),
        ))
          (row.variantId, row.direction): row,
      },
    );
  }

  Future<List<R>> _readPullRows<T extends Table, R>(
    TableInfo<T, R> table,
    GeneratedColumn<String> id,
    Set<String> ids, {
    Expression<bool>? filter,
  }) async {
    final rows = <R>[];
    final keys = ids.toList(growable: false);
    for (var offset = 0; offset < keys.length; offset += 400) {
      final whereIds = id.isIn(keys.skip(offset).take(400));
      rows.addAll(
        await (_database.select(
          table,
        )..where((_) => filter == null ? whereIds : filter & whereIds)).get(),
      );
    }
    return rows;
  }

  Future<void> _restoreProgress(
    _RestoreTraversal traversal,
    VocabularySyncIds ids,
    _PullScope scope,
  ) async {
    if (traversal.waitingProgress.isEmpty) return;
    final dao = _database.progressDao;
    final liveVariantIds = await dao.getLiveVariantIds(
      _userId,
      variantIds: {
        for (final waiting in traversal.waitingProgress.values)
          ids.localId(SyncedVocabularyRow.variant, waiting.remote.variantId),
      },
    );
    final changes = <VariantProgressTableData>[];
    final handled = <(String, String)>[];
    for (final entry in traversal.waitingProgress.entries) {
      final waiting = entry.value;
      final variantId = ids.localId(
        SyncedVocabularyRow.variant,
        waiting.remote.variantId,
      );
      // A later window may bring this variant even after we have passed the
      // progress revision. Check again after each slice has applied content.
      if (!liveVariantIds.contains(variantId)) continue;
      handled.add(entry.key);
      final id = await ids.reserveProgress(waiting.remote.id);
      final row = waiting.remote.copyWith(id: id, variantId: variantId);
      final key = (variantId, row.direction);
      final local = scope.progress[key];
      if (local != null &&
          !local.isSynced &&
          local.copyWith(id: row.id, isSynced: true) != row) {
        traversal.conflictingProgressVariantIds.add(variantId);
      }
      final readRevision = waiting.readRevision;
      final mutation =
          scope.revisions[PullMutations.progress(
            _userId,
            variantId,
            row.direction,
          )] ??
          0;
      if (mutation > (readRevision ?? scope.since) ||
          (readRevision == null && local != waiting.localAtRead) ||
          (local != null && !local.isSynced)) {
        continue;
      }
      if (row != local) changes.add(row);
    }
    for (final key in handled) {
      traversal.waitingProgress.remove(key);
    }
    await dao.applyPulledProgress(changes);
  }

  Future<void> _updateWordCount(String listId, int delta) async {
    final row = await _listDao.getById(listId);
    if (row == null) return;
    final newCount = (row.wordCount + delta).clamp(0, 999999);
    await _listDao.updateWordCount(listId, newCount);
  }

  Future<Result<T>> _write<T>(Future<T> Function() write) async {
    if (_userId.isEmpty) return const Failure(_accountRequired);
    try {
      return Success(await _database.writeOutbound(_userId, write));
    } on AppException catch (e) {
      return Failure(e);
    } catch (e) {
      return Failure(StorageException(e.toString()));
    }
  }

  Future<VocabularyListsTableData?> _findList(String id) async {
    final canonicalId = await _listDao.resolveStarterId(
      StarterAliasKind.list,
      _userId,
      id,
    );
    final row = await _listDao.getOwnedById(canonicalId, _userId);
    if (row == null || row.isDeleted) return null;
    return row;
  }

  Future<VocabularyListsTableData> _requireList(String id) async =>
      await _findList(id) ?? (throw const NotFoundException('List not found'));

  /// True when one concept of the list already holds both words, ignoring
  /// case and surrounding spaces. Checked on add only (WORD-14); editing a
  /// word does not check it.
  Future<bool> _hasWordPair(
    String listId,
    (String, String) sideA,
    (String, String) sideB,
  ) async {
    final ids = [
      for (final concept in await _conceptDao.getConceptsByList(listId))
        concept.id,
    ];
    if (ids.isEmpty) return false;
    Future<Set<String>> holders((String, String) side) async => {
      for (final row in await _conceptDao.getVariantsByConceptIds(ids, side.$1))
        if (row.word.nfc.normalized == side.$2.nfc.normalized) row.conceptId,
    };
    final a = await holders(sideA);
    if (a.isEmpty) return false;
    return a.intersection(await holders(sideB)).isNotEmpty;
  }

  void _requireListPair(VocabularyListsTableData list, (String, String) pair) {
    if ((list.langA, list.langB) != pair) {
      throw const ValidationException('List language pair changed');
    }
  }

  Future<ConceptsTableData> _requireConcept(String id) async {
    final canonicalId = await _listDao.resolveStarterId(
      StarterAliasKind.concept,
      _userId,
      id,
    );
    return _requireActiveConcept(canonicalId);
  }

  Future<ConceptsTableData> _requireActiveConcept(String id) async {
    final row = await _listDao.getOwnedConcept(id, _userId);
    if (row != null && !row.isDeleted) {
      final list = await _listDao.getOwnedById(row.listId, _userId);
      if (list != null && !list.isDeleted) return row;
    }
    throw const NotFoundException('Concept not found');
  }

  Future<WordVariantsTableData> _requireVariant(String id) async {
    final canonicalId = await _listDao.resolveStarterId(
      StarterAliasKind.variant,
      _userId,
      id,
    );
    final row = await _listDao.getOwnedVariant(canonicalId, _userId);
    if (row == null || row.isDeleted) {
      throw const NotFoundException('Variant not found');
    }
    await _requireActiveConcept(row.conceptId);
    return row;
  }
}

/// A committed account checkpoint makes paging resumable after a restart.
/// Each slice compares fresh remote rows against its scoped SQLite revision.
class _RestoreTraversal {
  _RestoreTraversal(Map<String, dynamic> stored)
    : lists = {
        for (final raw in stored['lists'] as List? ?? const [])
          raw['id'] as String: VocabularyList.fromJson(
            raw as Map<String, dynamic>,
          ),
      },
      conflictingProgressVariantIds = {
        ...(stored['progressConflicts'] as List? ?? const []).cast<String>(),
      },
      catalog = {
        for (final raw in stored['catalog'] as List? ?? const [])
          raw['id'] as String: VocabularyList.fromJson(
            raw as Map<String, dynamic>,
          ),
      },
      waitingProgress = {
        for (final waiting
            in (stored['waitingProgress'] as List? ?? const [])
                .cast<Map<String, dynamic>>()
                .map(_WaitingPullProgress.fromStored))
          (waiting.remote.variantId, waiting.remote.direction): waiting,
      },
      fromRevision = stored['fromRevision'] as int?,
      throughRevision = stored['throughRevision'] as int?,
      listsComplete = stored['listsComplete'] as bool? ?? false,
      contentsDone = stored['contentsDone'] as int? ?? 0,
      afterId = stored['afterId'] as String?,
      progressComplete = stored['progressComplete'] as bool? ?? false,
      deletionDeferred = stored['deletionDeferred'] as bool? ?? false;

  final Map<String, VocabularyList> lists;
  final Set<String> conflictingProgressVariantIds;
  final Map<String, VocabularyList> catalog;
  final Map<(String, String), _WaitingPullProgress> waitingProgress;
  int? fromRevision;
  int? throughRevision;
  bool listsComplete;
  int contentsDone;
  String? afterId;
  bool progressComplete;
  bool deletionDeferred;

  VocabularyChangeWindow? get changeWindow => fromRevision == null
      ? null
      : (after: fromRevision!, through: throughRevision!);

  void recordList(VocabularyList list) {
    lists[list.id] = list;
    if (list.origin == 'starter' && list.seedId != null) {
      catalog[list.id] = list;
    } else {
      catalog.remove(list.id);
    }
  }

  void startCatchup(int revision) {
    fromRevision = throughRevision;
    throughRevision = revision;
    lists.clear();
    listsComplete = false;
    contentsDone = 0;
    afterId = null;
    progressComplete = false;
  }

  static String _key(String ownerId) => 'vocabulary-pull:$ownerId';
  static const _checkpointVersion = 3;

  static Future<_RestoreTraversal> load(AppDatabase db, String ownerId) async {
    final row = await db
        .customSelect(
          'SELECT snapshot FROM shared_import_bootstrap WHERE id = ?',
          variables: [Variable(_key(ownerId))],
        )
        .getSingleOrNull();
    if (row == null) return _RestoreTraversal({});
    try {
      final stored =
          jsonDecode(row.read<String>('snapshot')) as Map<String, dynamic>;
      return _RestoreTraversal(
        stored['version'] == _checkpointVersion ? stored : {},
      );
    } on FormatException {
      return _RestoreTraversal({});
    } on TypeError {
      return _RestoreTraversal({});
    }
  }

  Future<void> save(AppDatabase db, String ownerId) async {
    final key = Variable(_key(ownerId));
    await db.customInsert(
      'INSERT INTO shared_import_bootstrap (id, snapshot) VALUES (?, ?) '
      'ON CONFLICT(id) DO UPDATE SET snapshot = excluded.snapshot',
      variables: [
        key,
        Variable(
          jsonEncode({
            'version': _checkpointVersion,
            'lists': lists.values.map((list) => list.toJson()).toList(),
            'catalog': catalog.values.map((list) => list.toJson()).toList(),
            'waitingProgress': waitingProgress.values
                .map((progress) => progress.toStored())
                .toList(),
            'fromRevision': fromRevision,
            'throughRevision': throughRevision,
            'progressConflicts': conflictingProgressVariantIds.toList(),
            'listsComplete': listsComplete,
            'contentsDone': contentsDone,
            'afterId': afterId,
            'progressComplete': progressComplete,
            'deletionDeferred': deletionDeferred,
          }),
        ),
      ],
    );
  }

  Future<void> clear(AppDatabase db, String ownerId) async {
    await db.customUpdate(
      'DELETE FROM shared_import_bootstrap WHERE id = ?',
      variables: [Variable(_key(ownerId))],
    );
  }

  void advancePage(List<Map<String, dynamic>> rows, {required bool complete}) {
    if (complete) {
      afterId = null;
    } else if (rows.isNotEmpty) {
      afterId =
          (rows.last[VocabularyRemoteDataSource.pullRevisionKey] ??
                  rows.last['id'])
              as String;
    }
  }
}

class _WaitingPullProgress {
  const _WaitingPullProgress(
    this.remote, {
    this.readRevision,
    this.localAtRead,
  });

  factory _WaitingPullProgress.fromStored(Map<String, dynamic> stored) {
    final local = stored['localAtRead'] as Map<String, dynamic>?;
    return _WaitingPullProgress(
      VariantProgressTableData.fromJson(
        stored['remote'] as Map<String, dynamic>,
      ),
      readRevision: stored['readRevision'] as int?,
      localAtRead: local == null
          ? null
          : VariantProgressTableData.fromJson(local),
    );
  }

  final VariantProgressTableData remote;
  final int? readRevision;
  final VariantProgressTableData? localAtRead;

  Map<String, dynamic> toStored() => {
    'remote': remote.toJson(),
    if (readRevision != null) 'readRevision': readRevision,
    if (localAtRead != null) 'localAtRead': localAtRead!.toJson(),
  };
}

class _PullScope {
  const _PullScope(
    this.since,
    this.revisions,
    this.lists,
    this.concepts,
    this.variants,
    this.progress,
  );

  final int since;
  final Map<PullMutationKey, int> revisions;
  final Map<String, VocabularyListsTableData> lists;
  final Map<String, ConceptsTableData> concepts;
  final Map<String, WordVariantsTableData> variants;
  final Map<(String, String), VariantProgressTableData> progress;
  bool changed(PullMutationScope scope, String id, {String? ownerId}) =>
      (revisions[PullMutations.entity(scope, id)] ?? 0) > since ||
      (ownerId != null &&
          (revisions[PullMutations.entity(scope, id, ownerId: ownerId)] ?? 0) >
              since);
}
