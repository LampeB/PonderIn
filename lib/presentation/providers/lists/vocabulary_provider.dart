import 'dart:async' show unawaited;
import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io' show Directory, File, FileSystemException;
import 'dart:ui' show Rect;
import 'package:file_picker/file_picker.dart';
import 'dart:convert';

import 'package:easy_localization/easy_localization.dart' show Intl;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../../data/datasources/local/app_database.dart';
import '../../../data/datasources/local/daos/vocabulary_list_dao.dart';
import '../../../data/datasources/local/daos/concept_dao.dart';
import '../../../data/datasources/local/daos/progress_dao.dart';
import '../../../data/datasources/remote/vocab_assistant_datasource.dart';
import '../../../data/datasources/remote/vocabulary_remote_datasource.dart';
import '../../../data/repositories/vocabulary_repository_impl.dart';
import '../../../data/seed/starter_seeder.dart';
import '../../../data/sync/push_sync.dart';
import '../../../domain/entities/vocabulary_list.dart';
import '../../../domain/entities/concept.dart';
import '../../../domain/entities/word_variant.dart';
import '../../../domain/repositories/vocabulary_repository.dart';
import '../../../core/config/app_config.dart';
import '../../../core/errors/failure.dart';
import '../../../core/errors/app_exception.dart';
import '../auth/auth_provider.dart';
import '../profile/first_launch_provider.dart';
import '../profile/local_profile_provider.dart';
import '../settings/default_pair_provider.dart';
import '../purchases/purchase_provider.dart';
import '../../../data/seed/declared_answers.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final vocabularyListDaoProvider = Provider<VocabularyListDao>(
  (ref) => ref.watch(appDatabaseProvider).vocabularyListDao,
);

/// Declared answer variants of the starter catalogue (V1-09).
final declaredAnswersProvider = Provider<DeclaredAnswers>(
  (ref) => DeclaredAnswers(),
);

final conceptDaoProvider = Provider<ConceptDao>(
  (ref) => ref.watch(appDatabaseProvider).conceptDao,
);

final progressDaoProvider = Provider<ProgressDao>(
  (ref) => ref.watch(appDatabaseProvider).progressDao,
);

/// The account server's data source. Its client is resolved only when a
/// request is made: V1 builds the repository without an account server
/// (AppConfig.accountsEnabled), and never calls it.
final vocabularyRemoteProvider = Provider<VocabularyRemoteDataSource>(
  (ref) => VocabularyRemoteDataSource.deferred(
    () => ref.read(supabaseClientProvider),
  ),
);

final vocabularyRepositoryProvider = Provider<VocabularyRepository>((ref) {
  final userId = ref.watch(localOwnerIdProvider) ?? '';
  return VocabularyRepositoryImpl(
    ref.watch(vocabularyListDaoProvider),
    ref.watch(conceptDaoProvider),
    ref.watch(vocabularyRemoteProvider),
    userId,
    ref.watch(appDatabaseProvider),
  );
});

// Streams local DB — auto-updates whenever a list changes.
final myListsProvider = StreamProvider<List<VocabularyList>>((ref) {
  return ref.watch(vocabularyRepositoryProvider).watchMyLists();
});

// Streams metadata for an open list, including canonical sync corrections.
final listInfoProvider = StreamProvider.autoDispose
    .family<VocabularyList?, String>((ref, listId) {
      return ref.watch(vocabularyRepositoryProvider).watchListById(listId);
    });

// One reactive snapshot is shared by every view of this list.
final listWordsProvider = StreamProvider.autoDispose
    .family<List<ListWord>, String>((ref, listId) {
      return ref.watch(vocabularyRepositoryProvider).watchListWords(listId);
    });

// Streams the number of cards due for review today.
final dueCountProvider = StreamProvider<int>((ref) {
  final userId = ref.watch(localOwnerIdProvider) ?? '';
  if (userId.isEmpty) return Stream.value(0);
  return ref.watch(progressDaoProvider).watchDueCount(userId);
});

/// List IDs the user has started studying (≥1 reviewed card). Drives the
/// "currently studying" vs "not yet studied" split in the quiz setup screen.
/// A STREAM over the local DB so the split fills in live when the login sync
/// delivers progress rows on a fresh device (field report 2026-07-19).
final studiedListIdsProvider = StreamProvider.autoDispose<Set<String>>((ref) {
  final userId = ref.watch(localOwnerIdProvider) ?? '';
  if (userId.isEmpty) return Stream.value(<String>{});
  return ref.watch(progressDaoProvider).watchStudiedListIds(userId);
});

/// Due-card count for one language pair (record: (langA, langB)) — feeds the
/// quiz setup's "to study now" badge so it reflects the chosen language, not
/// every language's due cards. Streamed for the same fresh-device reason.
final dueCountForPairProvider = StreamProvider.autoDispose
    .family<int, (String, String)>((ref, pair) {
      final userId = ref.watch(localOwnerIdProvider) ?? '';
      if (userId.isEmpty) return Stream.value(0);
      return ref
          .watch(progressDaoProvider)
          .watchDueCountForPair(userId, pair.$1, pair.$2);
    });

/// Known words and all the words of one language pair, for Today's last line.
final knownWordsProvider = StreamProvider.autoDispose
    .family<({int known, int total}), (String, String)>((ref, pair) {
      final userId = ref.watch(localOwnerIdProvider) ?? '';
      if (userId.isEmpty) return Stream.value((known: 0, total: 0));
      return ref
          .watch(progressDaoProvider)
          .watchKnownWords(userId, pair.$1, pair.$2);
    });

/// The words of one language pair with their state, for the word pond.
final pondWordsProvider = StreamProvider.autoDispose
    .family<List<PondWord>, (String, String)>((ref, pair) {
      final userId = ref.watch(localOwnerIdProvider) ?? '';
      if (userId.isEmpty) return Stream.value(const []);
      return ref
          .watch(progressDaoProvider)
          .watchPondWords(userId, pair.$1, pair.$2);
    });

/// Words and known words of every list, by list id.
final listProgressProvider =
    StreamProvider.autoDispose<Map<String, ListProgress>>((ref) {
      final userId = ref.watch(localOwnerIdProvider) ?? '';
      if (userId.isEmpty) return Stream.value(const {});
      return ref.watch(progressDaoProvider).watchListProgress(userId);
    });

/// Ids of the known words of one list.
final knownConceptsProvider = StreamProvider.autoDispose
    .family<Set<String>, String>((ref, listId) {
      final userId = ref.watch(localOwnerIdProvider) ?? '';
      if (userId.isEmpty) return Stream.value(const {});
      return ref.watch(progressDaoProvider).watchKnownConcepts(userId, listId);
    });

const _kTestMode = bool.fromEnvironment('TEST_MODE');

// Pulls the user's lists from Supabase into the local DB on login.
// Watchers (myListsProvider) update automatically when Drift rows change.
// Skipped in TEST_MODE — tests create their own isolated data and the sync
// can queue hundreds of Drift writes that block quiz card loading.
final syncOnLoginProvider = FutureProvider<void>((ref) async {
  if (_kTestMode) return;
  // Sync belongs to an account: V1 has none, so nothing is pulled.
  final userId = ref.watch(currentUserProvider.select((user) => user?.id));
  if (userId == null || userId.isEmpty) return;
  await ref.watch(vocabularyRepositoryProvider).syncFromRemote();
});

/// The pair-aware starter seeder (assets/seed/vocab/ catalog). Composed here
/// so both the login path and the create-list path share one instance.
final starterSeederProvider = Provider<StarterSeeder>(
  (ref) => StarterSeeder(
    bundle: rootBundle,
    repo: ref.watch(vocabularyRepositoryProvider),
    listDao: ref.watch(vocabularyListDaoProvider),
    conceptDao: ref.watch(conceptDaoProvider),
    userId: ref.watch(localOwnerIdProvider) ?? '',
    uiLocale: Intl.defaultLocale,
  ),
);

/// Seeds the starter curriculum for the user's current default pair. The
/// starter lists are also the grammar lessons' prerequisites, so every
/// studied pair must have them. Runs AFTER the pull sync so an existing
/// account's lists arrive first; StarterSeeder itself is idempotent (per-pair
/// flag, dedup by seed_id, per-concept top-up — see its doc comment) and
/// adopts/heals lists seeded by the old name-keyed fr→ko pipeline.
/// Re-runs whenever the default pair changes (ref.watch), and
/// ListActionsNotifier.createList seeds any new pair a list is created with.
/// Skipped in TEST_MODE — E2E owns its own data.
final seedStarterListsProvider = FutureProvider<void>((ref) async {
  if (_kTestMode) return;
  final userId = ref.watch(localOwnerIdProvider);
  if (userId == null || userId.isEmpty) return;
  // The learner has not chosen their languages yet: nothing to prepare (OFF-03).
  final firstLaunch = ref.watch(firstLaunchProvider.future);
  ref.watch(defaultPairProvider);
  final pairRestored = ref.read(defaultPairProvider.notifier).restored;
  final seeder = ref.watch(starterSeederProvider);
  var active = true;
  ref.onDispose(() => active = false);
  if (await firstLaunch || !active) return;
  // A remote pull improves an existing account, but must not prevent a new
  // user (or an offline user) from receiving the bundled starter curriculum.
  try {
    await ref.watch(syncOnLoginProvider.future);
  } catch (_) {
    // The local database remains usable; a later reconnect retries the pull.
  }

  await pairRestored;
  if (!active || !isLocalOwner(ref, userId)) return;
  final pair = ref.read(defaultPairProvider);
  await seeder.ensureSeededForPair(pair.$1, pair.$2);
});

/// Outbound sync (the isSynced flags are the queue — see data/sync/push_sync).
final pushSyncProvider = Provider<PushSync>(
  (ref) => PushSync(
    ref.watch(vocabularyListDaoProvider),
    ref.watch(conceptDaoProvider),
    ref.watch(progressDaoProvider),
    ref.watch(appDatabaseProvider).reviewEventDao,
    ref.watch(vocabularyRemoteProvider),
    userId: ref.watch(currentUserProvider.select((user) => user?.id)) ?? '',
  ),
);

/// Committed local edits wake the scheduler. The sync flags are the durable queue.
final outboundMutationsProvider = StreamProvider<void>((ref) {
  final userId = ref.watch(currentUserProvider.select((user) => user?.id));
  if (userId == null) return const Stream.empty();
  return ref.watch(appDatabaseProvider).watchOutboundMutations(userId);
});

final listActionsProvider = NotifierProvider<ListActionsNotifier, void>(
  ListActionsNotifier.new,
);

class ListActionsNotifier extends Notifier<void> {
  @override
  void build() {}

  VocabularyRepository get _repo => ref.read(vocabularyRepositoryProvider);

  /// Work started for the local profile [userId] stays valid while that
  /// profile and the repository built for it are current. With accounts
  /// (V2), a sign-out or an account switch in the meantime also ends it.
  bool Function() _captureSession(String? userId, VocabularyRepository repo) {
    final identity = ref.read(accountsEnabledProvider)
        ? ref.read(authSessionIdentityProvider)
        : null;
    final token = identity?.token;
    return () =>
        isLocalOwner(ref, userId) &&
        (identity == null || identity.matches(token!, userId!)) &&
        identical(repo, _repo);
  }

  Future<Result<VocabularyList>> createList(
    String name,
    String? description, {
    String langA = 'fr',
    String langB = 'ko',
  }) async {
    if (ref.read(commercialLimitsProvider)) {
      // Only USER-created lists count against the free quota — seeded starter
      // lists and premium packs are exempt (product decision 2026-07-04).
      final count =
          ref
              .read(myListsProvider)
              .valueOrNull
              ?.where((l) => l.origin == 'user')
              .length ??
          0;
      if (count >= AppConfig.maxFreeVocabLists) {
        return const Failure(
          QuotaExceededException(
            'Free plan includes ${AppConfig.maxFreeVocabLists} lists. Upgrade to create more.',
          ),
        );
      }
    }
    final repo = _repo;
    final userId = ref.read(localOwnerIdProvider);
    if (userId == null || userId.isEmpty) {
      // The local profile is created before the home screen; nothing to
      // save it under yet.
      return const Failure(StorageException('The local profile is not ready'));
    }
    final isCurrent = _captureSession(userId, repo);
    if (!isCurrent()) return const Failure(PermissionException());
    StarterSeeder? starterSeeder;
    if (!_kTestMode) {
      try {
        starterSeeder = ref.read(starterSeederProvider);
      } catch (error) {
        debugPrint('pair seeding unavailable: $error');
      }
    }
    final seeder = starterSeeder;
    final result = await repo.createList(
      name: name,
      description: description,
      langA: langA,
      langB: langB,
    );
    if (result is Success<VocabularyList> && seeder != null && isCurrent()) {
      // First list in a new pair → that pair's starter curriculum appears
      // alongside it (idempotent; no-op for already-seeded pairs). Fire and
      // forget: a failure here must not break list creation — the login-path
      // seeder retries on next app open (per-pair flag still unset).
      unawaited(
        Future<void>(() async {
          if (isCurrent()) await seeder.ensureSeededForPair(langA, langB);
        }).catchError((Object e) => debugPrint('pair seeding failed: $e')),
      );
    }
    return result;
  }

  Future<Result<VocabularyList>> renameList(String listId, String newName) =>
      _repo.renameList(listId, newName);

  Future<Result<void>> deleteList(String listId) => _repo.deleteList(listId);

  Future<List<WordPairSuggestion>?> getSuggestionContext(
    String listId, {
    required (String, String) expectedPair,
  }) async {
    final userId = ref.read(localOwnerIdProvider);
    final repo = _repo;
    final isCurrent = _captureSession(userId, repo);
    if (!isCurrent()) return null;
    final sample = await repo.getWordPairSample(
      listId,
      limit: VocabAssistantDataSource.maxContextItems,
      expectedPair: expectedPair,
    );
    if (sample == null || !isCurrent()) return null;
    final confirmed = (await repo.getListById(listId)).valueOrNull;
    if (!isCurrent() ||
        confirmed?.ownerId != userId ||
        (confirmed?.langA, confirmed?.langB) != expectedPair) {
      return null;
    }
    return VocabAssistantDataSource.boundSuggestionContext(
      sourceLang: expectedPair.$1,
      targetLang: expectedPair.$2,
      pairs: sample.map(
        (pair) => WordPairSuggestion(source: pair.source, target: pair.target),
      ),
    );
  }

  Future<Result<Concept>> addConcept({
    required String listId,
    required String wordA,
    required String wordB,
    (String, String)? expectedPair,
    String? notes,
    String? category,
  }) async {
    final repo = _repo;
    final userId = ref.read(localOwnerIdProvider);
    final isCurrent = _captureSession(userId, repo);
    if (!isCurrent()) return const Failure(PermissionException());
    final Result<VocabularyList> listResult;
    try {
      listResult = await repo.getListById(listId);
    } catch (error) {
      return Failure(StorageException(error.toString()));
    }
    if (!isCurrent()) return const Failure(PermissionException());
    if (listResult case Failure(:final exception)) return Failure(exception);
    final list = listResult.valueOrNull!;
    final pair = (list.langA, list.langB);
    if (expectedPair != null && expectedPair != pair) {
      return const Failure(ValidationException('List language pair changed'));
    }
    if (ref.read(commercialLimitsProvider) &&
        list.wordCount >= AppConfig.maxFreeWordsPerList) {
      return const Failure(
        QuotaExceededException(
          'Free plan includes ${AppConfig.maxFreeWordsPerList} words per list. Upgrade for unlimited words.',
        ),
      );
    }
    return repo.addConceptWithVariants(
      listId: listId,
      wordA: wordA,
      wordB: wordB,
      langA: pair.$1,
      langB: pair.$2,
      notes: notes,
      category: category,
    );
  }

  Future<Result<void>> deleteConcept(String conceptId) =>
      _repo.deleteConcept(conceptId);

  Future<Result<void>> reorderWords(String listId, List<String> conceptIds) =>
      _repo.reorderWords(listId, conceptIds);

  Future<Result<void>> updateVariants({
    required String listId,
    required WordVariant variantA,
    required WordVariant variantB,
    required String wordA,
    required String wordB,
  }) => _repo.updateWordPair(
    listId: listId,
    variantA: variantA,
    variantB: variantB,
    wordA: wordA,
    wordB: wordB,
  );

  // Returns an error message on failure, null on success.
  Future<String?> exportList(
    String listId,
    String listName, {
    required Rect? Function() shareOrigin,
  }) async {
    const cancelled = PermissionException();
    final userId = ref.read(localOwnerIdProvider);
    final repo = _repo;
    final isCurrent = _captureSession(userId, repo);
    if (!isCurrent()) return cancelled.message;
    final result = await repo.exportToJson(listId);
    if (!isCurrent()) return cancelled.message;
    if (result.isFailure) {
      return result.exceptionOrNull?.message ?? 'Export failed';
    }
    Directory? stagingDirectory;
    var shareStarted = false;
    try {
      final jsonStr = jsonEncode(result.valueOrNull!);
      final dir = await getTemporaryDirectory();
      if (!isCurrent()) return cancelled.message;
      // Keep concurrent exports with the same display name in separate files.
      stagingDirectory = await dir.createTemp('ponderin-export-');
      if (!isCurrent()) return cancelled.message;
      final safeName = listName.replaceAll(RegExp(r'[^\w ]'), '_').trim();
      final file = File('${stagingDirectory.path}/${safeName}_ponderin.json');
      await file.writeAsString(jsonStr);
      if (!isCurrent()) return cancelled.message;
      final origin = shareOrigin();
      if (origin == null || origin.isEmpty || !origin.isFinite) {
        return cancelled.message;
      }
      shareStarted = true;
      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'application/json')],
        subject: '$listName — PonderIn',
        sharePositionOrigin: origin,
      );
      return null;
    } catch (_) {
      return 'Export failed';
    } finally {
      if (!shareStarted && stagingDirectory != null) {
        try {
          await stagingDirectory.delete(recursive: true);
        } on FileSystemException catch (e) {
          debugPrint('Discarded export cleanup failed: $e');
        }
      }
    }
  }

  /// Largest list file accepted by [importList]. An exported list of several
  /// thousand words stays far below it.
  static const maxImportFileBytes = 5 * 1024 * 1024;

  /// Whether [json] has the shape of a file written by `exportToJson`: a
  /// version number and a `list` object with a name and a list of concepts
  /// (possibly empty). Another app's JSON, even with a `list` object, is not.
  /// Deeper fields of the wrong type are refused by the repository.
  static bool isListExport(Object? json) => switch (json) {
    <String, dynamic>{
      'version': int(),
      'list': {'name': String(), 'concepts': List()},
    } =>
      true,
    _ => false,
  };

  // Returns null if the user cancelled, Result<VocabularyList> otherwise.
  Future<Result<VocabularyList>?> importList() async {
    final repo = _repo;
    final userId = ref.read(localOwnerIdProvider);
    final isCurrent = _captureSession(userId, repo);
    if (!isCurrent()) return const Failure(PermissionException());
    final FilePickerResult? picked;
    try {
      picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
    } catch (_) {
      // Already open, no file app, or a platform error.
      if (!isCurrent()) return const Failure(PermissionException());
      return const Failure(
        ImportException(ImportFailureReason.pickerUnavailable),
      );
    }
    if (!isCurrent()) return const Failure(PermissionException());
    if (picked == null || picked.files.isEmpty) return null;

    final path = picked.files.single.path;
    if (path == null) {
      return const Failure(ImportException(ImportFailureReason.unreadable));
    }

    final Object? decoded;
    try {
      final file = File(path);
      final length = await file.length();
      if (!isCurrent()) return const Failure(PermissionException());
      if (length > maxImportFileBytes) {
        return const Failure(ImportException(ImportFailureReason.tooLarge));
      }
      final content = await file.readAsString();
      if (!isCurrent()) return const Failure(PermissionException());
      decoded = jsonDecode(content);
    } catch (_) {
      // Missing, empty, damaged or not UTF-8.
      if (!isCurrent()) return const Failure(PermissionException());
      return const Failure(ImportException(ImportFailureReason.unreadable));
    }
    if (!isListExport(decoded)) {
      return const Failure(ImportException(ImportFailureReason.notAnExport));
    }

    final Result<VocabularyList> result;
    try {
      result = await repo.importFromJson(decoded as Map<String, dynamic>);
    } catch (_) {
      if (!isCurrent()) return const Failure(PermissionException());
      return const Failure(ImportException(ImportFailureReason.saveFailed));
    }
    if (!isCurrent()) return const Failure(PermissionException());
    return switch (result.exceptionOrNull) {
      null || PermissionException() || AuthException() => result,
      ValidationException() => const Failure(
        ImportException(ImportFailureReason.notAnExport),
      ),
      _ => const Failure(ImportException(ImportFailureReason.saveFailed)),
    };
  }

  // Generates a share token, saves it, and opens the native share sheet.
  Future<Result<String>> generateAndShareLink(
    String listId,
    String listName, {
    required Rect? Function() shareOrigin,
  }) async {
    final userId = ref.read(localOwnerIdProvider);
    final repo = _repo;
    final isCurrent = _captureSession(userId, repo);
    if (!isCurrent()) return const Failure(PermissionException());
    final push = ref.read(pushSyncProvider);
    final dao = ref.read(vocabularyListDaoProvider);
    try {
      final result = await repo.generateShareLink(listId);
      if (!isCurrent()) return const Failure(PermissionException());
      if (result.isFailure) return result;
      final canonical = (await repo.getListById(listId)).valueOrNull;
      if (!isCurrent()) return const Failure(PermissionException());
      if (canonical == null) {
        return const Failure(NotFoundException('List not found'));
      }
      if (canonical.ownerId != userId) {
        return const Failure(PermissionException());
      }
      // Wait for this list and its content to become remotely visible.
      await push.pushList(canonical.id);
      if (!isCurrent()) return const Failure(PermissionException());
      final link = result.valueOrNull!;
      final token = Uri.parse(link).queryParameters['token'];
      final acknowledged = await dao.transaction(() async {
        final list = await dao.getById(canonical.id);
        return token != null &&
            list != null &&
            list.ownerId == userId &&
            !list.isDeleted &&
            list.isSynced &&
            list.shareToken == token &&
            list.visibility == 'public' &&
            !await dao.hasPendingContents(canonical.id);
      });
      if (!isCurrent()) return const Failure(PermissionException());
      if (!acknowledged) {
        return const Failure(
          NetworkException(
            'The list must finish syncing before its link can be shared.',
          ),
        );
      }
      final origin = shareOrigin();
      if (origin == null || origin.isEmpty || !origin.isFinite) {
        return const Failure(PermissionException());
      }
      await Share.share(
        link,
        subject: '$listName — PonderIn',
        sharePositionOrigin: origin,
      );
      return result;
    } catch (_) {
      return isCurrent()
          ? const Failure(StorageException())
          : const Failure(PermissionException());
    }
  }

  // Imports a publicly shared list by its share token (from a deep link).
  ({Future<Result<VocabularyList>> result, bool Function() isCurrent})
  importFromLink(String token) {
    final repo = _repo;
    final userId = ref.read(localOwnerIdProvider);
    final isCurrent = _captureSession(userId, repo);
    Future<Result<VocabularyList>> run() async {
      if (!isCurrent()) return const Failure(PermissionException());
      final result = await repo.importFromShareToken(token);
      final list = result.valueOrNull;
      if (!isCurrent() || (list != null && list.ownerId != userId)) {
        return const Failure(PermissionException());
      }
      return result;
    }

    return (result: run(), isCurrent: isCurrent);
  }
}
