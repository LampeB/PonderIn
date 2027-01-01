import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _keyWhisperConsent = 'settings_whisper_model_consent';

/// The user's answer about downloading the on-device Whisper model (about
/// 142 MB), required before any download (decision of 30 November, V1-23).
///
///  * [unknown] — never answered: a voice quiz under Course asks.
///  * [granted] — the model is wanted: a voice quiz under Course still asks
///    before it downloads a missing model (VOICE-13).
///  * [refused] — never downloaded, never asked again; the phone's
///    recognizer listens alone. Settings can change the answer.
enum WhisperConsent { unknown, granted, refused }

final whisperConsentProvider =
    NotifierProvider<WhisperConsentNotifier, WhisperConsent>(
      WhisperConsentNotifier.new,
    );

class WhisperConsentNotifier extends Notifier<WhisperConsent> {
  late Future<void> _restoring;
  var _revision = 0;

  /// The saved answer, once storage has been read.
  Future<WhisperConsent> get restored async {
    await _restoring;
    return state;
  }

  @override
  WhisperConsent build() {
    _restoring = _load(_revision);
    ref.onDispose(() => _revision++);
    return WhisperConsent.unknown;
  }

  Future<void> _load(int revision) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_keyWhisperConsent);
      if (saved != null && _revision == revision) {
        state = WhisperConsent.values.firstWhere(
          (c) => c.name == saved,
          orElse: () => WhisperConsent.unknown,
        );
      }
    } catch (_) {
      // Unknown when platform storage is unavailable: nothing is downloaded.
    }
  }

  Future<void> set(WhisperConsent consent) async {
    _revision++;
    state = consent;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyWhisperConsent, consent.name);
    } catch (_) {
      // The answer still holds for this run.
    }
  }
}
