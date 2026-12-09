/// Test tools (docs/test-tools.md): resets the word progress of the signed-in
/// account, on the server and on this device, so every word is a NEW card
/// again and grammar lessons lock again. Lists, review history, the streak and
/// passed grammar lessons are kept.
///
/// Sync never propagates a deletion: a local-only delete would come back with
/// the next pull. The server copy is therefore deleted first, then the local
/// one, then both again: a pending local row pushed, or a server row pulled,
/// while the first pass ran is caught by the second.
class ResetProgress {
  ResetProgress({required this.deleteRemote, required this.deleteLocal});

  final Future<void> Function() deleteRemote;
  final Future<int> Function() deleteLocal;

  /// Returns the number of progress rows deleted on this device. Throws when
  /// the server delete fails, before touching local data, so a failure never
  /// leaves the device reset while the server still holds the progress.
  Future<int> call() async {
    await deleteRemote();
    final deleted = await deleteLocal();
    await deleteRemote();
    return deleted + await deleteLocal();
  }
}
