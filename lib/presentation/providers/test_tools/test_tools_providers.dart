import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/datasources/remote/test_tools_remote.dart';
import '../../../services/test_tools/mark_list_known.dart';
import '../../../services/test_tools/reset_progress.dart';
import '../auth/auth_provider.dart';
import '../lists/vocabulary_provider.dart';
import '../quiz/quiz_provider.dart';

/// Test tools only (docs/test-tools.md). Reference these providers only
/// behind `testToolsCompiled && testToolsEnabled`, so production builds drop
/// them with the screen.
final markListKnownProvider = Provider<MarkListKnown>(
  (ref) => MarkListKnown(
    ref.watch(progressRepositoryProvider),
    ref.watch(currentUserProvider)?.id ?? '',
  ),
);

final resetProgressProvider = Provider<ResetProgress>((ref) {
  final userId = ref.watch(currentUserProvider)?.id;
  final remote = TestToolsRemote(ref.watch(supabaseClientProvider));
  final progress = ref.watch(progressDaoProvider);
  final push = ref.watch(pushSyncProvider);
  final vocabulary = ref.watch(vocabularyRepositoryProvider);
  return ResetProgress(
    pauseSync: push.whilePaused,
    awaitPull: vocabulary.syncFromRemote,
    deleteRemote: () async {
      if (userId == null) throw StateError('No signed-in account.');
      await remote.deleteAllProgress(userId);
    },
    deleteLocal: () async {
      if (userId == null) throw StateError('No signed-in account.');
      return progress.deleteAllProgress(userId: userId);
    },
  );
});
