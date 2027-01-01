import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin_whisper/src/verified_model_store.dart';
import 'package:ponderin_whisper/src/whisper_model.dart';

/// A nearly full phone: the refusal can only be written once the refused file
/// has given its room back.
final class _FullDisk extends IOOverrides {
  _FullDisk(this.partial);
  final String partial;

  @override
  File createFile(String path) {
    final file = super.createFile(path);
    return path.endsWith('.rejected') ? _Refusal(file, this) : file;
  }
}

class _Refusal implements File {
  _Refusal(this.file, this.disk);
  final File file;
  final _FullDisk disk;

  @override
  Future<bool> exists() => file.exists();

  @override
  Future<File> writeAsString(
    String contents, {
    FileMode mode = FileMode.write,
    Encoding encoding = utf8,
    bool flush = false,
  }) async {
    if (await disk.createFile(disk.partial).exists()) {
      throw FileSystemException('No space left on device', file.path);
    }
    return file.writeAsString(contents, flush: flush);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory directory;
  late HttpServer server;
  late File destination;
  late Uri source;
  late List<int> payload;
  var requests = 0;
  var status = HttpStatus.ok;
  final model = utf8.encode('fixture model');
  final checksum = sha256.convert(model).toString();

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('ponderin-model-test-');
    destination = File('${directory.path}/model.bin');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    source = Uri.parse('http://127.0.0.1:${server.port}/model');
    payload = model;
    requests = 0;
    status = HttpStatus.ok;
    server.listen((request) async {
      requests++;
      request.response.statusCode = status;
      request.response.add(payload);
      await request.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    await directory.delete(recursive: true);
  });

  Future<File> download({
    bool allowDownload = true,
    bool retry = false,
    String? expected,
    ModelDownloadCancellation? cancellation,
    void Function(int)? onProgress,
  }) => VerifiedModelStore().ensure(
    destination: destination,
    source: source,
    checksum: expected ?? checksum,
    expectedBytes: model.length,
    allowDownload: allowDownload,
    retry: retry,
    cancellation: cancellation,
    onProgress: onProgress,
  );

  test(
    'concurrent preparations share one download and reuse verified cache',
    () async {
      await Future.wait([download(), download()]);
      expect(requests, 1);
      expect(await destination.readAsBytes(), model);
      expect(await File('${destination.path}.part').exists(), isFalse);

      await download();
      expect(requests, 1);
    },
  );

  test('checksum failure preserves the installed file and can be retried on '
      'request', () async {
    final oldModel = utf8.encode('old file');
    await destination.writeAsBytes(oldModel);
    payload = List.filled(model.length, 0);

    await expectLater(download(), throwsStateError);
    expect(await destination.readAsBytes(), oldModel);
    expect(await File('${destination.path}.part').exists(), isFalse);

    payload = model;
    await download(retry: true);
    expect(requests, 2);
    expect(await destination.readAsBytes(), model);
  });

  test(
    'oversized response is rejected without installing a partial model',
    () async {
      payload = List.filled(model.length + 1, 0);
      await expectLater(download(), throwsStateError);
      expect(await destination.exists(), isFalse);
      expect(await File('${destination.path}.part').exists(), isFalse);
    },
  );

  test('failed HTTP request can be retried', () async {
    status = HttpStatus.serviceUnavailable;
    await expectLater(download(), throwsA(isA<HttpException>()));
    expect(await destination.exists(), isFalse);

    status = HttpStatus.ok;
    await download();
    expect(requests, 2);
  });

  // VOICE-14 (V1-23): without the user's consent nothing is downloaded.
  test('without consent a missing model fails with no request', () async {
    await expectLater(download(allowDownload: false), throwsStateError);
    expect(requests, 0);
    expect(await destination.exists(), isFalse);
    expect(
      await VerifiedModelStore.isInstalled(destination, model.length),
      isFalse,
    );
  });

  test('without consent an invalid file is deleted, not replaced', () async {
    final wrong = List.filled(model.length, 0);
    await destination.writeAsBytes(wrong);
    // The size check alone says installed; the load still verifies it.
    expect(
      await VerifiedModelStore.isInstalled(destination, model.length),
      isTrue,
    );
    // The settings never call it installed.
    expect(
      await VerifiedModelStore.isVerified(destination, checksum, model.length),
      isFalse,
    );
    await expectLater(download(allowDownload: false), throwsStateError);
    expect(requests, 0);
    // So that the next quiz says that the model is missing.
    expect(await destination.exists(), isFalse);
  });

  test('without consent an installed model loads with no request', () async {
    await download();
    expect(requests, 1);
    expect(
      await VerifiedModelStore.isVerified(destination, checksum, model.length),
      isTrue,
    );
    final file = await download(allowDownload: false);
    expect(requests, 1);
    expect(await file.readAsBytes(), model);
  });

  // VOICE-18: a refused file is never downloaded in a loop, even after the app
  // restarts (the refusal is a file).
  // The settings then a quiz: the 142 MB are read once per run.
  test('a verified file is read again only once it has changed', () async {
    final written = DateTime(2026, 12, 24);
    await destination.writeAsBytes(model);
    await destination.setLastModified(written);
    expect(
      await VerifiedModelStore.isVerified(destination, checksum, model.length),
      isTrue,
    );

    // Same size and date: a second read would refuse this content.
    await destination.writeAsBytes(List.filled(model.length, 0));
    await destination.setLastModified(written);
    await download(allowDownload: false);
    await download();
    expect(requests, 0);

    await destination.setLastModified(written.add(const Duration(minutes: 1)));
    await expectLater(download(allowDownload: false), throwsStateError);
  });

  test('a refused file is not downloaded again without a request', () async {
    payload = List.filled(model.length, 0);
    final refused = throwsA(isA<ModelRejectedException>());
    expect(await VerifiedModelStore.isRejected(destination, checksum), isFalse);
    await expectLater(download(), refused);
    await expectLater(download(), refused);
    expect(requests, 1);
    expect(await VerifiedModelStore.isRejected(destination, checksum), isTrue);
    // Another pinned checksum (app update) is not refused.
    expect(await VerifiedModelStore.isRejected(destination, '0'), isFalse);

    await expectLater(download(retry: true), refused);
    await expectLater(download(), refused);
    expect(requests, 2);

    payload = model;
    await download(retry: true);
    expect(await File('${destination.path}.rejected').exists(), isFalse);
  });

  test(
    'a refusal is kept even when the refused file fills the phone',
    () async {
      payload = List.filled(model.length, 0);
      await expectLater(
        IOOverrides.runWithIOOverrides(
          download,
          _FullDisk('${destination.path}.part'),
        ),
        throwsA(isA<ModelRejectedException>()),
      );
      expect(
        await VerifiedModelStore.isRejected(destination, checksum),
        isTrue,
      );
    },
  );

  test('a retry cut short keeps the refusal', () async {
    payload = List.filled(model.length, 0);
    await expectLater(download(), throwsA(isA<ModelRejectedException>()));
    status = HttpStatus.serviceUnavailable;
    await expectLater(download(retry: true), throwsA(isA<HttpException>()));
    expect(requests, 2);

    status = HttpStatus.ok;
    await expectLater(download(), throwsA(isA<ModelRejectedException>()));
    expect(requests, 2);
  });

  test('an app update with another checksum downloads again', () async {
    await expectLater(
      download(expected: '0' * 64),
      throwsA(isA<ModelRejectedException>()),
    );
    await download();
    expect(requests, 2);
    expect(await destination.readAsBytes(), model);
  });

  test('a download cut short is a network failure, not a refusal', () async {
    payload = model.sublist(0, 4);
    await expectLater(download(), throwsA(isA<HttpException>()));
    payload = model;
    await download();
    expect(requests, 2);
  });

  test('progress starts at 0 and reaches the size of the model', () async {
    final received = <int>[];
    await download(onProgress: received.add);
    expect(received.first, 0);
    expect(received.last, model.length);
  });

  test('a cancelled download stops and leaves nothing behind', () async {
    await server.close(force: true);
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    source = Uri.parse('http://127.0.0.1:${server.port}/model');
    var stalledRequests = 0;
    server.listen((request) async {
      stalledRequests++;
      request.response
        ..bufferOutput = false
        ..add(model.sublist(0, 4));
      // Never ends: only the cancellation stops the transfer.
      await request.response.flush();
    });
    final cancellation = ModelDownloadCancellation();
    await expectLater(
      download(
        cancellation: cancellation,
        onProgress: (received) {
          // Only once bytes have arrived: the transfer is under way.
          if (received > 0) cancellation.cancel();
        },
      ),
      throwsA(isA<ModelDownloadCancelledException>()),
    );
    expect(stalledRequests, 1);
    expect(await destination.exists(), isFalse);
    expect(await File('${destination.path}.part').exists(), isFalse);
    expect(await File('${destination.path}.rejected').exists(), isFalse);
  });

  test('a download cancelled before it starts makes no request', () async {
    await expectLater(
      download(cancellation: ModelDownloadCancellation()..cancel()),
      throwsA(isA<ModelDownloadCancelledException>()),
    );
    // Turned off while the store still checks what is installed.
    final cancellation = ModelDownloadCancellation();
    final starting = download(cancellation: cancellation);
    cancellation.cancel();
    await expectLater(
      starting,
      throwsA(isA<ModelDownloadCancelledException>()),
    );
    expect(requests, 0);

    await download();
    expect(requests, 1);
  });

  // The other tests use a fixture with its own checksum. This one pins the
  // values computed on the real file (24 December 2026); the nightly
  // speech-model.yml checks them against the file on Hugging Face.
  test('the pinned model is the one measured on the real file', () {
    expect(PonderInWhisperModel.base.bytes, 147951465);
    expect(
      PonderInWhisperModel.base.sha256,
      '60ed5bc3dd14eea856493d334349b405782ddcaf0028d4b5df4088345fba2efe',
    );
  });
}
