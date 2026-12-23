import 'dart:convert' show jsonDecode;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../../data/datasources/local/app_database.dart';
import '../lists/vocabulary_provider.dart';

/// The key under which supabase_flutter keeps the signed-in session in
/// SharedPreferences: `sb-<project ref>-auth-token`. The V1 build does not
/// know the project (V1-19: no Supabase address), so any project matches.
final _sessionStorageKey = RegExp(r'^sb-.+-auth-token$');

/// The user id of the last signed-in session still stored on the device, read
/// from what supabase_flutter left in SharedPreferences, without initialising
/// Supabase and without any request. Null when there is none, when sessions of
/// several projects are stored (nothing tells which one is the last), or when
/// it cannot be read.
Future<String?> readLastSessionOwner() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys().where(_sessionStorageKey.hasMatch).toList();
    if (keys.length != 1) return null;
    final stored = prefs.getString(keys.single);
    if (stored == null) return null;
    final session = jsonDecode(stored);
    if (session is! Map) return null;
    final user = session['user'];
    final id = user is Map ? user['id'] : null;
    return id is String && id.isNotEmpty ? id : null;
  } catch (_) {
    // A fixed message: the stored value, and a parser error quoting it, can
    // hold the session's access token.
    debugPrint('local profile: last session unreadable');
    return null;
  }
}

/// Reads the last signed-in session's user id. Tests replace it.
final lastSessionOwnerReaderProvider = Provider<Future<String?> Function()>(
  (_) => readLastSessionOwner,
);

/// The local profile of this install (V1-03): read, or created at the first
/// V1 launch by taking over the existing data, in one transaction
/// (docs/plans/2026-12-18-local-identity.md). Needs no account, no network
/// and no SDK.
final localProfileProvider = FutureProvider<LocalProfileTableData>((ref) async {
  final db = ref.watch(appDatabaseProvider);
  final lastSessionOwner = await ref.watch(lastSessionOwnerReaderProvider)();
  return db.localProfileDao.ensureProfile(
    lastSessionOwner: lastSessionOwner,
    newId: const Uuid().v4,
    now: DateTime.now(),
    onInventory: (owners, chosen) {
      // Counts and shortened owner ids only: no content, no e-mail.
      for (final owner in owners) {
        debugPrint('local profile inventory: $owner');
      }
      final taken = owners.where((owner) => owner.ownerId == chosen);
      debugPrint(
        taken.isEmpty
            ? 'local profile: new profile (no existing owner)'
            : 'local profile: took over owner ${taken.single.shortId}',
      );
    },
  );
});

/// The owner of every list and progress row V1 reads and writes: the local
/// profile id. Null until the profile is ready; providers that need an owner
/// treat null as "nothing yet", never as "every owner".
final localOwnerIdProvider = Provider<String?>(
  (ref) => ref.watch(localProfileProvider).valueOrNull?.id,
);

/// Lets a guard captured with [owner] check that the profile has not changed.
/// The profile never changes during a run in V1; the guard keeps the existing
/// stale-work checks meaningful if a test replaces it.
bool isLocalOwner(Ref ref, String? owner) =>
    owner != null &&
    owner.isNotEmpty &&
    ref.read(localOwnerIdProvider) == owner;
