import 'dart:async' show Completer;

/// Lets the test tools' progress reset (docs/test-tools.md, lot 3) run alone
/// against every local progress write made through `ProgressRepositoryImpl`
/// (quiz answers, voice answers, « Marquer connue »).
///
/// [closedDuring] waits for the writes in flight, then runs its body while
/// any new [write] is refused with a [ProgressWritesClosed]: an answer given
/// during the reset is dropped rather than recreating progress after it.
class ProgressWriteGate {
  Completer<void>? _closed;
  Completer<void>? _drained;
  var _inFlight = 0;

  Future<T> write<T>(Future<T> Function() body) async {
    if (_closed != null) throw const ProgressWritesClosed();
    _inFlight++;
    try {
      return await body();
    } finally {
      if (--_inFlight == 0) {
        _drained?.complete();
        _drained = null;
      }
    }
  }

  Future<T> closedDuring<T>(Future<T> Function() body) async {
    if (_closed != null) throw StateError('Progress writes already closed.');
    final closed = _closed = Completer<void>();
    try {
      if (_inFlight > 0) await (_drained ??= Completer<void>()).future;
      return await body();
    } finally {
      _closed = null;
      closed.complete();
    }
  }
}

class ProgressWritesClosed implements Exception {
  const ProgressWritesClosed();

  @override
  String toString() => 'Progress writes are closed during a progress reset.';
}
