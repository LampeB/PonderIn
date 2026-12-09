/// Test tools (docs/test-tools.md): resets the word progress of the signed-in
/// account, on the server and on this device, so every word is a NEW card
/// again and grammar lessons lock again. Lists, review history, the streak and
/// passed grammar lessons are kept.
///
/// Sync never propagates a deletion: a local-only delete would come back with
/// the next pull. Everything runs inside [pauseSync]: outbound sync is paused
/// (`PushSync.whilePaused`: a push in flight ends before, none starts until
/// the end) and local progress writes are closed (`ProgressWriteGate`: a
/// write in flight, such as a quiz answer, ends before; a new one is
/// refused). Two passes, server then device each time:
/// 1. the first pass erases what both sides hold;
/// 2. [awaitPull] then waits for the pull in flight (or runs one), so a row it
///    had already read on the server lands on the device before
/// 3. the second pass erases it, with anything another device pushed meanwhile.
/// A pulled row this device already held is skipped anyway: the local delete
/// bumps its pull mutation clock (`PullMutations`).
class ResetProgress {
  ResetProgress({
    required this.deleteRemote,
    required this.deleteLocal,
    this.awaitPull = _noPull,
    this.pauseSync = _noPause,
  });

  final Future<void> Function() deleteRemote;
  final Future<int> Function() deleteLocal;

  /// Waits for the pull in flight. Its failure does not stop the reset: the
  /// second pass still runs.
  final Future<void> Function() awaitPull;
  final Future<int> Function(Future<int> Function() body) pauseSync;

  static Future<void> _noPull() async {}
  static Future<int> _noPause(Future<int> Function() body) => body();

  /// Returns the number of progress rows the first pass deleted on this
  /// device. Throws when the first server delete fails, before touching local
  /// data, so that failure never leaves the device reset while the server
  /// still holds the progress.
  Future<int> call() => pauseSync(() async {
    await deleteRemote();
    final deleted = await deleteLocal();
    try {
      await awaitPull();
    } catch (_) {
      // Offline or failed pull: nothing more can arrive from it.
    }
    await deleteRemote();
    await deleteLocal();
    return deleted;
  });
}
