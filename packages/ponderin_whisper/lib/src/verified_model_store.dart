import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';

/// The model is not on the device and no download was allowed.
class ModelNotInstalledException extends StateError {
  ModelNotInstalledException() : super('Whisper model is not installed');
}

/// The server sent a file that is not the pinned model. Downloading it again
/// would most likely fetch the same file, so only the user may ask for it.
class ModelRejectedException extends StateError {
  ModelRejectedException(super.message);
}

/// The download was stopped by [VerifiedModelStore.cancel].
class ModelDownloadCancelledException implements Exception {
  const ModelDownloadCancelledException();
}

/// Downloads a pinned model into an atomic, checksum-verified cache entry.
/// Concurrent callers for the same destination share one download. An invalid
/// or interrupted download never replaces a previously installed model.
class VerifiedModelStore {
  static final _pending = <String, _PendingDownload>{};

  /// Whether a file of the pinned size is already installed. This is a cheap
  /// check for the consent question (V1-23): [ensure] still verifies the
  /// checksum before the file is used.
  static Future<bool> isInstalled(File destination, int expectedBytes) async =>
      await destination.exists() && await destination.length() == expectedBytes;

  /// Whether the installed file is the pinned one, checksum included. Reads the
  /// whole file, in another isolate.
  static Future<bool> isVerified(
    File destination,
    String checksum,
    int expectedBytes,
  ) => _matches(destination, checksum, expectedBytes);

  /// Whether a download of this pinned [checksum] was refused: [ensure] makes no
  /// request until its `retry` is true.
  static Future<bool> isRejected(File destination, String checksum) async {
    final refusal = _refusal(destination);
    return await refusal.exists() && await refusal.readAsString() == checksum;
  }

  static File _refusal(File destination) =>
      File('${destination.path}.rejected');

  /// Stops the download of [destination], if one is in progress. Its callers
  /// get a [ModelDownloadCancelledException].
  static void cancel(File destination) =>
      _pending[destination.absolute.path]?.cancel();

  /// Returns the verified model, downloading it only when [allowDownload] is
  /// true. Without that consent a missing or invalid model fails with a
  /// [ModelNotInstalledException] and no network request is made.
  ///
  /// A downloaded file that is not the pinned one fails with a
  /// [ModelRejectedException]. The refusal is kept next to the model, across
  /// restarts: later calls fail the same way with no network request, until
  /// [retry] is true or the pinned checksum changes (app update).
  ///
  /// [onProgress] receives the bytes downloaded so far, 0 when it starts. A caller that joins a
  /// download in progress gets no progress of its own.
  Future<File> ensure({
    required File destination,
    required Uri source,
    required String checksum,
    required int expectedBytes,
    required bool allowDownload,
    bool retry = false,
    void Function(int receivedBytes)? onProgress,
  }) {
    final key = destination.absolute.path;
    final pending = _pending[key];
    if (pending != null) return pending.file;
    if (!allowDownload) {
      return _matches(destination, checksum, expectedBytes).then(
        (valid) => valid ? destination : throw ModelNotInstalledException(),
      );
    }
    final download = _PendingDownload();
    final future = download.file = _ensure(
      download: download,
      destination: destination,
      source: source,
      checksum: checksum,
      expectedBytes: expectedBytes,
      retry: retry,
      onProgress: onProgress,
    );
    _pending[key] = download;
    // Use a handled continuation: a failed download must be retryable without
    // creating a second unhandled Future error during cleanup.
    unawaited(
      future.then<void>(
        (_) {
          _pending.remove(key);
        },
        onError: (Object _, StackTrace _) {
          _pending.remove(key);
        },
      ),
    );
    return future;
  }

  Future<File> _ensure({
    required _PendingDownload download,
    required File destination,
    required Uri source,
    required String checksum,
    required int expectedBytes,
    required bool retry,
    required void Function(int receivedBytes)? onProgress,
  }) async {
    if (await _matches(destination, checksum, expectedBytes)) {
      return destination;
    }
    if (!retry && await isRejected(destination, checksum)) {
      throw ModelRejectedException('Whisper model was already rejected');
    }
    final refusal = _refusal(destination);
    if (await refusal.exists()) await refusal.delete();
    await destination.parent.create(recursive: true);
    final partial = File('${destination.path}.part');
    try {
      download.throwIfCancelled();
      onProgress?.call(0);
      final response = await (await download.client.getUrl(
        source,
      )).close().timeout(const Duration(seconds: 30));
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException(
          'Model download failed (${response.statusCode})',
          uri: source,
        );
      }
      var receivedBytes = 0;
      final chunks = response.timeout(const Duration(seconds: 30)).map((chunk) {
        download.throwIfCancelled();
        receivedBytes += chunk.length;
        if (receivedBytes > expectedBytes) {
          throw ModelRejectedException('Whisper model exceeds its pinned size');
        }
        onProgress?.call(receivedBytes);
        return chunk;
      });
      // pipe applies backpressure so downloading a 142 MB model never queues
      // the entire file in memory on a slower device.
      await chunks.pipe(partial.openWrite());
      if (receivedBytes < expectedBytes) {
        // The connection closed early: the next attempt may well succeed.
        throw HttpException('Model download was cut short', uri: source);
      }
      if (!await _matches(partial, checksum, expectedBytes)) {
        throw ModelRejectedException(
          'Downloaded Whisper model checksum did not match',
        );
      }
      download.throwIfCancelled();
      await partial.rename(destination.path);
      return destination;
    } on ModelRejectedException {
      await refusal.writeAsString(checksum, flush: true);
      rethrow;
    } catch (_) {
      // Closing the client makes the transfer fail with a network error.
      download.throwIfCancelled();
      rethrow;
    } finally {
      download.client.close(force: true);
      if (await partial.exists()) await partial.delete();
    }
  }

  static Future<bool> _matches(File file, String expected, int bytes) async {
    final filePath = file.path;
    return Isolate.run(() async {
      final candidate = File(filePath);
      if (!await candidate.exists() || await candidate.length() != bytes) {
        return false;
      }
      return (await sha256.bind(candidate.openRead()).first).toString() ==
          expected;
    });
  }
}

/// One download in progress, shared by its callers.
class _PendingDownload {
  late final Future<File> file;
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 30);
  bool _cancelled = false;

  void cancel() {
    _cancelled = true;
    client.close(force: true);
  }

  void throwIfCancelled() {
    if (_cancelled) throw const ModelDownloadCancelledException();
  }
}
