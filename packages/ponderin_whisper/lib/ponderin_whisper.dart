import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import 'src/verified_model_store.dart';

enum PonderInWhisperModel {
  base(
    'ggml-base.bin',
    'https://huggingface.co/ggerganov/whisper.cpp/resolve/5359861c739e955e79d9a303bcbc70fb988958b1/ggml-base.bin',
    '2f62d18b50c3f3feafbf990eec23a93d319660b1efbdd3fff55e52b7cde2e374',
  );

  const PonderInWhisperModel(this.fileName, this.downloadUrl, this.sha256);

  final String fileName;
  final String downloadUrl;
  final String sha256;
}

/// A small Flutter-facing boundary for PonderIn's native `whisper.cpp` bridge.
/// It deliberately exposes only the operations the app needs: an integrity
/// checked model download and a single WAV transcription.
class PonderInWhisper {
  PonderInWhisper({required this.model});

  final PonderInWhisperModel model;
  String? _modelPath;
  Future<void>? _preparing;
  bool _preparingAllowsDownload = false;

  static bool get isSupported => Platform.isAndroid;

  static const _expectedBytes = 147951465;

  Future<File> _destination() async {
    final directory = await getApplicationSupportDirectory();
    return File(path.join(directory.path, 'ponderin-whisper', model.fileName));
  }

  /// Whether the model file is already on the device (size check only; the
  /// checksum is verified when it is loaded). Never touches the network.
  Future<bool> isModelInstalled() async {
    if (!isSupported) return false;
    if (_modelPath != null) return true;
    return VerifiedModelStore.isInstalled(await _destination(), _expectedBytes);
  }

  /// Loads the model, downloading it (about 142 MB) only when [allowDownload]
  /// is true. The app passes true only after the user's consent (V1-23);
  /// without it a missing model fails and nothing is downloaded.
  Future<void> ensureModel({bool allowDownload = false}) {
    if (!isSupported) {
      return Future.error(
        UnsupportedError(
          'PonderIn Whisper currently ships an Android bridge only',
        ),
      );
    }
    if (_modelPath != null) return Future.value();
    // One preparation at a time. A call that allows the download replaces
    // only a load-only one in flight; both share the store's pending
    // download, so nothing is fetched twice.
    if (_preparing case final preparing?
        when !allowDownload || _preparingAllowsDownload) {
      return preparing;
    }
    final next = _prepareModel(allowDownload);
    _preparing = next;
    _preparingAllowsDownload = allowDownload;
    return next.whenComplete(() {
      if (identical(_preparing, next)) {
        _preparing = null;
        _preparingAllowsDownload = false;
      }
    });
  }

  Future<void> _prepareModel(bool allowDownload) async {
    final destination = await _destination();
    await VerifiedModelStore().ensure(
      destination: destination,
      source: Uri.parse(model.downloadUrl),
      checksum: model.sha256,
      expectedBytes: _expectedBytes,
      allowDownload: allowDownload,
    );
    _modelPath = destination.path;
  }

  Future<String> transcribe({
    required String audioPath,
    required String language,
    String initialPrompt = '',
  }) async {
    // Never downloads: callers load the model first with ensureModel.
    await ensureModel();
    // Capture strings only: neither the Flutter object nor FFI pointers may
    // cross isolates. The native context remains cached process-wide behind
    // its mutex, while model loading and inference cannot block the UI.
    final modelPath = _modelPath!;
    return Isolate.run(
      () => _PonderInWhisperBindings.open().transcribe(
        modelPath: modelPath,
        audioPath: audioPath,
        language: language,
        initialPrompt: initialPrompt,
      ),
    );
  }
}

class _PonderInWhisperBindings {
  _PonderInWhisperBindings._(this._transcribe, this._free, this._lastError);

  factory _PonderInWhisperBindings.open() {
    if (!Platform.isAndroid) {
      throw UnsupportedError(
        'PonderIn Whisper currently ships an Android bridge only',
      );
    }
    final library = DynamicLibrary.open('libponderin_whisper.so');
    return _PonderInWhisperBindings._(
      library.lookupFunction<
        Pointer<Utf8> Function(
          Pointer<Utf8>,
          Pointer<Utf8>,
          Pointer<Utf8>,
          Pointer<Utf8>,
        ),
        Pointer<Utf8> Function(
          Pointer<Utf8>,
          Pointer<Utf8>,
          Pointer<Utf8>,
          Pointer<Utf8>,
        )
      >('ponderin_whisper_transcribe'),
      library.lookupFunction<
        Void Function(Pointer<Utf8>),
        void Function(Pointer<Utf8>)
      >('ponderin_whisper_free'),
      library
          .lookupFunction<Pointer<Utf8> Function(), Pointer<Utf8> Function()>(
            'ponderin_whisper_last_error',
          ),
    );
  }

  final Pointer<Utf8> Function(
    Pointer<Utf8>,
    Pointer<Utf8>,
    Pointer<Utf8>,
    Pointer<Utf8>,
  )
  _transcribe;
  final void Function(Pointer<Utf8>) _free;
  final Pointer<Utf8> Function() _lastError;

  String transcribe({
    required String modelPath,
    required String audioPath,
    required String language,
    required String initialPrompt,
  }) {
    final nativeModel = modelPath.toNativeUtf8();
    final nativeAudio = audioPath.toNativeUtf8();
    final nativeLanguage = language.toNativeUtf8();
    final nativePrompt = initialPrompt.toNativeUtf8();
    try {
      final result = _transcribe(
        nativeModel,
        nativeAudio,
        nativeLanguage,
        nativePrompt,
      );
      if (result == nullptr) {
        final error = _lastError().toDartString();
        throw StateError(
          error.isEmpty ? 'Whisper transcription failed' : error,
        );
      }
      try {
        return result.toDartString();
      } finally {
        _free(result);
      }
    } finally {
      malloc.free(nativeModel);
      malloc.free(nativeAudio);
      malloc.free(nativeLanguage);
      malloc.free(nativePrompt);
    }
  }
}
