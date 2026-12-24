import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ponderin_whisper/ponderin_whisper.dart';

import '../../../services/speech/speech_model_status.dart';
import '../../../services/speech/whisper_speech_service.dart';

/// App-lifetime holder for the Whisper recognition engine — the loaded
/// model is ~142MB and takes seconds to initialise; it must survive quiz
/// screen re-entries.
final whisperSpeechProvider = Provider<WhisperSpeechService>((ref) {
  final service = WhisperSpeechService(
    onModelStatus: ref.read(speechModelStatusProvider.notifier).set,
  );
  ref.onDispose(service.dispose);
  return service;
});

/// Whether this device can run the Whisper model (the native bridge ships
/// for Android only). Read by the settings without building the service,
/// which would open a recorder.
final whisperSupportedProvider = Provider<bool>(
  (ref) => PonderInWhisper.isSupported,
);

/// Progress, end or failure of the model installation, reported by
/// [whisperSpeechProvider] and shown by the quiz and the settings.
final speechModelStatusProvider =
    NotifierProvider<SpeechModelStatusNotifier, SpeechModelStatus>(
      SpeechModelStatusNotifier.new,
    );

class SpeechModelStatusNotifier extends Notifier<SpeechModelStatus> {
  @override
  SpeechModelStatus build() => SpeechModelStatus.idle;

  void set(SpeechModelStatus status) => state = status;
}

/// Whether the model file is on the device. Like [whisperSupportedProvider],
/// it does not build the service.
final speechModelInstalledProvider = FutureProvider.autoDispose<bool>(
  (ref) => PonderInWhisper(model: PonderInWhisperModel.base).isModelInstalled(),
);
