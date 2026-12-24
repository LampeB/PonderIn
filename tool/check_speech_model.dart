// ignore_for_file: avoid_print
import 'dart:io';

// The app package has no API of its own for this check.
// ignore: implementation_imports
import 'package:ponderin_whisper/src/verified_model_store.dart';
// ignore: implementation_imports
import 'package:ponderin_whisper/src/whisper_model.dart';

/// Downloads every pinned speech model from its real address into the folder
/// given as argument, with the code and the values the app uses. Fails when a
/// file is not the pinned one (speech-model.yml).
///
/// The unit tests use a small fixture with its own checksum: only this check
/// sees a wrong checksum in `whisper_model.dart`.
Future<void> main(List<String> arguments) async {
  if (arguments.length != 1) {
    stderr.writeln('usage: dart run tool/check_speech_model.dart <folder>');
    exit(64);
  }
  for (final model in PonderInWhisperModel.values) {
    final file = await VerifiedModelStore().ensure(
      destination: File('${arguments.single}/${model.fileName}'),
      source: Uri.parse(model.downloadUrl),
      checksum: model.sha256,
      expectedBytes: model.bytes,
      allowDownload: true,
      retry: true,
    );
    print('OK ${file.path}: ${model.bytes} bytes, SHA-256 ${model.sha256}');
  }
}
