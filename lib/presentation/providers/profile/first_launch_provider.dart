import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../data/datasources/local/daos/local_profile_dao.dart';
import '../auth/auth_provider.dart' show accountsEnabledProvider;
import '../lists/vocabulary_provider.dart' show appDatabaseProvider;
import '../script/script_provider.dart' show ScriptBestScores;
import 'local_profile_provider.dart';

/// Whether the learner still has to choose their languages on the first launch
/// screen (OFF-01). Until then no starter list is prepared (OFF-03).
///
/// A phone that already holds answers, sessions, exercises or lists of its own skips that
/// screen, even if its profile was created before the screen existed. Always
/// false with accounts (V2), which have their own welcome screen.
final firstLaunchProvider = AsyncNotifierProvider<FirstLaunchNotifier, bool>(
  FirstLaunchNotifier.new,
);

class FirstLaunchNotifier extends AsyncNotifier<bool> {
  /// Saved on the device once the learner has started.
  static const doneKey = 'first_launch_done';

  @override
  Future<bool> build() async {
    if (ref.watch(accountsEnabledProvider)) return false;
    final db = ref.watch(appDatabaseProvider);
    final profile = await ref.watch(localProfileProvider.future);
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(doneKey) ?? false) return false;
    return profile.source == LocalProfileSource.created.value &&
        !ScriptBestScores.anyIn(prefs) &&
        !await db.localProfileDao.hasOwnData(profile.id);
  }

  /// The learner has chosen their languages and starts. A refused write does
  /// not stop them: at worst, the screen shows again at the next launch.
  Future<void> finish() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(doneKey, true);
    } catch (error) {
      debugPrint('first launch not saved: $error');
    }
    state = const AsyncData(false);
  }
}
