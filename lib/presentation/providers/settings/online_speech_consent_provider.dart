import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _keyOnlineSpeechConsent = 'settings_online_speech_consent';

/// The learner's answer about the phone's online speech service, usually
/// Google's (Thomas's decision of 24 December 2026). A spoken answer may leave
/// the phone only with [granted], and only after the engine that listens on
/// the phone failed, or when the phone has none.
///
///  * [unknown]: never answered. A voice or hands-free quiz asks before the
///    microphone; until then nothing is sent.
///  * [granted]: the service may be used.
///  * [refused]: never used, never asked again. Settings can change it.
enum OnlineSpeechConsent { unknown, granted, refused }

/// Android only: on iOS the app listens on the phone, so there is nothing to
/// ask.
final onlineSpeechSupportedProvider = Provider<bool>(
  (ref) => defaultTargetPlatform == TargetPlatform.android,
);

final onlineSpeechConsentProvider =
    NotifierProvider<OnlineSpeechConsentNotifier, OnlineSpeechConsent>(
      OnlineSpeechConsentNotifier.new,
    );

class OnlineSpeechConsentNotifier extends Notifier<OnlineSpeechConsent> {
  late Future<void> _restoring;
  var _revision = 0;

  /// The saved answer, once storage has been read.
  Future<OnlineSpeechConsent> get restored async {
    await _restoring;
    return state;
  }

  @override
  OnlineSpeechConsent build() {
    _restoring = _load(_revision);
    ref.onDispose(() => _revision++);
    return OnlineSpeechConsent.unknown;
  }

  Future<void> _load(int revision) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_keyOnlineSpeechConsent);
      if (saved != null && _revision == revision) {
        state = OnlineSpeechConsent.values.firstWhere(
          (c) => c.name == saved,
          orElse: () => OnlineSpeechConsent.unknown,
        );
      }
    } catch (_) {
      // Unknown when platform storage is unavailable: nothing is sent.
    }
  }

  Future<void> set(OnlineSpeechConsent consent) async {
    _revision++;
    state = consent;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyOnlineSpeechConsent, consent.name);
    } catch (_) {
      // The answer still holds for this run.
    }
  }
}
