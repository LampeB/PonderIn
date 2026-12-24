/// The pinned speech models. Free of Flutter imports, so that
/// `tool/check_speech_model.dart` can check these values against the real file.
enum PonderInWhisperModel {
  base(
    fileName: 'ggml-base.bin',
    downloadUrl:
        'https://huggingface.co/ggerganov/whisper.cpp/resolve/5359861c739e955e79d9a303bcbc70fb988958b1/ggml-base.bin',
    // The SHA-256 of the file itself, not the "Xet hash" that its Hugging Face
    // page also shows.
    sha256: '60ed5bc3dd14eea856493d334349b405782ddcaf0028d4b5df4088345fba2efe',
    bytes: 147951465,
  );

  const PonderInWhisperModel({
    required this.fileName,
    required this.downloadUrl,
    required this.sha256,
    required this.bytes,
  });

  /// The folder of the models, in the app's support directory. The Android
  /// backup rules leave it out by this name (`res/xml/backup_rules.xml`).
  static const folder = 'ponderin-whisper';

  final String fileName;
  final String downloadUrl;
  final String sha256;
  final int bytes;
}
