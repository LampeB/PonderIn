import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'pull_mutations.dart';
import 'tables/vocabulary_lists_table.dart';
import 'tables/concepts_table.dart';
import 'tables/word_variants_table.dart';
import 'tables/variant_progress_table.dart';
import 'tables/grammar_progress_table.dart';
import 'tables/quiz_sessions_table.dart';
import 'tables/quiz_study_days_table.dart';
import 'tables/shared_import_bootstrap_table.dart';
import 'tables/local_profile_table.dart';
import 'daos/local_profile_dao.dart';
import 'daos/vocabulary_list_dao.dart';
import 'daos/concept_dao.dart';
import 'daos/progress_dao.dart';
import 'daos/grammar_progress_dao.dart';
import 'daos/quiz_session_dao.dart';
import 'tables/review_events_table.dart';
import 'daos/review_event_dao.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    VocabularyListsTable,
    ConceptsTable,
    WordVariantsTable,
    VariantProgressTable,
    QuizSessionsTable,
    QuizStudyDaysTable,
    GrammarProgressTable,
    ReviewEventsTable,
    SharedImportBootstrapTable,
    LocalProfileTable,
  ],
  daos: [
    VocabularyListDao,
    ConceptDao,
    ProgressDao,
    QuizSessionDao,
    GrammarProgressDao,
    ReviewEventDao,
    LocalProfileDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  /// drift_flutter stores the database as `<storageName>.sqlite` (plus its
  /// journal files) in the application documents directory.
  static const storageName = 'vocab_kr_db';

  AppDatabase.forTesting(super.e);

  static String _outboundMutationKey(String userId) => 'outbound:$userId';

  Stream<void> watchOutboundMutations(String userId) => tableUpdates(
    TableUpdateQuery.onTableName(_outboundMutationKey(userId)),
  ).map((_) {});

  /// Drift publishes this account-scoped event when the outer transaction
  /// commits. The key has no backing table and requires no query from listeners.
  void notifyOutboundMutation(String userId) {
    if (userId.isNotEmpty) {
      notifyUpdates({TableUpdate(_outboundMutationKey(userId))});
    }
  }

  Future<T> writeOutbound<T>(String userId, Future<T> Function() write) =>
      transaction(() async {
        final result = await write();
        notifyOutboundMutation(userId);
        return result;
      });

  @override
  int get schemaVersion => 19;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await _createIndexes();
      await PullMutations.install(this);
    },
    onUpgrade: (m, from, to) async {
      // One transaction: a step that fails leaves the old database as it
      // was, so the next launch can run the whole upgrade again.
      await transaction(() async {
        if (from < 2) {
          await m.createTable(quizSessionsTable);
          await customStatement(
            'CREATE INDEX IF NOT EXISTS idx_sessions_user '
            'ON quiz_sessions(user_id, completed_at)',
          );
        }
        if (from < 3) {
          // Language pair per list (generic-language-pairs epic); existing
          // lists are all FR/KR.
          await m.addColumn(vocabularyListsTable, vocabularyListsTable.langA);
          await m.addColumn(vocabularyListsTable, vocabularyListsTable.langB);
        }
        if (from < 4) {
          // Generic direction storage ('fr>ko') replaces the legacy enum
          // names. QuizDirection.parse still accepts the old form, but
          // queries compare exact strings — so rewrite in place.
          await customStatement(
            "UPDATE variant_progress SET direction = 'fr>ko' WHERE direction = 'frToKo'",
          );
          await customStatement(
            "UPDATE variant_progress SET direction = 'ko>fr' WHERE direction = 'koToFr'",
          );
        }
        if (from < 5) {
          // The sync_queue table never got a consumer — the isSynced flags
          // won as the outbound-queue mechanism (see data/sync/push_sync).
          await customStatement('DROP TABLE IF EXISTS sync_queue');
        }
        if (from < 6) {
          // List origin: user-created vs seeded starter vs premium packs.
          // Only 'user' lists count against the free quota.
          await m.addColumn(vocabularyListsTable, vocabularyListsTable.origin);
        }
        if (from < 7) {
          // Per-rule grammar mastery (the grammar feature's stage-2 gate).
          await m.createTable(grammarProgressTable);
        }
        if (from < 8) {
          // Per-answer review-event log (stats dashboard observability).
          await m.createTable(reviewEventsTable);
          await customStatement(
            'CREATE INDEX IF NOT EXISTS idx_review_events_user '
            'ON review_events(user_id, created_at)',
          );
          await customStatement(
            'CREATE INDEX IF NOT EXISTS idx_review_events_unsynced '
            'ON review_events(is_synced)',
          );
        }
        if (from < 9) {
          // Multi-language seed epic: per-variant example sentences (in the
          // variant's own language) replace the fr/ko-specific columns on
          // concepts; seed ids give seeded lists/concepts a stable identity
          // for dedup and top-up.
          await m.addColumn(wordVariantsTable, wordVariantsTable.example);
          await m.addColumn(vocabularyListsTable, vocabularyListsTable.seedId);
          await m.addColumn(conceptsTable, conceptsTable.seedId);
          // Backfill: copy the legacy per-concept examples onto the primary
          // fr/ko variants they belong to.
          await customStatement('''
                UPDATE word_variants SET example = (
                  SELECT CASE word_variants.lang_code
                    WHEN 'fr' THEN c.example_fr
                    WHEN 'ko' THEN c.example_ko
                  END
                  FROM concepts c WHERE c.id = word_variants.concept_id
                )
                WHERE example IS NULL
                  AND is_primary = 1
                  AND lang_code IN ('fr', 'ko')
              ''');
        }
        if (from < 10) {
          // Server-rendered audio is immutable and addressed by its Storage
          // object path. Keeping it on the variant lets every quiz use the
          // file directly, without a per-card TTS request.
          await m.addColumn(wordVariantsTable, wordVariantsTable.audioPath);
        }
        if (from < 11) {
          await m.addColumn(
            vocabularyListsTable,
            vocabularyListsTable.importedFromShareToken,
          );
          // Keep the latest pending local version of a business key. Older
          // duplicate UUIDs arose when two devices first reviewed offline.
          await customStatement(
            '''DELETE FROM variant_progress WHERE id NOT IN (
                SELECT id FROM (SELECT id, ROW_NUMBER() OVER (
                  PARTITION BY user_id, variant_id, direction
                  ORDER BY is_synced ASC, updated_at DESC, reps DESC, id) AS rank
                  FROM variant_progress) WHERE rank = 1)''',
          );
          await customStatement(
            'CREATE UNIQUE INDEX IF NOT EXISTS idx_progress_identity ON variant_progress(user_id, variant_id, direction)',
          );
        }
        if (from < 12) await m.createTable(sharedImportBootstrapTable);
        if (from < 13) {
          await vocabularyListDao.quarantineLegacyShares(
            previouslyRewritten: from >= 11,
          );
        }
        // Older histories only have an instant, without the original civil day.
        if (from < 14) await m.createTable(quizStudyDaysTable);
        if (from < 15) {
          await _createIndexes();
          // These older flags-only indexes are covered by the pending indexes.
          await customStatement('DROP INDEX IF EXISTS idx_progress_unsynced');
          await customStatement(
            'DROP INDEX IF EXISTS idx_review_events_unsynced',
          );
        }
        if (from < 16) await PullMutations.install(this);
        // The V1 local identity (V1-03). Additive: no data row changes.
        // `CREATE TABLE IF NOT EXISTS`, so a file that an older build opened
        // (version set back to 16, table and profile kept) upgrades again
        // and keeps its profile.
        if (from < 17) await m.createTable(localProfileTable);
        // The order the learner gives to the words of a list. The column is
        // already there in a file that an older build opened meanwhile.
        if (from < 18) {
          final columns = await customSelect(
            'PRAGMA table_info(concepts)',
          ).get();
          if (!columns.any((c) => c.read<String>('name') == 'position')) {
            await m.addColumn(conceptsTable, conceptsTable.position);
          }
        }
        // The words of each session, for its summary in the history.
        if (from < 19) {
          final columns = await customSelect(
            'PRAGMA table_info(quiz_sessions)',
          ).get();
          if (!columns.any((c) => c.read<String>('name') == 'words')) {
            await m.addColumn(quizSessionsTable, quizSessionsTable.words);
          }
        }
        // Drift writes the new version only after this transaction commits:
        // an app killed in between would leave the new schema under the old
        // version, and every launch would replay the steps and fail. Commit
        // the version with the schema instead.
        await customStatement('PRAGMA user_version = $to');
      });
    },
  );

  Future<void> _createIndexes() async {
    await customStatement(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_progress_identity ON variant_progress(user_id, variant_id, direction)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_concepts_list_id ON concepts(list_id)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_variants_concept_id ON word_variants(concept_id, lang_code)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_progress_user_next ON variant_progress(user_id, next_review)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_sessions_user '
      'ON quiz_sessions(user_id, completed_at)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_review_events_user '
      'ON review_events(user_id, created_at)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_lists_pending '
      'ON vocabulary_lists(is_synced, owner_id, id)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_concepts_pending '
      'ON concepts(is_synced, list_id)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_variants_pending '
      'ON word_variants(is_synced, concept_id)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_progress_pending '
      'ON variant_progress(is_synced, user_id)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_review_events_pending '
      'ON review_events(is_synced, user_id)',
    );
  }

  static QueryExecutor _openConnection() {
    return driftDatabase(name: storageName);
  }
}
