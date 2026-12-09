/// Test tools (docs/test-tools.md): resets the word progress of the signed-in
/// account, on the server and on this device, so every word is a NEW card
/// again and grammar lessons lock again. Lists, review history, the streak and
/// passed grammar lessons are kept.
///
/// Sync never propagates a deletion: a local-only delete would come back with
/// the next pull. The server copy is therefore deleted first, then the local
/// one, while outbound sync is paused ([pauseSync], `PushSync.whilePaused`):
/// a push in flight ends before, and none starts until both are gone. A pull
/// in flight cannot bring rows back either: the local delete bumps the pull
/// mutation clock of each row, and a pull skips any row changed locally since
/// it read the server (`PullMutations`).
class ResetProgress {
  ResetProgress({
    required this.deleteRemote,
    required this.deleteLocal,
    this.pauseSync = _noPause,
  });

  final Future<void> Function() deleteRemote;
  final Future<int> Function() deleteLocal;
  final Future<int> Function(Future<int> Function() body) pauseSync;

  static Future<int> _noPause(Future<int> Function() body) => body();

  /// Returns the number of progress rows deleted on this device. Throws when
  /// the server delete fails, before touching local data, so a failure never
  /// leaves the device reset while the server still holds the progress.
  Future<int> call() => pauseSync(() async {
    await deleteRemote();
    return deleteLocal();
  });
}
