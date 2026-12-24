import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/services/notifications/notification_service.dart';

/// Puts the app back as just installed, before app.main() so that nothing can
/// write again what is cleared. It stands in for the Android app-data wipe,
/// which no longer runs between scenarios: database (local profile included),
/// preferences, app files, caches and scheduled notifications.
Future<void> resetLocalData() async {
  if (!const bool.fromEnvironment('TEST_MODE')) {
    throw StateError('The E2E reset erases the app data: TEST_MODE only.');
  }
  final database = AppDatabase();
  try {
    await resetLocalDatabase(database);
  } finally {
    await database.close();
  }
  final prefs = await SharedPreferences.getInstance();
  if (!await prefs.clear()) throw StateError('E2E preference reset failed.');
  await prefs.reload();
  if (prefs.getKeys().isNotEmpty) throw StateError('E2E preferences remain.');

  await resetLocalFiles();
  // init() is idempotent: app.main() reuses this initialised instance.
  final notifications = NotificationService.instance;
  await notifications.init();
  await notifications.cancelAll();
}

/// Empties the app's own directories, as the Android wipe did: documents
/// (audio cache, STT corpus), support (Whisper model, fonts), cache (temporary
/// recordings) and the app-specific external directory (STT debug log). The
/// database files stay: [resetLocalDatabase] has already emptied them.
Future<void> resetLocalFiles() async {
  await clearDirectoryContents(
    await getApplicationDocumentsDirectory(),
    keep: (name) => name.startsWith('${AppDatabase.storageName}.sqlite'),
  );
  await clearDirectoryContents(await getApplicationSupportDirectory());
  await clearDirectoryContents(await getTemporaryDirectory());
  if (Platform.isAndroid) {
    final external = await getExternalStorageDirectory();
    if (external != null) await clearDirectoryContents(external);
  }
}

/// Deletes every entry of [directory] except those whose name [keep] accepts,
/// then checks that nothing else remains. A missing directory is already empty.
Future<void> clearDirectoryContents(
  Directory directory, {
  bool Function(String name)? keep,
}) async {
  if (!await directory.exists()) return;
  bool kept(FileSystemEntity entity) =>
      keep?.call(p.basename(entity.path)) ?? false;
  await for (final entity in directory.list(followLinks: false)) {
    if (!kept(entity)) await entity.delete(recursive: true);
  }
  if (await directory.list(followLinks: false).any((e) => !kept(e))) {
    throw StateError('E2E file reset failed: ${directory.path}');
  }
}

/// Separate seam for verifying FK ordering and rollback against real SQLite.
Future<void> resetLocalDatabase(AppDatabase database) async {
  await database.transaction(() async {
    // Child tables precede vocabulary parents; includes local-only history.
    for (final table in database.allTables.toList().reversed) {
      await database.delete(table).go();
    }
    for (final table in database.allTables) {
      if ((await database.select(table).get()).isNotEmpty) {
        throw StateError('E2E local database reset failed.');
      }
    }
  });
}
