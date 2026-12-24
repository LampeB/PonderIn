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

/// What the device itself says while [speechModelStatusProvider] is idle, such
/// as after a restart: installed (its checksum is verified again), refused by
/// its checksum, or nothing. Like
/// [whisperSupportedProvider], it does not build the service.
final storedSpeechModelStatusProvider =
    FutureProvider.autoDispose<SpeechModelStatus>((ref) async {
      // Read again after each step of an installation.
      ref.watch(speechModelStatusProvider.select((status) => status.phase));
      // A loaded model was verified: no need to read its 142 MB again.
      if (ref.exists(whisperSpeechProvider) &&
          ref.read(whisperSpeechProvider).isReady) {
        return SpeechModelStatus.installed;
      }
      final whisper = PonderInWhisper(model: WhisperSpeechService.model);
      if (await whisper.isModelVerified()) return SpeechModelStatus.installed;
      if (await whisper.isModelRejected()) {
        return const SpeechModelStatus.failed(SpeechModelFailure.rejected);
      }
      return SpeechModelStatus.idle;
    });
