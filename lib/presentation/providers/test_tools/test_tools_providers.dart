import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/datasources/remote/test_tools_remote.dart';
import '../../../services/test_tools/mark_list_known.dart';
import '../../../services/test_tools/reset_progress.dart';
import '../auth/auth_provider.dart';
import '../profile/local_profile_provider.dart';
import '../lists/vocabulary_provider.dart';
import '../quiz/quiz_provider.dart';

/// Test tools only (docs/test-tools.md). Reference these providers only
/// behind `testToolsCompiled && testToolsEnabled`, so production builds drop
/// them with the screen.
final markListKnownProvider = Provider<MarkListKnown>(
  (ref) => MarkListKnown(
    ref.watch(progressRepositoryProvider),
    ref.watch(localOwnerIdProvider) ?? '',
  ),
);

/// Resets the word progress of the local profile. In V1, with no account
/// (AppConfig.accountsEnabled), the reset is local only: no server delete and
/// no pull (docs/plans/2026-12-18-local-identity.md, scope of resets).
final resetProgressProvider = Provider<ResetProgress>((ref) {
  final userId = ref.watch(localOwnerIdProvider);
  final accounts = ref.watch(accountsEnabledProvider);
  final remote = accounts
      ? TestToolsRemote(ref.watch(supabaseClientProvider))
      : null;
  final progress = ref.watch(progressDaoProvider);
  final push = ref.watch(pushSyncProvider);
  final vocabulary = ref.watch(vocabularyRepositoryProvider);
  final writes = ref.watch(progressWriteGateProvider);
  return ResetProgress(
    // No push and no local progress write while the reset runs.
    pauseSync: (body) => push.whilePaused(() => writes.closedDuring(body)),
    awaitPull: accounts ? vocabulary.syncFromRemote : () async {},
    deleteRemote: () async {
      if (remote == null) return;
      if (userId == null) throw StateError('No local profile.');
      await remote.deleteAllProgress(userId);
    },
    deleteLocal: () async {
      if (userId == null) throw StateError('No local profile.');
      return progress.deleteAllProgress(userId: userId);
    },
  );
});

/// One progress-writing test tool at a time (« Marquer connue » or
/// « Remettre à zéro »): a mark still writing its cards could otherwise
/// recreate progress after a reset ran. Kept outside the screen so leaving it
/// mid-action does not free the next one early.
final testToolsBusyProvider = StateProvider<bool>((_) => false);
