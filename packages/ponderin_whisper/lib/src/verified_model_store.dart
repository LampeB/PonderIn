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

/// The download was stopped by its [ModelDownloadCancellation].
class ModelDownloadCancelledException implements Exception {
  const ModelDownloadCancelledException();
}

/// Lets a caller of [VerifiedModelStore.ensure] stop its download at any time,
/// even before the store has started it.
class ModelDownloadCancellation {
  HttpClient? _client;
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  void cancel() {
    _cancelled = true;
    _client?.close(force: true);
  }

  void _throwIfCancelled() {
    if (_cancelled) throw const ModelDownloadCancelledException();
  }
}

/// Downloads a pinned model into an atomic, checksum-verified cache entry.
/// Concurrent callers for the same destination share one download. An invalid
/// or interrupted download never replaces a previously installed model.
class VerifiedModelStore {
  static final _pending = <String, Future<File>>{};

  /// The files verified in this run: their checksum and modification date.
  static final _verified = <String, (String, DateTime)>{};

  /// Whether a file of the pinned size is already installed. This is a cheap
  /// check for the consent question (V1-23): [ensure] still verifies the
  /// checksum before the file is used.
  static Future<bool> isInstalled(File destination, int expectedBytes) async =>
      await destination.exists() && await destination.length() == expectedBytes;

  /// Whether the installed file is the pinned one, checksum included. Reads the
  /// whole file, in another isolate, unless this run already verified it.
  static Future<bool> isVerified(
    File destination,
    String checksum,
    int expectedBytes,
  ) => _installedMatches(destination, checksum, expectedBytes);

  /// Whether a download of this pinned [checksum] was refused: [ensure] makes no
  /// request until its `retry` is true.
  static Future<bool> isRejected(File destination, String checksum) async {
    final refusal = _refusal(destination);
    return await refusal.exists() && await refusal.readAsString() == checksum;
  }

  static File _refusal(File destination) =>
      File('${destination.path}.rejected');

  /// Returns the verified model, downloading it only when [allowDownload] is
  /// true. Without that consent a missing or invalid model fails with a
  /// [ModelNotInstalledException] and no network request is made; an invalid
  /// file is deleted, so that [isInstalled] then tells that it is missing.
  ///
  /// A downloaded file that is not the pinned one fails with a
  /// [ModelRejectedException]. The refusal is kept next to the model, across
  /// restarts: later calls fail the same way with no network request, until
  /// [retry] is true or the pinned checksum changes (app update).
  ///
  /// [onProgress] receives the bytes downloaded so far, 0 when it starts;
  /// [cancellation] stops the download with a
  /// [ModelDownloadCancelledException]. Both belong to the caller that starts
  /// the download, not to those that join it.
  Future<File> ensure({
    required File destination,
    required Uri source,
    required String checksum,
    required int expectedBytes,
    required bool allowDownload,
    bool retry = false,
    ModelDownloadCancellation? cancellation,
    void Function(int receivedBytes)? onProgress,
  }) {
    final key = destination.absolute.path;
    final pending = _pending[key];
    if (pending != null) return pending;
    if (!allowDownload) {
      return _loadOnly(destination, checksum, expectedBytes);
    }
    final future = _ensure(
      destination: destination,
      source: source,
      checksum: checksum,
      expectedBytes: expectedBytes,
      retry: retry,
      cancellation: cancellation ?? ModelDownloadCancellation(),
      onProgress: onProgress,
    );
    _pending[key] = future;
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

  Future<File> _loadOnly(
    File destination,
    String checksum,
    int expectedBytes,
  ) async {
    if (await _installedMatches(destination, checksum, expectedBytes)) {
      return destination;
    }
    if (await destination.exists()) await destination.delete();
    throw ModelNotInstalledException();
  }

  Future<File> _ensure({
    required File destination,
    required Uri source,
    required String checksum,
    required int expectedBytes,
    required bool retry,
    required ModelDownloadCancellation cancellation,
    required void Function(int receivedBytes)? onProgress,
  }) async {
    if (await _installedMatches(destination, checksum, expectedBytes)) {
      return destination;
    }
    if (!retry && await isRejected(destination, checksum)) {
      throw ModelRejectedException('Whisper model was already rejected');
    }
    await destination.parent.create(recursive: true);
    final partial = File('${destination.path}.part');
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 30);
    cancellation._client = client;
    try {
      cancellation._throwIfCancelled();
      onProgress?.call(0);
      final response = await (await client.getUrl(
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
        cancellation._throwIfCancelled();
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
      cancellation._throwIfCancelled();
      await partial.rename(destination.path);
      // Only now: a retry cut short must not make the refused file download
      // again by itself.
      final refusal = _refusal(destination);
      if (await refusal.exists()) await refusal.delete();
      return destination;
    } on ModelRejectedException {
      // First: on a full phone the refusal needs the room of the refused file.
      if (await partial.exists()) await partial.delete();
      await _refusal(destination).writeAsString(checksum, flush: true);
      rethrow;
    } catch (_) {
      // Closing the client makes the transfer fail with a network error.
      cancellation._throwIfCancelled();
      rethrow;
    } finally {
      client.close(force: true);
      if (await partial.exists()) await partial.delete();
    }
  }

  /// [_matches], without reading again a file that has not changed since it was
  /// verified.
  static Future<bool> _installedMatches(
    File destination,
    String checksum,
    int expectedBytes,
  ) async {
    if (!await isInstalled(destination, expectedBytes)) return false;
    final key = destination.absolute.path;
    final verified = (checksum, await destination.lastModified());
    if (_verified[key] == verified) return true;
    if (!await _matches(destination, checksum, expectedBytes)) return false;
    _verified[key] = verified;
    return true;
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
