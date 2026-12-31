import 'package:uuid/uuid.dart';
import '../../domain/entities/variant_progress.dart';
import '../../domain/repositories/progress_repository.dart';
import '../../core/errors/failure.dart';
import '../../core/errors/app_exception.dart';
import '../datasources/local/daos/progress_dao.dart';
import '../datasources/local/daos/concept_dao.dart';
import '../datasources/local/daos/vocabulary_list_dao.dart';
import '../datasources/remote/vocabulary_remote_datasource.dart';
import '../models/variant_progress_dto.dart';
import '../sync/progress_write_gate.dart';
import '../sync/vocabulary_sync_ids.dart';

const _uuid = Uuid();

class ProgressRepositoryImpl implements ProgressRepository {
  ProgressRepositoryImpl(
    this._progressDao,
    ConceptDao conceptDao,
    VocabularyRemoteDataSource remote,
    this._userId, {
    ProgressWriteGate? writeGate,
  }) : _writeGate = writeGate ?? ProgressWriteGate();

  final ProgressDao _progressDao;
  final String _userId;
  final ProgressWriteGate _writeGate;

  VocabularyListDao get _listDao =>
      _progressDao.attachedDatabase.vocabularyListDao;

  @override
  Future<Result<List<VariantProgress>>> getDueCards({
    required String userId,
    required String listId,
    required QuizDirection direction,
    String? langA,
    String? langB,
    int limit = 20,
    bool includeScheduled = false,
    bool toStudyOnly = false,
  }) async {
    try {
      final now = DateTime.now();
      Future<List<ListQuizCardRow>> read({required bool toStudyOnly}) =>
          _progressDao.getListQuizCards(
            userId: userId,
            listId: listId,
            direction: direction,
            langA: langA,
            langB: langB,
            now: now,
            limit: limit,
            includeScheduled: includeScheduled,
            toStudyOnly: toStudyOnly,
          );
      var rows = await read(toStudyOnly: toStudyOnly);
      if (rows.isEmpty && toStudyOnly) rows = await read(toStudyOnly: false);
      return Success([
        for (final (:variantId, :progress) in rows)
          progress?.toDomain() ??
              VariantProgress(
                id: _uuid.v5(
                  Namespace.url.value,
                  'ponderin:progress:$userId:$variantId:${direction.name}',
                ),
                userId: userId,
                variantId: variantId,
                direction: direction,
                createdAt: now,
                updatedAt: now,
              ),
      ]);
    } catch (e) {
      return Failure(StorageException(e.toString()));
    }
  }

  @override
  Future<Result<List<VariantProgress>>> getAllDueCards({
    required String userId,
    required QuizDirection direction,
    String? langA,
    String? langB,
    int limit = 20,
  }) async {
    try {
      final rows = await _progressDao.getDueAcrossLists(
        userId: userId,
        direction: direction,
        limit: limit,
        langA: langA,
        langB: langB,
      );
      return Success(rows.map((r) => r.toDomain()).toList());
    } catch (e) {
      return Failure(StorageException(e.toString()));
    }
  }

  @override
  Future<Result<List<VariantProgress>>> getInProgressCards({
    required String userId,
    required QuizDirection direction,
    String? langA,
    String? langB,
    int limit = 20,
  }) async {
    try {
      final rows = await _progressDao.getInProgressAcrossLists(
        userId: userId,
        direction: direction,
        limit: limit,
        langA: langA,
        langB: langB,
      );
      return Success(rows.map((r) => r.toDomain()).toList());
    } catch (e) {
      return Failure(StorageException(e.toString()));
    }
  }

  @override
  Future<Result<VariantProgress>> getProgress({
    required String variantId,
    required QuizDirection direction,
  }) async {
    try {
      return Success(
        await _progressDao.transaction(() async {
          final canonicalId = await _listDao.resolveStarterId(
            StarterAliasKind.variant,
            _userId,
            variantId,
          );
          return _currentProgress(canonicalId, direction);
        }),
      );
    } catch (e) {
      return Failure(StorageException(e.toString()));
    }
  }

  Future<VariantProgress> _currentProgress(
    String variantId,
    QuizDirection direction, {
    bool forUpdate = false,
  }) async {
    final row = await _progressDao.getByVariantAndDirection(
      variantId,
      direction.name,
      userId: _userId,
    );
    if (row != null) return row.toDomain();
    final now = DateTime.now();
    final ids = await VocabularySyncIds.load(
      _progressDao.attachedDatabase,
      _userId,
    );
    final wireVariantId = ids.wireId(SyncedVocabularyRow.variant, variantId);
    final wireProgressId = _uuid.v5(
      Namespace.url.value,
      'ponderin:progress:$_userId:$wireVariantId:${direction.name}',
    );
    final id = forUpdate
        ? await ids.reserveProgress(wireProgressId)
        : ids.localId(SyncedVocabularyRow.progress, wireProgressId);
    if (forUpdate) await ids.save();
    return VariantProgress(
      id: id,
      userId: _userId,
      variantId: variantId,
      direction: direction,
      createdAt: now,
      updatedAt: now,
    );
  }

  @override
  Future<Result<VariantProgress>> mutateProgress({
    required String variantId,
    required QuizDirection direction,
    required VariantProgress Function(VariantProgress) mutate,
  }) async {
    try {
      return await _writeGate.write(
        () => _progressDao.transaction(() async {
          final canonicalId = await _listDao.resolveStarterId(
            StarterAliasKind.variant,
            _userId,
            variantId,
          );
          if (!await _progressDao.isLiveVariant(_userId, canonicalId)) {
            return const Failure(NotFoundException('Card not found'));
          }
          final current = await _currentProgress(
            canonicalId,
            direction,
            forUpdate: true,
          );
          final local = mutate(current).copyWith(
            id: current.id,
            userId: _userId,
            variantId: canonicalId,
            direction: direction,
            isSynced: false,
          );
          await _progressDao.upsertLocal(local.toLocalCompanion());
          return Success(local);
        }),
      );
    } catch (e) {
      return Failure(StorageException(e.toString()));
    }
  }

  @override
  Future<Result<VariantProgress>> updateProgress(
    VariantProgress progress,
  ) async {
    final local = progress.copyWith(isSynced: false, updatedAt: DateTime.now());
    try {
      await _writeGate.write(
        () => _progressDao.upsertLocal(local.toLocalCompanion()),
      );
      return Success(local);
    } catch (e) {
      return Failure(StorageException(e.toString()));
    }
  }

  @override
  Future<Result<Map<String, int>>> getListStats(String listId) async {
    try {
      return Success(
        await _progressDao.getListStats(
          userId: _userId,
          listId: listId,
          now: DateTime.now(),
        ),
      );
    } catch (e) {
      return Failure(StorageException(e.toString()));
    }
  }

  @override
  Future<Result<List<VariantProgress>>> getMasteredVariants(
    String userId,
  ) async {
    try {
      final rows = await _progressDao.getMasteredProgress(userId: userId);
      return Success(rows.map((r) => r.toDomain()).toList());
    } catch (e) {
      return Failure(StorageException(e.toString()));
    }
  }

  @override
  Future<Result<int>> countMasteredWords(String userId) async {
    try {
      return Success(await _progressDao.countMasteredConcepts(userId: userId));
    } catch (e) {
      return Failure(StorageException(e.toString()));
    }
  }

  @override
  Future<Result<void>> resetProgress(String listId) async {
    try {
      // Rows are deleted (not zeroed) so the words become genuinely NEW cards
      // again for the due/new quiz logic.
      await _progressDao.deleteProgressForList(userId: _userId, listId: listId);
      return const Success(null);
    } catch (e) {
      return Failure(StorageException(e.toString()));
    }
  }

  @override
  Stream<int> watchDueCount(String userId) =>
      _progressDao.watchDueCount(userId);
}
