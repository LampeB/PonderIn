import '../../core/languages.dart';
import '../../core/utils/pcm_segmenter.dart';
import '../../core/utils/stt_debug_log.dart';
import 'speech_recognition_service.dart';
import 'stt_engine.dart';

/// Adapts the platform recognizer (Google on Android / Apple on iOS) to the
/// [SttEngine] contract. It owns the mic through the plugin, so it can't run
/// alongside another mic owner or a shared-PCM pool — the [SttEngineRegistry]
/// enforces that. In field logs this is the fastest, most accurate engine for
/// the languages it supports, so register it first (priority order).
class SystemSttEngine implements SttEngine {
  SystemSttEngine(
    this._service, {
    required this.onDevice,
    Set<String>? languages,
  }) : _languages = languages ?? Languages.supported.toSet();

  final SystemSpeechCapture _service;
  final Set<String> _languages;
  final bool onDevice;
  bool _ready = false;
  bool _microphoneDenied = false;
  final _addable = <String>{};

  // The service exposes a single onListeningDone callback, owned by the quiz
  // screen's legacy path. While racing we borrow it to surface session-end to
  // the race (the platform recognizer closes after one utterance) and restore
  // the original on stop() so the legacy path keeps working afterwards.
  // [_installedDone] remembers the exact closure WE installed: a stale stop()
  // arriving after a newer session already re-hooked must not clobber the live
  // session's handler (that left a dead mic — field log 2026-07-21).
  void Function()? _restoreDone;
  void Function()? _installedDone;
  bool _hooked = false;

  @override
  String get id => 'system';

  @override
  SttCapture get capture => SttCapture.ownsMicrophone;

  @override
  bool get requiresNetwork => !onDevice;

  @override
  bool get isReady => _ready;

  /// True when the last [prepare] failed because the microphone permission
  /// is refused (not because no recognizer is installed).
  bool get microphoneDenied => _microphoneDenied;

  /// Whether the last [prepare] for [langCode] found that the phone lacks it
  /// and that Google voice typing can take it.
  bool canAddLanguage(String langCode) => _addable.contains(langCode);

  @override
  bool supportsLanguage(String langCode) => _languages.contains(langCode);

  @override
  Future<void> prepare({String? langCode}) async {
    _microphoneDenied = false;
    _ready =
        (langCode == null || supportsLanguage(langCode)) &&
        (!onDevice ||
            await _service.supportsOnDeviceRecognition(langCode: langCode));
    if (onDevice && langCode != null) {
      final addable = await _service.canAddOfflineLanguage(langCode);
      addable ? _addable.add(langCode) : _addable.remove(langCode);
    }
    if (!_ready) return;
    // initialize() asks for the permission once and the plugin then caches
    // its answer: ask again each time, so a microphone refused later is seen.
    final initialized = await _service.initialize();
    _microphoneDenied = !await _service.hasMicrophonePermission();
    _ready = initialized && !_microphoneDenied;
  }

  @override
  Future<bool> start({
    required String langCode,
    required List<String> promptHints,
    required void Function(SttHypothesis) onHypothesis,
    void Function()? onSessionEnd,
    void Function(SttSessionFailure)? onSessionFailure,
    void Function()? onSpeechEnd,
    void Function(double level)? onLevel,
  }) {
    if (!_ready) return Future.value(false);
    if (onSessionEnd != null) {
      if (!_hooked) {
        _restoreDone = _service.onListeningDone;
        _hooked = true;
      }
      _service.onListeningDone = onSessionEnd;
      _installedDone = onSessionEnd;
    }
    return _service.startListening(
      langCode: langCode,
      onDevice: onDevice,
      onSpeechEnd: onSpeechEnd,
      onLevel: onLevel,
      onSessionFailure: onSessionFailure == null
          ? null
          : (message) => onSessionFailure(
              isLanguageUnavailableError(message)
                  ? SttSessionFailure.languageUnavailable
                  : SttSessionFailure.interrupted,
            ),
      onResult: (primary, candidates) => onHypothesis(
        SttHypothesis(
          engineId: id,
          transcript: primary,
          candidates: candidates,
          confidence: 0.9,
          isFinal: true,
        ),
      ),
      onPartial: (primary, candidates) => onHypothesis(
        SttHypothesis(
          engineId: id,
          transcript: primary,
          candidates: candidates,
          confidence: 0.5,
          isFinal: false,
        ),
      ),
    );
  }

  @override
  Future<SttHypothesis?> recognize(
    PcmSegment segment, {
    required String langCode,
    required List<String> promptHints,
  }) async => null; // owns its own mic — never fed shared audio

  @override
  Future<void> stop() {
    detachSessionEnd();
    return _service.stopListening();
  }

  /// Releases this adapter's callback when the owning quiz leaves a turn.
  /// The app-level recognizer may continue awaiting the native stop.
  void detachSessionEnd() {
    if (_hooked) {
      // Restore ONLY if the live handler is still the one this session
      // installed — a newer session may have re-hooked already, and blindly
      // restoring would strip ITS session-end handler (dead-mic bug,
      // field log 2026-07-21).
      if (identical(_service.onListeningDone, _installedDone)) {
        _service.onListeningDone = _restoreDone;
      } else {
        sttLog(
          '[RACE] "system" stale stop — newer session owns the handler, '
          'not restoring',
        );
      }
      _hooked = false;
      _restoreDone = null;
      _installedDone = null;
    }
  }

  @override
  void dispose() => _service.dispose();
}
