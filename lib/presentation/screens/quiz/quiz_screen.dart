import 'dart:async' show FutureOr, unawaited;
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../navigation/shell_route_visibility.dart';
import '../../providers/quiz/dive_provider.dart';
import '../../providers/quiz/quiz_provider.dart';
import '../../providers/quiz/session_choices_provider.dart';
import '../../providers/quiz/session_words.dart';
import '../../providers/audio/audio_provider.dart';
import '../../providers/profile/local_profile_provider.dart';
import '../../providers/speech/phone_call_provider.dart';
import '../../../core/languages.dart';
import '../../../core/network/connectivity_status.dart';
import '../../../core/stt_simulator.dart';
import '../../../core/utils/answer_validator.dart';
import '../../../core/utils/stt_debug_log.dart';
import '../../../core/utils/fsrs_algorithm.dart';
import '../../../core/widget_keys.dart';
import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../domain/usecases/quiz/get_due_cards_usecase.dart'
    show QuizSource;
import '../../../services/audio/audio_ports.dart';
import '../../../services/speech/speech_recognition_service.dart';
import '../../../services/speech/speech_model_status.dart';
import '../../../services/speech/whisper_speech_service.dart';
import '../../../services/speech/elevenlabs_speech_service.dart';
import '../../../services/speech/phone_pcm_recognizer.dart';
import '../../../services/speech/phone_stt_engine.dart';
import '../../../services/speech/shared_pcm_capture.dart';
import '../../../services/speech/stt_engine.dart';
import '../../../services/speech/stt_engine_registry.dart';
import '../../../services/speech/stt_race.dart';
import '../../../services/speech/stt_race_status.dart';
import '../../../services/speech/system_stt_engine.dart';
import '../../../services/speech/whisper_stt_engine.dart';
import '../../../services/speech/elevenlabs_stt_engine.dart';
import '../../../services/quiz_orchestration/audio_director.dart';
import '../../../services/quiz_orchestration/voice_turn_machine.dart';
import '../../../services/quiz_orchestration/unsure_miss.dart';
import '../../providers/settings/audio_settings_provider.dart';
import '../../providers/settings/stt_engine_mode_provider.dart';
import '../../providers/settings/whisper_consent_provider.dart';
import '../../providers/settings/online_speech_consent_provider.dart';
import 'flashcard_study.dart';
import 'hands_free_study.dart';
import 'hf_cue.dart';
import 'quiz_summary.dart';
import 'typing_study.dart';
import 'voice_study.dart';
import '../../providers/speech/whisper_speech_provider.dart';
import '../../providers/auth/auth_provider.dart' show accountsEnabledProvider;
import '../../providers/speech/elevenlabs_speech_provider.dart';
import '../../providers/speech/shared_pcm_capture_provider.dart';
import '../../providers/speech/system_speech_recognition_provider.dart';
import '../../widgets/pond_card.dart';
import '../../widgets/pond_dialog.dart';
import '../../widgets/pond_water.dart';
import '../../widgets/scroll_affordance.dart';
import '../../widgets/study/speech_model_status_line.dart';
import '../../widgets/study/stt_status_strip.dart';

// Under test, animations are frozen so Patrol's pumpAndSettle actually settles
// (a perpetual ticker on any study screen otherwise makes every action wait out
// the settle timeout and intermittently trips mid-layout binding assertions).
const _kTestMode = bool.fromEnvironment('TEST_MODE');

enum _TurnStopFailure { microphone, audio }

final voiceTurnMachineFactoryProvider = Provider<VoiceTurnMachine Function()>(
  (ref) => VoiceTurnMachine.new,
);

class QuizScreen extends ConsumerStatefulWidget {
  const QuizScreen({super.key, required this.args});
  final QuizArgs args;

  @override
  ConsumerState<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends ConsumerState<QuizScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _quiz = quizProvider(Object());
  late final SpeechRecognitionService _stt;
  late final bool _usesRealStt;
  // Whisper engine (own capture + own endpointing) — app-lifetime via
  // provider; the model is heavy. Initialized in initState: a lazy `late`
  // here would first resolve in dispose(), where ref is no longer usable.
  late final WhisperSpeechService _whisper;
  // Null in V1 (no account server): the cloud recognizer is never built or
  // registered, so no answer can be sent to it (V1-05).
  ElevenLabsSpeechService? _elevenLabs;
  AudioDirector? _sessionDirector;
  SharedPcmCapture? _sharedCapture;
  // Race adapters, created lazily on first race use. They WRAP this screen's
  // existing service instances — never disposed here (the services' own
  // lifecycles are unchanged; see dispose()).
  SystemSttEngine? _raceSystemEngine;
  SystemSttEngine? _systemModeEngine;
  WhisperSttEngine? _raceWhisperEngine;

  /// The engines that do not have a language, learnt during this session: they
  /// are not tried again for it.
  final _missingLanguages = <(SttEngine, String)>{};

  /// The card on screen when the speech model finished installing.
  int? _modelInstalledCard;
  ElevenLabsSttEngine? _raceElevenLabsEngine;
  // The phone's recognizer fed with OUR recording (Android 13+ bridge).
  PhoneSttEngine? _racePhoneEngine;

  /// Engines ranked best-first; each attempt activates the best available
  /// ones (see [SttEngineRegistry.select]).
  SttEngineRegistry? _sttRegistry;

  /// The listen attempt in progress. Cancelled whenever a new turn starts,
  /// the card changes or the session pauses, so its timers can never cut
  /// the NEXT attempt's mic (field log 2026-10-02: a stale timer closed a
  /// fresh window 38ms after it opened).
  SttRace? _activeRace;

  /// What the current attempt is doing — drives the cue line and the engine
  /// chips (user feedback 2026-10-02: "je sais pas si ça écoute, si ça
  /// analyse, si ça envoie").
  SttRaceStatus? _sttStatus;

  /// How loud the learner speaks now; 0 once the microphone closes or the
  /// answer is analysed.
  final _voiceLevel = ValueNotifier(0.0);
  bool _sttOnline = true;

  // Incremented every time _startListening is called; onListeningDone
  // only acts if the token still matches.
  int _listenToken = 0;
  // Voice "Clavier" escape, and the fallback when nothing can listen: when
  // equal to the current card index, that card shows a text input instead of
  // the mic.
  int? _voiceKbIndex;
  // Hands-free: why the current card shows the keyboard.
  String? _hfKeyboardReason;
  // Hands-free pause state.
  bool _hfPaused = false;
  late bool _appForeground;
  ModalRoute<Object?>? _quizRoute;
  ModalRoute<Object?>? _shellRoute;
  bool _foregroundApplied = true;
  bool get _canInteract =>
      _appForeground &&
      (_quizRoute?.isCurrent ?? true) &&
      (_shellRoute?.isCurrent ?? true);
  // Hands-free only: the phone rings or is in a call, often with the app
  // still in front. The turn stops as in the background; the learner can
  // still pause or leave.
  bool _phoneCall = false;
  bool get _canRun => _canInteract && !_phoneCall;
  bool _quitting = false;
  bool _quitReady = false;
  String? _quitDestination;
  bool _sessionStarted = false;
  Future<bool>? _microphoneStop;
  Future<bool>? _audioStop;
  bool _needsMicRelease = false;
  Future<void>? _hfCorrection;
  AudioDirector? _replacedPromptDirector;
  // Display-only: attempts consumed on the current card, fed by the
  // machine's ShowNotHeard command (the "essai x/3" banner).
  int _notHeardRetries = 0;
  bool _hfNotHeard = false;
  // The retry banner says « pas bien compris » rather than « pas entendu ».
  bool _hfMisheard = false;
  // Hands-free "analyse" phase: mic closed, answer captured, verdict pending.
  // Marked by a low closing tick + status text so the user knows to
  // stop talking (protocol spec, user request 2026-07-08).
  bool _hfAnalyzing = false;
  String? _hfFailureKey;
  // "3 · 2 · 1" before the mic opens (null = no countdown showing).
  int? _hfCountdown;
  // The "analysis started" bip plays once per listen attempt.
  bool _analysisBipPlayed = false;
  bool _hfAutoPausedSilence = false;
  // Listening-window countdown bar: fills left→right over the mic's
  // listenFor window; a full bar means the attempt timed out. Restarted on
  // every mic open (retries included).
  late final AnimationController _listenBarCtrl;

  @override
  void initState() {
    super.initState();
    final binding = WidgetsBinding.instance;
    final lifecycle = binding.lifecycleState;
    _appForeground =
        lifecycle == null || lifecycle == AppLifecycleState.resumed;
    binding.addObserver(this);
    _usesRealStt =
        !SttSimulator.isOn &&
        (widget.args.mode == QuizMode.handsFree ||
            widget.args.mode == QuizMode.voice);
    if (_usesRealStt) {
      _stt = ref.read(systemSpeechRecognitionProvider);
      _whisper = ref.read(whisperSpeechProvider);
      if (ref.read(accountsEnabledProvider)) {
        _elevenLabs = ref.read(elevenLabsSpeechProvider);
      }
    }
    _listenBarCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.args.source != QuizSource.grammar) {
        unawaited(
          ref
              .read(sessionChoicesProvider.notifier)
              .rememberMode(widget.args.mode),
        );
      }
      // The questions about the speech engines come before the session
      // starts, so a dialog never interrupts a turn.
      if (!_usesRealStt || _kTestMode) {
        unawaited(_loadSession());
      } else {
        unawaited(
          _askSpeechConsents().whenComplete(() {
            if (mounted) unawaited(_loadSession());
          }),
        );
      }
    });
  }

  Future<void> _loadSession() {
    _sessionStarted = true;
    _listenToken++;
    _stopPreviousCardCapture();
    _turnMachine = null;
    _hfPaused = false;
    _hfAutoPausedSilence = false;
    _hfNotHeard = false;
    _hfMisheard = false;
    _hfAnalyzing = false;
    _hfFailureKey = null;
    _hfCountdown = null;
    _voiceKbIndex = null;
    _foregroundApplied = _canRun;
    final quiz = ref.read(_quiz.notifier);
    final loading = quiz.loadCards(
      widget.args,
      promptLocale: uiLocaleCode(context),
    );
    quiz.setForeground(_foregroundApplied);
    return loading;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _listenToken++;
    _listenBarCtrl.dispose();
    _activeRace?.cancel();
    if (_sessionStarted && !_quitting) {
      unawaited(
        _stopTurnResources(
          _foregroundApplied ? _sessionDirector : null,
          releaseMic: _activeRace != null,
        ),
      );
    }
    _voiceLevel.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _quizRoute = ModalRoute.of(context);
    _shellRoute = ShellRouteVisibility.routeOf(context);
    // Apply provider changes outside build. Callbacks independently check the
    // actual route objects so a result cannot win during the transition frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncForeground();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appForeground = state == AppLifecycleState.resumed;
    _syncForeground();
  }

  void _syncForeground() {
    if (_quitting) {
      _finishQuitIfVisible();
      return;
    }
    if (!_sessionStarted || _canRun == _foregroundApplied) {
      return;
    }
    _foregroundApplied = _canRun;
    ref.read(_quiz.notifier).setForeground(_foregroundApplied);
    if (!_foregroundApplied) {
      unawaited(_interruptTurn());
    } else if (widget.args.mode == QuizMode.handsFree && !_hfPaused) {
      unawaited(_resumeHandsFree());
    }
  }

  Future<_TurnStopFailure?> _interruptTurn({bool confirmMic = false}) {
    _listenToken++; // every in-flight STT completion is now stale
    _hfCorrection = null;
    final releaseMic =
        _cancelActiveRace() ||
        (_canInteract && (_needsMicRelease || (confirmMic && _usesRealStt)));
    _listenBarCtrl.stop();
    setState(() {
      _hfAnalyzing = false;
      _hfFailureKey = null;
      _hfNotHeard = false;
      _hfMisheard = false;
      _hfCountdown = null;
    });
    ref.read(_quiz.notifier).setListening(false);
    if (releaseMic && confirmMic && _usesRealStt) {
      _sharedCapture ??= ref.read(sharedPcmCaptureProvider);
    }
    return _stopTurnResources(
      ref.read(audioDirectorProvider),
      releaseMic: releaseMic,
    );
  }

  /// Both capture modes must release before either can open on the next turn.
  /// The app-scoped services retain any unconfirmed native stop across routes.
  Future<void> _releaseTurnMicrophone() async {
    _raceSystemEngine?.detachSessionEnd();
    _systemModeEngine?.detachSessionEnd();
    final capture = _sharedCapture;
    await Future.wait<void>([
      if (capture != null)
        Future.sync(capture.stop).timeout(sttMicReleaseTimeout),
      if (_usesRealStt) _stt.stopListening(),
    ]);
  }

  Future<bool> _confirmStop(Future<void> Function() stop, String kind) async {
    try {
      await stop();
      return true;
    } catch (error) {
      sttLog('[QUIZ] $kind stop failed: $error');
      return false;
    }
  }

  Future<bool> _confirmMicrophoneRelease() {
    // Both capture services keep the native stop pending across timeouts.
    // Give an explicit retry its own bounded wait for that same stop.
    final stop = _confirmStop(_releaseTurnMicrophone, 'microphone');
    _microphoneStop = stop;
    unawaited(
      stop.then((released) {
        if (!identical(_microphoneStop, stop)) return;
        _needsMicRelease = !released;
        _microphoneStop = null;
      }),
    );
    return stop;
  }

  /// Can run during disposal using cached services only.
  Future<_TurnStopFailure?> _stopTurnResources(
    AudioDirector? director, {
    required bool releaseMic,
  }) {
    final microphone = releaseMic
        ? _confirmMicrophoneRelease()
        : _microphoneStop;
    if (director != null) {
      final stop = _confirmStop(director.stopAll, 'audio');
      _audioStop = stop;
      unawaited(
        stop.whenComplete(() {
          if (identical(_audioStop, stop)) _audioStop = null;
        }),
      );
    }
    return _turnStopResult(microphone, _audioStop);
  }

  Future<_TurnStopFailure?> _turnStopResult(
    Future<bool>? microphone,
    Future<bool>? audio,
  ) async {
    final micStopped = await microphone ?? true;
    final audioStopped = await audio ?? true;
    if (!micStopped) return _TurnStopFailure.microphone;
    if (!audioStopped) return _TurnStopFailure.audio;
    return null;
  }

  bool _acceptTurnStop(_TurnStopFailure? failure, bool Function() stale) {
    if (stale()) return false;
    if (failure == null) return true;
    _showReleaseFailure(audio: failure == _TurnStopFailure.audio);
    return false;
  }

  void _stopPreviousCardCapture() {
    // A loading or covered route can see another quiz's app-scoped services
    // listening. Only its own race gives it permission to stop a capture.
    if (!_cancelActiveRace()) return;
    unawaited(_confirmMicrophoneRelease());
  }

  Future<void> _resumeHandsFree() async {
    final card = ref.read(_quiz).currentCard;
    if (card == null) return;
    await _readPromptAndListen(card);
  }

  /// Owns playback of the current hands-free prompt and waits for it before
  /// recognizer preflight, countdown and microphone hand-off can begin.
  Future<void> _readPromptAndListen(
    QuizCard card, {
    bool retryRelease = false,
  }) async {
    final token = _listenToken;
    bool stale() => _turnStale(token, card);
    if (stale()) return;
    if (_usesRealStt) _sharedCapture ??= ref.read(sharedPcmCaptureProvider);
    final stopped = await _stopTurnResources(null, releaseMic: _usesRealStt);
    if (!_acceptTurnStop(stopped, stale)) return;
    if (!_kTestMode) {
      if (!await _playCurrentPrompt(card, stale, retryRelease: retryRelease)) {
        return;
      }
    }
    if (stale()) return;
    // Echo tail: let the room go quiet before the mic opens.
    await Future.delayed(const Duration(milliseconds: 250));
    if (stale()) return;
    sttLog('[HF] speech finished — calling _startListening');
    unawaited(_startListening(card));
  }

  Future<bool> _playCurrentPrompt(
    QuizCard card,
    bool Function() stale, {
    required bool retryRelease,
  }) async {
    var previousSpeech = _hfCorrection;
    _hfCorrection = null;
    while (!stale()) {
      final director = ref.read(audioDirectorProvider);
      final replaced = _replacedPromptDirector;
      try {
        await director.waitForAudioRelease(retryReplaced: retryRelease);
        await replaced
            ?.waitForPlayerRelease(retry: retryRelease)
            .timeout(AudioDirector.releaseTimeout);
      } catch (error) {
        sttLog('[QUIZ] player release failed before prompt: $error');
        if (!stale()) _showReleaseFailure(audio: true);
        return false;
      }
      if (stale()) return false;
      _replacedPromptDirector = null;
      if (!identical(director, ref.read(audioDirectorProvider))) continue;
      retryRelease = false;

      final grammarPrompt = card.grammarAudioPrompt;
      final result = await (grammarPrompt == null
          ? director.speakVocabularyPrompt(
              word: card.questionWord,
              wordLang: card.direction.questionLang,
              audioPath: card.questionAudioPath,
              previousSpeech: previousSpeech,
              keepGoing: () => !stale(),
            )
          : director.speakGrammarPrompt(
              instruction: grammarPrompt.instruction,
              instructionLang: grammarPrompt.locale,
              word: grammarPrompt.word,
              wordLang: card.direction.answerLang,
              previousSpeech: previousSpeech,
              keepGoing: () => !stale(),
            ));
      if (stale()) return false;
      if (result == StudyPromptResult.completed) return true;
      if (result == StudyPromptResult.cancelled &&
          !identical(director, ref.read(audioDirectorProvider))) {
        _replacedPromptDirector = director;
        previousSpeech = null;
        continue;
      }
      setState(() => _hfFailureKey = 'quiz.grammar_prompt_failed');
      return false;
    }
    return false;
  }

  /// Serializes mic starts: multiple recovery paths (not-heard, stopped-too-
  /// fast, noise-guard) schedule delayed retries, and two firing close
  /// together used to start OVERLAPPING sessions — the second killed the
  /// first, spawning death events, another retry, and another of Samsung's
  /// own recognizer chimes ("1 to 3 bips" per card, field log 2026-07-07).
  int? _listenStartInFlight;

  /// Enters the hands-free "analyse" phase: the mic captured speech (or
  /// closed after a real listen) and the verdict is pending. Plays the low
  /// closing tick so the user knows to stop talking. Idempotent per phase —
  /// reset when a new listen or card starts.
  void _enterAnalyzing() {
    if (_hfAnalyzing || widget.args.mode != QuizMode.handsFree) return;
    _listenBarCtrl.stop(); // mic closed — freeze the countdown
    _playAnalysisBip();
    if (mounted) setState(() => _hfAnalyzing = true);
  }

  /// The bip that says "your answer is being analysed" — once per attempt,
  /// after the mic closes with a verdict still pending.
  void _playAnalysisBip() {
    if (_analysisBipPlayed || widget.args.mode != QuizMode.handsFree) return;
    _analysisBipPlayed = true;
    if (!_kTestMode) {
      unawaited(ref.read(audioDirectorProvider).playListenDone());
    }
  }

  /// A quick "3 · 2 · 1" so the learner knows exactly when to speak (user
  /// request 2026-10-02). Returns false when the turn went stale meanwhile.
  Future<bool> _runCountdown(bool Function() stale) async {
    if (widget.args.mode != QuizMode.handsFree || _kTestMode) return !stale();
    for (final n in const [3, 2, 1]) {
      if (stale()) return false;
      if (mounted) setState(() => _hfCountdown = n);
      HapticFeedback.selectionClick();
      await Future<void>.delayed(const Duration(milliseconds: 400));
    }
    if (stale()) return false;
    setState(() => _hfCountdown = null);
    return true;
  }

  Future<void> _startListening(QuizCard card) async {
    if (_turnStale(_listenToken, card)) return;
    if (_listenStartInFlight == _listenToken) {
      sttLog('[HF] _startListening skipped — another start is in flight');
      return;
    }
    final token = ++_listenToken;
    _listenStartInFlight = token;
    final userId = ref.read(localOwnerIdProvider);
    bool stale() =>
        _turnStale(token, card) || ref.read(localOwnerIdProvider) != userId;
    try {
      _stopPreviousCardCapture();
      final stopped = await _stopTurnResources(
        null,
        releaseMic: _needsMicRelease,
      );
      if (!_acceptTurnStop(stopped, stale)) return;
      await _startListeningInner(card, token, stale);
    } catch (error) {
      await _handleVoiceAttemptFailure(error, stale);
    } finally {
      if (_listenStartInFlight == token) _listenStartInFlight = null;
    }
  }

  /// Abandons the listen attempt in progress (see [_activeRace]).
  bool _cancelActiveRace() {
    _voiceLevel.value = 0;
    final race = _activeRace;
    race?.cancel();
    _activeRace = null;
    if (_sttStatus != null && mounted) setState(() => _sttStatus = null);
    return race != null;
  }

  /// Local-first pipeline: the registry prefers the ready phone recognizer
  /// or local decoders. Shared decoders consume the same recorded utterance;
  /// network decoders receive it only after local recognition fails. Every
  /// guess is validated inside [SttRace] against the card's accepted
  /// answers, the first match wins, and the card is graded EXACTLY once —
  /// the race returns a single outcome (this also structurally prevents the
  /// triple-grade >100% score bug of 2026-07-19).
  // The per-session turn machine (race mode). Owns grade-once, the
  // not-heard ladder, retry pacing and the consecutive-silence auto-pause —
  // one instance per screen so the silence streak spans the whole session.
  VoiceTurnMachine? _turnMachine;
  late bool _turnCourseMode;

  Future<void> _startRaceListening(
    QuizCard card,
    String langCode,
    int sessionToken,
    SttEngineMode mode,
    bool Function() stale,
  ) async {
    _raceSystemEngine ??= SystemSttEngine(_stt, onDevice: true);
    _systemModeEngine ??= SystemSttEngine(_stt, onDevice: false);
    _raceWhisperEngine ??= WhisperSttEngine(_whisper);
    if (_elevenLabs case final cloud?) {
      _raceElevenLabsEngine ??= ElevenLabsSttEngine(cloud);
    }
    _racePhoneEngine ??= PhoneSttEngine(
      const MethodChannelPhonePcmRecognizer(),
    );
    // Compatible shared decoders use one recording. The registry prefers that
    // lane when a local decoder is ready and otherwise can use the system mic.
    // The cloud recognizer exists only with accounts; when it does, it keeps
    // its first place, which orders the network lanes of the race.
    _sttRegistry ??= SttEngineRegistry();
    if (_sttRegistry!.all.isEmpty) {
      if (_raceElevenLabsEngine case final cloud?) {
        _sttRegistry!.register(cloud);
      }
      _sttRegistry!
        ..register(_racePhoneEngine!)
        ..register(_raceSystemEngine!)
        ..register(_raceWhisperEngine!);
    }
    final courseMode = mode == SttEngineMode.race;
    if (courseMode) {
      await _racePhoneEngine!.prepare();
      if (stale()) return;
    }
    // Whisper becomes available for local decoding once its model is ready.
    // An installed model is loaded in the background; the 142 MB download
    // starts only after the user's consent (V1-23, asked before the hand-off
    // in _startListeningInner). This is enabled for debug APKs too: field
    // tests must exercise the same hybrid pipeline as the version we ship.
    if (courseMode && !_whisper.isReady && !_kTestMode) {
      unawaited(
        _whisper.ensureModel(
          allowDownload:
              ref.read(whisperConsentProvider) == WhisperConsent.granted,
        ),
      );
    }

    // Schedule the attempt after prompt playback and audio hand-off. The
    // command handler preflights each lane before the actual countdown and cue.
    final m = _turnMachine ??= ref.read(voiceTurnMachineFactoryProvider)();
    _turnCourseMode = courseMode;
    m.on(TurnStarted(sessionToken));
    m.on(SlateClean(sessionToken));
    m.on(PromptFinished(sessionToken));
    await _runTurnCommands(m.on(CueFinished(sessionToken)), card, langCode);
  }

  void _showReleaseFailure({bool audio = false}) {
    _listenBarCtrl.stop();
    ref.read(_quiz.notifier).setListening(false);
    if (widget.args.mode == QuizMode.handsFree) {
      setState(() {
        _hfAnalyzing = false;
        _hfNotHeard = false;
        _hfMisheard = false;
        _hfFailureKey = audio
            ? 'quiz.audio_release_failed_hf'
            : 'quiz.mic_release_failed_hf';
      });
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            (audio ? 'quiz.audio_release_failed' : 'quiz.mic_release_failed')
                .tr(),
          ),
        ),
      );
    }
  }

  /// True when the machine's turn no longer matches reality — unmounted, a
  /// newer listen session, another card, or a verdict already landed. The
  /// machine's own turn/terminal guards back this up.
  bool _turnStale(int turn, QuizCard card) {
    if (!mounted ||
        !_canRun ||
        _hfPaused ||
        _quitting ||
        turn != _listenToken) {
      return true;
    }
    final quiz = ref.read(_quiz);
    return !identical(quiz.currentCard, card) ||
        quiz.isComplete ||
        _voiceKbIndex == quiz.currentIndex ||
        quiz.answerState != QuizAnswerState.idle;
  }

  /// Executes the machine's commands for race mode (step 4 of the
  /// voice-orchestration refactor): policy lives in [VoiceTurnMachine], this
  /// is pure mechanism.
  Future<void> _runTurnCommands(
    List<TurnCommand> cmds,
    QuizCard card,
    String langCode,
  ) async {
    final m = _turnMachine!;
    final turn = m.turn;
    if (_turnStale(turn, card)) return;
    for (final cmd in cmds) {
      switch (cmd) {
        case CleanSlate():
        case PlayPrompt():
        case PlayCue():
          // Performed by the caller flow before the machine was handed the
          // turn; only seen on the initial hand-in.
          break;
        case OpenMic(:final useRescueEngine):
          unawaited(_runRaceLanes(card, langCode, rescue: useRescueEngine));
        case ShowAnalyzing():
          _enterAnalyzing();
        case ShowNotHeard(:final attempt, :final maxAttempts, :final misheard):
          sttLog('[RACE][HF] 🔇 pas entendu — attempt $attempt/$maxAttempts');
          ref.read(_quiz.notifier).setListening(false);
          if (widget.args.mode == QuizMode.handsFree) {
            if (mounted) {
              setState(() {
                _notHeardRetries = attempt; // "essai ${attempt+1}/max" banner
                _hfNotHeard = true;
                _hfMisheard = misheard;
                _hfAnalyzing = false; // retry prompt outranks "analyse"
              });
            }
          } else if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('quiz.stt_not_recognised'.tr()),
                duration: const Duration(seconds: 3),
                behavior: SnackBarBehavior.floating,
              ),
            );
          }
        case WaitThenRetry(:final duration):
          // Voice mode has no auto-retry protocol — the user re-taps the mic
          // (a fresh turn supersedes this one).
          if (widget.args.mode != QuizMode.handsFree) break;
          Future.delayed(duration, () {
            if (_turnStale(turn, card)) return;
            unawaited(
              _runTurnCommands(m.on(WaitElapsed(turn)), card, langCode),
            );
          });
        case GradeCorrect(:final candidate):
          _listenBarCtrl.stop();
          sttLog('[RACE][HF] ✅ "$candidate" validated — grading correct');
          _submitSpoken(candidate);
        case GradeWrong(:final transcript):
          _listenBarCtrl.stop();
          sttLog('[RACE][HF] ❌ "$transcript" never validated — grading wrong');
          _submitSpoken(transcript);
        case SkipCard():
          _listenBarCtrl.stop();
          sttLog('[RACE][HF] ⏭ silence — skipping WITHOUT grading');
          ref.read(_quiz.notifier).setListening(false);
          ref.read(_quiz.notifier).skipCurrentCard();
        case PauseSession():
          sttLog('[RACE][HF] 🔇🔇 consecutive silent cards — auto-pausing');
          setState(() {
            _hfAutoPausedSilence = true;
            _hfPaused = true;
          });
          ref.read(_quiz.notifier).setPaused(true);
          unawaited(_interruptTurn());
      }
    }
  }

  /// Only hands-free goes on by itself: Aloud waits for « Continuer », with what
  /// was heard and the listen button on the card.
  void _submitSpoken(String answer) => ref
      .read(_quiz.notifier)
      .submitVoiceAnswer(
        answer,
        isDrivingMode: true,
        autoAdvance: widget.args.mode == QuizMode.handsFree,
      );

  /// One listen attempt. Outcomes go back to the machine for grading,
  /// retries, skipping or pausing.
  Future<void> _runRaceLanes(
    QuizCard card,
    String langCode, {
    required bool rescue,
  }) async {
    final m = _turnMachine!;
    final turn = m.turn;
    final userId = ref.read(localOwnerIdProvider);
    bool stale() =>
        _turnStale(turn, card) || ref.read(localOwnerIdProvider) != userId;
    if (stale()) return;
    try {
      await _runRaceAttempt(card, langCode, m, stale, rescue: rescue);
    } catch (error) {
      await _handleVoiceAttemptFailure(error, stale);
    }
  }

  Future<void> _handleVoiceAttemptFailure(
    Object error,
    bool Function() stale,
  ) async {
    sttLog('[QUIZ] voice attempt failed: $error');
    if (stale()) return;
    // A detached attempt may have reached native mic startup. Join release
    // before any retry can start, including a retry during cleanup.
    final stopped = await _stopTurnResources(
      null,
      releaseMic: _cancelActiveRace(),
    );
    if (_acceptTurnStop(stopped, stale)) {
      _showVoiceAttemptFailure('quiz.voice_prepare_failed');
    }
  }

  Future<bool> _raceNetworkAvailable() async {
    try {
      return !isOffline(await Connectivity().checkConnectivity());
    } catch (error) {
      sttLog('[QUIZ] connectivity unknown; using local speech engines: $error');
      return false;
    }
  }

  void _showVoiceAttemptFailure(String key) {
    _listenBarCtrl.stop();
    ref.read(_quiz.notifier).setListening(false);
    if (widget.args.mode == QuizMode.handsFree) {
      setState(() {
        _hfCountdown = null;
        _hfAnalyzing = false;
        _hfNotHeard = false;
        _hfMisheard = false;
        _hfFailureKey = key;
      });
    } else {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(key.tr())));
    }
  }

  String _languageUnavailableText(String langCode) => [
    'quiz.stt_language_unavailable'.tr(
      namedArgs: {'lang': 'lang.$langCode'.tr()},
    ),
    if (_raceSystemEngine?.canAddLanguage(langCode) ?? false)
      'quiz.stt_add_language'.tr(),
  ].join(' ');

  /// Nothing can listen to this card: say why and let the learner type.
  void _fallBackToKeyboard(String message) {
    _listenBarCtrl.stop();
    // The learner answers by hand: the next silent card is not a second one
    // in a row.
    _turnMachine?.resetSilenceStreak();
    ref.read(_quiz.notifier).setListening(false);
    final handsFree = widget.args.mode == QuizMode.handsFree;
    setState(() {
      _voiceKbIndex = ref.read(_quiz).currentIndex;
      _hfKeyboardReason = handsFree ? message : null;
      _hfCountdown = null;
      _hfAnalyzing = false;
      _hfNotHeard = false;
      _hfMisheard = false;
    });
    if (!handsFree) {
      // The message can say where to add a language: leave time to read it.
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 8)),
      );
    }
  }

  /// Waits, for a few seconds at most, until an installed speech model is
  /// loaded. False when there was nothing to wait for, or when its loading
  /// already failed. Never downloads.
  Future<bool> _waitForInstalledModel() async {
    if (_whisper.isReady ||
        !_whisper.isSupported ||
        _kTestMode ||
        ref.read(speechModelStatusProvider).phase == SpeechModelPhase.failed) {
      return false;
    }
    try {
      if (!await _whisper.isModelInstalled()) return false;
      await _whisper.ensureModel().timeout(const Duration(seconds: 8));
    } catch (error) {
      sttLog('[WSP] the installed model did not load in time: $error');
    }
    return true;
  }

  Future<void> _runRaceAttempt(
    QuizCard card,
    String langCode,
    VoiceTurnMachine m,
    bool Function() stale, {
    required bool rescue,
    Set<SttEngine> refused = const {},
    bool cueHeard = false,
  }) async {
    final turn = m.turn;
    bool usable(SttEngine engine) =>
        !refused.contains(engine) &&
        !_missingLanguages.contains((engine, langCode));
    // System does not check the network before its fallback.
    final online = !_turnCourseMode || await _raceNetworkAvailable();
    if (stale()) return;
    // Without the learner's consent no engine may use the network (VOICE-19).
    final onlineAllowed =
        await ref.read(onlineSpeechConsentProvider.notifier).restored ==
        OnlineSpeechConsent.granted;
    if (stale()) return;
    // The phone's own recognizer first; under System, its default service,
    // which may use the network, comes second.
    var system = _raceSystemEngine!;
    if (usable(system)) await system.prepare(langCode: langCode);
    if (stale()) return;
    // No engine of the phone to try, only a language to add (VOICE-20).
    if (!system.isReady &&
        !system.microphoneDenied &&
        system.canAddLanguage(langCode)) {
      _missingLanguages.add((system, langCode));
    }
    final phoneListens = usable(system) && system.isReady;
    if (!_turnCourseMode && onlineAllowed && !phoneListens) {
      system = _systemModeEngine!;
      if (usable(system)) await system.prepare(langCode: langCode);
      if (stale()) return;
    }
    final systemReady = usable(system) && system.isReady;
    // An installed model that is still loading is worth waiting for when it
    // is the only engine of the phone for this language.
    final waited =
        _turnCourseMode &&
        !systemReady &&
        !system.microphoneDenied &&
        await _waitForInstalledModel();
    if (stale()) return;
    final engines = _turnCourseMode
        ? _sttRegistry!.select(
            langCode: langCode,
            online: online && onlineAllowed,
            rescue: rescue,
            excludedEngineIds: {
              for (final engine in _sttRegistry!.all)
                if (!usable(engine)) engine.id,
            },
          )
        : [if (systemReady) system];
    final recorder =
        _sharedCapture ?? ref.read<SharedPcmCapture>(sharedPcmCaptureProvider);
    _sharedCapture = recorder;
    final released = await _confirmMicrophoneRelease();
    final failure = released ? null : _TurnStopFailure.microphone;
    if (!_acceptTurnStop(failure, stale)) return;
    final shared = engines.any(
      (engine) => engine.capture == SttCapture.sharedPcm,
    );
    final micAllowed = !shared || await recorder.ensurePermission();
    final canOpen = engines.isNotEmpty && micAllowed;
    if (stale()) return;
    if (!canOpen) {
      final languageMissing = _missingLanguages.any(
        (missing) => missing.$2 == langCode,
      );
      if (refused.any((e) => !_missingLanguages.contains((e, langCode)))) {
        _showVoiceAttemptFailure('quiz.voice_prepare_failed');
        return;
      }
      // Nothing was heard because nothing could listen: say why (VOICE-05,
      // VOICE-06, VOICE-20), then fall back to the keyboard. Hands-free with a
      // refused microphone shows the message on the card like its other
      // microphone failures, without grading or skipping the card.
      final micDenied =
          !micAllowed || (engines.isEmpty && system.microphoneDenied);
      if (micDenied && widget.args.mode == QuizMode.handsFree) {
        _showVoiceAttemptFailure('quiz.stt_unavailable');
        return;
      }
      _fallBackToKeyboard(
        micDenied
            ? 'quiz.stt_unavailable'.tr()
            : languageMissing
            ? _languageUnavailableText(langCode)
            : 'quiz.stt_no_engine'.tr(),
      );
      return;
    }

    // All lanes are ready before the learner hears the opening cue. The
    // microphone opens only after the cue has cleared. An engine that takes
    // over from one that refused to start opens it at once: the learner has
    // already heard the cue, unless the change took time or came after the
    // learner had spoken.
    final cued = cueHeard && !waited;
    if (widget.args.mode == QuizMode.handsFree && !_kTestMode && !cued) {
      if (!await _runCountdown(stale)) return;
      if (stale()) return;
      HapticFeedback.selectionClick();
      try {
        final director = ref.read(audioDirectorProvider);
        await director.listenCue();
        if (!stale() && !identical(director, ref.read(audioDirectorProvider))) {
          throw const AudioPlaybackCancelled();
        }
      } catch (error) {
        sttLog('[QUIZ] opening cue failed: $error');
        if (!stale()) {
          setState(() => _hfFailureKey = 'quiz.listen_cue_failed');
        }
        return;
      }
      if (stale()) return;
    } else {
      // A voice-mode preparation can also outlive the director that handed
      // off the channel. Revalidate its replacement before opening the mic.
      try {
        await _withCurrentDirector(stale, (d) => d.waitForAudioRelease());
      } catch (error) {
        sttLog('[QUIZ] replaced audio release failed before listening: $error');
        if (!stale()) _showReleaseFailure(audio: true);
        return;
      }
      if (stale()) return;
    }

    m.on(MicOpened(turn));
    ref.read(_quiz.notifier).setListening(true);

    if (m.attempt == 0) {
      _prefetchFollowingCard(ref.read(_quiz).nextCard);
    }
    void runBar() {
      if (!_kTestMode) {
        _listenBarCtrl
          ..reset()
          ..forward();
      }
    }

    sttLog(
      '[RACE][HF] engines=${engines.map((e) => e.id).join("+")} '
      'online=$online turn=$turn attempt=${m.attempt} rescue=$rescue '
      'lang=$langCode',
    );
    _activeRace?.cancel(); // never two attempts alive at once
    final race = SttRace(engines, capture: shared ? recorder : null);
    _activeRace = race;
    _analysisBipPlayed = false;
    // User-tunable (Moi → Voix et écoute). The bar drains over exactly
    // this window, starting when the mic is really open.
    final listenWindow = Duration(
      seconds: ref.read(audioSettingsProvider).listenSeconds,
    );
    _listenBarCtrl
      ..stop()
      ..reset()
      ..duration = listenWindow;
    var barStarted = false;
    if (mounted) {
      setState(() {
        _sttOnline = online;
        _sttStatus = null;
      });
    }
    final outcome = await race.run(
      langCode: langCode,
      acceptedAnswers: card.acceptedAnswers,
      knownWords: card.knownWords,
      preserveGrammar: widget.args.source == QuizSource.grammar,
      promptHints: card.acceptedAnswers,
      // Shared capture: time to START answering — the window never cuts a
      // learner mid-word and awaits every analysis in flight. The phone
      // recognizer ends its own session after one utterance, so its window
      // is only an upper bound.
      timeout: listenWindow,
      restartOnSessionEnd: false,
      onStatus: (status) {
        if (!identical(_activeRace, race) || stale()) return;
        final micOpen =
            status.phase == SttPhase.listening ||
            status.phase == SttPhase.speaking;
        if (micOpen && !barStarted) {
          barStarted = true;
          runBar();
        }
        if (!micOpen || status.analyzing) _voiceLevel.value = 0;
        setState(() => _sttStatus = status);
      },
      onLevel: (level) {
        if (!identical(_activeRace, race) || stale()) return;
        if (_sttStatus?.analyzing ?? true) return;
        _voiceLevel.value = level;
      },
      onMicClosedPending: () {
        if (!identical(_activeRace, race) || stale()) return;
        unawaited(
          _runTurnCommands(m.micClosedPendingVerdict(turn), card, langCode),
        );
      },
      onPartial: (h) {
        if (!stale()) {
          ref.read(_quiz.notifier).setPartialTranscript(h.transcript);
        }
      },
    );
    if (identical(_activeRace, race)) _activeRace = null;
    if (outcome.cancelled || stale()) return;
    if (outcome.micReleaseFailed) {
      _needsMicRelease = true;
      _showReleaseFailure();
      return;
    }
    for (final engine in engines) {
      if (outcome.languageUnavailable.contains(engine.id)) {
        _missingLanguages.add((engine, langCode));
      }
    }
    // No engine of the phone listens to this card, and the online service,
    // the last resort, failed for another reason: trying again would ask the
    // learner to repeat for nothing. While Whisper listens, it may understand
    // the next try: the retries of the turn machine go on.
    if (!phoneListens &&
        engines.every((e) => e.requiresNetwork && usable(e)) &&
        (outcome.enginesFailed ||
            (!shared &&
                (outcome.captureInterrupted || outcome.startupRefused)))) {
      _fallBackToKeyboard('quiz.stt_failed'.tr());
      return;
    }
    if (outcome.captureInterrupted) {
      _showVoiceAttemptFailure('quiz.voice_capture_interrupted');
      return;
    }
    // A language that the engine does not have is not a silence: pass to the
    // next engine without asking the learner to repeat. In voice mode any
    // refusal to start does the same; in hands-free the others may be
    // passing, and the retries of the turn machine handle them.
    if (!engines.any(usable) ||
        (outcome.startupRefused && widget.args.mode == QuizMode.voice)) {
      // The screen must not say that it listens until the microphone opens
      // again. Hands-free then says that it opens.
      if (widget.args.mode == QuizMode.voice) {
        ref.read(_quiz.notifier).setListening(false);
      }
      setState(() {
        _sttStatus = null;
        _hfAnalyzing = false;
      });
      await _runRaceAttempt(
        card,
        langCode,
        m,
        stale,
        rescue: true,
        refused: {...refused, ...engines},
        // A shared recording is analysed after the learner has spoken.
        cueHeard: !shared,
      );
      return;
    }
    final hadReal = outcome.hadRealSession;

    _listenBarCtrl.stop();
    final heard = outcome.bestTranscript;
    final TurnEvent verdictEvent = outcome.matched
        ? MatchHeard(turn, outcome.matchedCandidate!)
        : (heard != null && heard.trim().isNotEmpty)
        ? WrongHeard(
            turn,
            heard,
            unsure:
                widget.args.mode == QuizMode.handsFree &&
                _closeToAnswer(outcome, card, langCode),
          )
        : NothingHeard(turn, hadRealWindow: hadReal);
    await _runTurnCommands(m.on(verdictEvent), card, langCode);
  }

  /// Hands-free HF-11: see [isUnsureMiss].
  bool _closeToAnswer(SttRaceOutcome outcome, QuizCard card, String langCode) =>
      isUnsureMiss(
        heard: {
          ?outcome.bestTranscript,
          for (final h in outcome.hypotheses)
            if (h.isFinal) ...[h.transcript, ...h.candidates],
        },
        acceptedAnswers: card.acceptedAnswers,
        langCode: langCode,
        grammar: widget.args.source == QuizSource.grammar,
      );

  Future<void> _startListeningInner(
    QuizCard card,
    int token,
    bool Function() stale,
  ) async {
    if (_hfNotHeard || _hfAnalyzing) {
      setState(() {
        _hfNotHeard = false;
        _hfMisheard = false;
        _hfAnalyzing = false;
      });
    }
    if (stale()) return;
    sttLog(
      '[HF] _startListening  token=$token  question="${card.questionWord}"  answerWords=${card.answerWords}',
    );
    if (SttSimulator.isOn) {
      ref.read(_quiz.notifier).setListening(true);
      await Future.delayed(const Duration(milliseconds: 800));
      if (stale()) return;
      final answer = switch (SttSimulator.mode) {
        // The answer as a learner says it: no annotation, one side of a
        // « / ».
        'correct' =>
          card.answerWords.isNotEmpty
              ? AnswerValidator.spokenVariants(
                      card.answerWords.first,
                    ).firstOrNull ??
                    ''
              : '',
        'wrong' => '__wrong__',
        _ => '',
      };
      _submitSpoken(answer);
      return;
    }

    final mode = await ref.read(sttEngineModeProvider.notifier).restored;
    if (stale()) return;

    // Wait for the question player to stop, then let Android settle the audio
    // route before STT grabs the mic. A fire-and-forget stop let late TTS
    // buffers overlap the first recognition frames on Samsung.
    sttLog('[HF] Triggering audio stop + verified focus-handover wait');
    try {
      await _withCurrentDirector(stale, (d) => d.handOffToMic());
    } catch (error) {
      sttLog('[HF] audio release failed: $error');
      if (!stale()) _showReleaseFailure(audio: true);
      return;
    }
    if (stale()) return;

    // Refactor 4c: EVERY voice turn — vocab AND grammar — runs on the
    // VoiceTurnMachine. Système is a system-only lane, Course adds the
    // offline Whisper lane. The legacy streaming path is gone; grammar's
    // short generated answers grade exactly like vocab through the race.
    await _startRaceListening(
      card,
      card.direction.answerLang,
      token,
      mode,
      stale,
    );
  }

  /// The questions a voice or hands-free quiz asks once, before the
  /// microphone: the model download, then the online speech service.
  Future<void> _askSpeechConsents() async {
    if (!_whisper.isReady && _whisper.isSupported) await _askWhisperConsent();
    if (mounted) await _askOnlineSpeechConsent();
  }

  /// Asks whether a spoken answer may go to the phone's online speech service
  /// (VOICE-19, Thomas's decision of 24 December). Closing the question with
  /// Android's Back is not an answer: nothing is sent, and the next quiz asks
  /// again.
  Future<void> _askOnlineSpeechConsent() async {
    if (!ref.read(onlineSpeechSupportedProvider)) return;
    final notifier = ref.read(onlineSpeechConsentProvider.notifier);
    if (await notifier.restored != OnlineSpeechConsent.unknown || !mounted) {
      return;
    }
    final answer = await showPondDialog<OnlineSpeechConsent>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text('quiz.online_speech_title'.tr()),
        content: Text('quiz.online_speech_body'.tr()),
        actions: [
          TextButton(
            key: const ValueKey(WidgetKeys.onlineSpeechRefuse),
            onPressed: () => Navigator.pop(ctx, OnlineSpeechConsent.refused),
            child: Text('quiz.online_speech_refuse'.tr()),
          ),
          TextButton(
            key: const ValueKey(WidgetKeys.onlineSpeechAccept),
            onPressed: () => Navigator.pop(ctx, OnlineSpeechConsent.granted),
            child: Text('quiz.online_speech_accept'.tr()),
          ),
        ],
      ),
    );
    if (answer != null) await notifier.set(answer);
  }

  /// Asks, before the 142 MB Whisper download, whether the user agrees
  /// (decision of 30 November, V1-23). Called before the session starts, and
  /// only when the model is not ready and the device can run it. Nothing is
  /// asked under the System setting, when the model is already installed, or
  /// when the user has already answered. Closing the dialog without a choice
  /// downloads nothing and asks again in a later quiz. The phone's recognizer
  /// listens either way.
  Future<void> _askWhisperConsent() async {
    try {
      final mode = await ref.read(sttEngineModeProvider.notifier).restored;
      if (mode != SttEngineMode.race || !mounted) return;
      final consent = await ref.read(whisperConsentProvider.notifier).restored;
      if (consent != WhisperConsent.unknown || !mounted) return;
      if (await _whisper.isModelInstalled() || !mounted) return;
      await _showWhisperConsentDialog();
    } catch (error) {
      // No answer means no download: the session still starts.
      sttLog('[WSP] consent question failed: $error');
    }
  }

  Future<void> _showWhisperConsentDialog() async {
    final answer = await showPondDialog<WhisperConsent>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('quiz.whisper_consent_title'.tr()),
        content: Text('quiz.whisper_consent_body'.tr()),
        actions: [
          TextButton(
            key: const ValueKey(WidgetKeys.whisperConsentRefuse),
            onPressed: () => Navigator.pop(ctx, WhisperConsent.refused),
            child: Text('quiz.whisper_consent_refuse'.tr()),
          ),
          TextButton(
            key: const ValueKey(WidgetKeys.whisperConsentDownload),
            onPressed: () => Navigator.pop(ctx, WhisperConsent.granted),
            child: Text('quiz.whisper_consent_download'.tr()),
          ),
        ],
      ),
    );
    if (answer != null) {
      await ref.read(whisperConsentProvider.notifier).set(answer);
    }
  }

  /// The speech model installation, above the recognizers' strip: progress,
  /// then "installed" until the next card, or the failure with "Try again".
  Widget _speechModelLine(int cardIndex, Color color) => Consumer(
    builder: (context, ref, _) {
      final status = ref.watch(speechModelStatusProvider);
      if (ref.watch(sttEngineModeProvider) != SttEngineMode.race ||
          status.phase == SpeechModelPhase.idle ||
          // Without the consent there is no download to tell or try again.
          (status.phase != SpeechModelPhase.installed &&
              ref.watch(whisperConsentProvider) != WhisperConsent.granted) ||
          (status.phase == SpeechModelPhase.installed &&
              _modelInstalledCard != cardIndex)) {
        return const SizedBox.shrink();
      }
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: SpeechModelStatusLine(status: status, color: color),
      );
    },
  );

  Future<void> _withCurrentDirector(
    bool Function() stale,
    Future<void> Function(AudioDirector) action,
  ) async {
    while (!stale()) {
      final director = ref.read(audioDirectorProvider);
      await action(director);
      if (stale() || identical(director, ref.read(audioDirectorProvider))) {
        return;
      }
    }
  }

  /// Warm the following voice and cache its clips while the learner answers.
  void _prefetchFollowingCard(QuizCard? card) {
    if (card == null || card.grammarAudioPrompt != null || _kTestMode) return;
    final audio = ref.read(audioPlayerServiceProvider);
    unawaited(audio.warmUp(card.progress.direction.questionLang));
    unawaited(
      audio.prefetch(
        card.questionWord,
        card.progress.direction.questionLang,
        audioPath: card.questionAudioPath,
      ),
    );
    if (card.answerWords.isNotEmpty) {
      unawaited(
        audio.prefetch(
          card.answerWords.first,
          card.progress.direction.answerLang,
          audioPath: card.answerAudioPath,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final quizState = ref.watch(_quiz);
    _sessionDirector = ref.watch(audioDirectorProvider);

    if (widget.args.mode == QuizMode.handsFree) {
      ref.listen(phoneCallProvider, (_, next) {
        setState(() => _phoneCall = next.valueOrNull ?? false);
        _syncForeground();
      });
    }
    ref.listen(localOwnerIdProvider, (_, _) {
      if (!_quitting && _foregroundApplied) unawaited(_interruptTurn());
    });
    ref.listen(speechModelStatusProvider, (_, next) {
      if (next.phase == SpeechModelPhase.installed) {
        setState(() => _modelInstalledCard = ref.read(_quiz).currentIndex);
      }
    });
    ref.listen<QuizState>(_quiz, (prev, next) {
      // Once per session; the summary says it again.
      if (next.notSaved && prev?.notSaved != true && !next.isComplete) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('quiz.session_not_saved'.tr())));
      }
      if (_canInteract &&
          prev?.answerState == QuizAnswerState.idle &&
          next.answerState != QuizAnswerState.idle) {
        final correct = next.answerState == QuizAnswerState.correct;
        // Sound effect for every mode. Muted in TEST_MODE: audio HAL calls
        // destabilize the CI emulator (suspected cause of the silent app-spawn
        // deaths that only ever hit the quiz E2E suites).
        if (!_kTestMode) {
          final director = ref.read(audioDirectorProvider);
          if (correct) {
            director.playCorrect();
          } else {
            director.playIncorrect();
          }
        }
        // Hands-free is eyes-off: pair the earcon with a distinct haptic.
        if (widget.args.mode == QuizMode.handsFree) {
          if (correct) {
            HapticFeedback.mediumImpact();
          } else {
            HapticFeedback.heavyImpact();
          }
        }
        // Auto-speak the revealed answer — see shouldSpeakAnswer for the policy.
        // (Also muted in TEST_MODE, same emulator-audio rationale as above.)
        final shouldSpeak =
            !_kTestMode &&
            shouldSpeakAnswer(widget.args.mode, correct: correct);
        if (shouldSpeak) {
          final card = next.currentCard;
          if (card != null && card.answerWords.isNotEmpty) {
            final answerLang = card.progress.direction.answerLang;
            final handsFree = widget.args.mode == QuizMode.handsFree;
            final speech = ref
                .read(audioDirectorProvider)
                .speak(
                  card.answerWords.first,
                  answerLang,
                  audioPath: card.answerAudioPath,
                  requirePlayback: handsFree,
                  keepGoing: () =>
                      mounted &&
                      _canRun &&
                      !_quitting &&
                      identical(ref.read(_quiz).currentCard, card),
                )
                .catchError((Object error) {
                  sttLog('[QUIZ] correction playback failed: $error');
                });
            if (handsFree) _hfCorrection = speech;
            unawaited(speech);
          }
        }
      }
      if (widget.args.mode == QuizMode.handsFree) {
        final cardChanged = prev?.currentIndex != next.currentIndex;
        final justLoaded = prev?.isLoading == true && !next.isLoading;
        // Backup trigger: cards appeared without an isLoading transition.
        final cardsJustAppeared =
            !justLoaded &&
            (prev?.cards.isEmpty ?? true) &&
            next.cards.isNotEmpty;
        final card = next.currentCard;
        if ((cardChanged || justLoaded || cardsJustAppeared) &&
            card != null &&
            !next.isComplete) {
          sttLog(
            '[HF] Card trigger: cardChanged=$cardChanged justLoaded=$justLoaded cardsJustAppeared=$cardsJustAppeared  idx=${next.currentIndex}  question="${card.questionWord}"  answers=${card.answerWords}',
          );
          // Invalidate the previous card's session NOW: a session left open
          // across the transition hears the new card's TTS question and
          // grades it against the old card (field log 2026-07-06 — "mouton"
          // spoken by the app's own voice failed the 양 card).
          _listenToken++;
          _stopPreviousCardCapture();
          // Clean slate at the card boundary (field report 2026-07-20): the
          // countdown bar kept the PREVIOUS card's frozen value all through
          // the new card's reading phase (it only reset when the next mic
          // opened) — zero it now.
          _listenBarCtrl
            ..stop()
            ..reset();
          // New card = back to the reading phase; don't let the previous
          // card's "analyse" banner linger over the new word.
          if (_hfAnalyzing ||
              _hfFailureKey != null ||
              _hfNotHeard ||
              _hfCountdown != null) {
            setState(() {
              _hfAnalyzing = false;
              _hfFailureKey = null;
              _hfNotHeard = false;
              _hfMisheard = false;
              _hfCountdown = null;
            });
          }
          unawaited(_readPromptAndListen(card));
        }
      }
    });

    if (!_sessionStarted || quizState.isLoading) {
      return const _QuizLoading();
    }

    if (quizState.errorMessage case final error?) {
      final prerequisiteList = quizState.grammarPrerequisiteListId;
      final grammarBlocked = quizState.isGrammarBlocked;
      final (actionLabel, destination) = switch ((
        grammarBlocked,
        prerequisiteList,
      )) {
        (true, final id?) => (
          'quiz.open_prerequisite_list',
          '/lists/${Uri.encodeComponent(id)}',
        ),
        (true, null) => ('v3.see_lessons', '/path'),
        _ => ('common.back', null),
      };
      final key = switch (error) {
        _ when grammarBlocked => 'start_session.rule_not_enough_words',
        _ when error == 'quiz.account_changed'.tr() => 'quiz.account_changed',
        _ when error == 'grammar.written_only'.tr() => 'grammar.written_only',
        _ => 'quiz.load_failed',
      };
      return _QuizMessage(
        icon: grammarBlocked ? Icons.lock_outline : Icons.error_outline,
        message: key.tr(),
        actions: [
          PondMainButton(
            label: actionLabel.tr(),
            onPressed: () => _quit(destination: destination),
          ),
        ],
      );
    }

    if (quizState.isEmpty) {
      return _QuizMessage(
        icon: Icons.inbox_outlined,
        message: 'quiz.no_cards_available'.tr(),
        actions: [
          PondMainButton(label: 'common.retry'.tr(), onPressed: _loadSession),
          PondLink(label: 'common.back'.tr(), onPressed: _quit, onWater: true),
        ],
      );
    }

    if (quizState.isComplete) {
      final words = sessionWords(quizState, target: widget.args.langB);
      return QuizSummary(
        correct: quizState.correctCount,
        total: quizState.displayTotal,
        toStudy: words.toStudy,
        known: words.known,
        notSaved: quizState.notSaved,
        onDone: _quit,
        onRestart: _loadSession,
        // The exercises of a lesson are not words.
        onDive: widget.args.source == QuizSource.grammar
            ? null
            : () => context.push(
                '/dive',
                extra: DiveArgs.words(
                  missedWords(quizState),
                  pair: (widget.args.langA, widget.args.langB),
                ),
              ),
      );
    }

    final card = quizState.currentCard;
    if (card == null) {
      return const _QuizLoading();
    }

    return switch (widget.args.mode) {
      QuizMode.voice => _buildVoiceStudy(quizState, card),
      QuizMode.flashcard => FlashcardStudy(
        quiz: quizState,
        onQuit: _quit,
        onFlip: () => ref.read(_quiz.notifier).flipCard(),
        onGrade: _gradeCard,
        onAdvance: _advance,
        onListen: _speakCardFace,
      ),
      QuizMode.typing => TypingStudy(
        quiz: quizState,
        nextReview: _nextReviewText(quizState.scheduledDays),
        onQuit: _quit,
        onSubmit: ref.read(_quiz.notifier).submitTextAnswer,
        onAdvance: _advance,
        onListen: (card) => _speakCardFace(card, back: true),
      ),
      QuizMode.handsFree => _buildHandsFreeStudy(quizState, card),
    };
  }

  // ── Hands-free controls ───────────────────────────────────────────────────
  void _toggleHfPause() {
    setState(() {
      _hfPaused = !_hfPaused;
      _hfAutoPausedSilence = false;
    });
    ref.read(_quiz.notifier).setPaused(_hfPaused);
    if (_hfPaused) {
      unawaited(_interruptTurn());
    } else {
      // Manual resume = the user says the environment is OK again.
      _turnMachine?.resetSilenceStreak();
      _hfRepeat();
    }
  }

  void _hfRepeat() {
    final card = ref.read(_quiz).currentCard;
    if (card == null) return;
    unawaited(
      _afterTurnStopped(
        card,
        () => _readPromptAndListen(card, retryRelease: true),
      ),
    );
  }

  Future<void> _hfSkip() async {
    // A deliberate skip is not a wrong answer: nothing is graded, the card
    // returns later in the session.
    final card = ref.read(_quiz).currentCard;
    if (card == null) return;
    await _afterTurnStopped(
      card,
      () => ref.read(_quiz.notifier).skipCurrentCard(),
    );
  }

  Widget _buildHandsFreeStudy(QuizState s, QuizCard card) {
    if (s.answerState != QuizAnswerState.idle) {
      return HandsFreeVerdict(quiz: s, onQuit: _quit);
    }
    if (_voiceKbIndex == s.currentIndex) {
      return HandsFreeKeyboard(
        quiz: s,
        reason: _hfKeyboardReason,
        modelStatus: _speechModelLine(s.currentIndex, PondPalette.inkSecondary),
        onQuit: _quit,
        onSubmit: (answer) => ref
            .read(_quiz.notifier)
            .submitTextAnswer(answer, autoAdvance: true),
        onSkip: () => ref.read(_quiz.notifier).skipCurrentCard(),
      );
    }
    if (_hfPaused) {
      return HandsFreePaused(
        quiz: s,
        silence: _hfAutoPausedSilence,
        onQuit: _quit,
        onResume: _toggleHfPause,
      );
    }

    // What to tell the learner — see hfCueFor for the sequence and its
    // priorities (user requests 2026-10-02).
    final phase = _sttStatus?.phase;
    final hfCue = hfCueFor(
      countdown: _hfCountdown,
      micRequested: s.isListening,
      phase: phase,
      verdictPending: _hfAnalyzing,
      notHeard: _hfNotHeard,
    );
    return HandsFreeStudy(
      quiz: s,
      cue: switch (hfCue) {
        HfCue.reading when _phoneCall => 'quiz.hf_paused'.tr(),
        HfCue.reading => 'quiz.hf_reading'.tr(),
        HfCue.countdown => 'quiz.stt_get_ready'.tr(),
        HfCue.opening => 'quiz.stt_opening'.tr(),
        HfCue.listening => 'quiz.stt_listening'.tr(
          namedArgs: {'lang': 'lang.${card.direction.answerLang}'.tr()},
        ),
        HfCue.hearing => 'quiz.stt_hearing'.tr(),
        HfCue.analyzing => 'quiz.hf_analyzing'.tr(),
        HfCue.notHeard when _hfMisheard => 'quiz.hf_misheard'.tr(),
        HfCue.notHeard => 'quiz.hf_not_heard_retry'.tr(
          namedArgs: {'attempt': '${_notHeardRetries + 1}', 'total': '3'},
        ),
      },
      countdown: _hfCountdown,
      micProblem: _hfFailureKey?.tr(),
      live: hfBarVisible(
        countdown: _hfCountdown,
        micRequested: s.isListening,
        phase: phase,
        verdictPending: _hfAnalyzing,
      ),
      timeSpent: _listenBarCtrl,
      status: _speechStatus(s),
      onQuit: _quit,
      onPause: _toggleHfPause,
      onRepeat: _hfRepeat,
      onSkip: _hfSkip,
    );
  }

  /// What the speech engines do, on the water: the installation of the model,
  /// then one chip for each engine.
  List<Widget> _speechStatus(QuizState s) => [
    _speechModelLine(s.currentIndex, PondPalette.of(context).onWater),
    if (s.isListening || !_sttOnline)
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: SttStatusStrip(
          status: _sttStatus,
          online: _sttOnline,
          labels: _sttLabels(),
        ),
      ),
  ];

  Future<void> _quit({String? destination}) async {
    if (_quitting || !_canInteract) return;
    _quitting = true;
    _quitDestination = destination;
    ref.read(_quiz.notifier).setForeground(false);
    await _interruptTurn();
    if (!mounted) return;
    _quitReady = true;
    _finishQuitIfVisible();
  }

  void _finishQuitIfVisible() {
    if (!_quitReady || !_canInteract) return;
    _quitReady = false;
    if (_quitDestination case final destination?) {
      context.pushReplacement(destination);
    } else if (context.canPop()) {
      context.pop();
    } else {
      context.go('/home');
    }
  }

  SttStatusLabels _sttLabels() => SttStatusLabels(
    engineName: (id) => switch (id) {
      'elevenlabs' => 'ElevenLabs',
      'whisper' => 'Whisper',
      'system' || 'phone' => 'quiz.stt_engine_system'.tr(),
      _ => id,
    },
    waiting: 'quiz.stt_engine_waiting'.tr(),
    sending: 'quiz.stt_engine_sending'.tr(),
    analyzing: 'quiz.stt_engine_analyzing'.tr(),
    empty: 'quiz.stt_engine_empty'.tr(),
    failed: 'quiz.stt_engine_failed'.tr(),
    offline: 'quiz.stt_offline'.tr(),
    noEngine: 'quiz.stt_no_engine'.tr(),
  );

  String? _nextReviewText(int? scheduledDays) => switch (scheduledDays) {
    null => null,
    0 => 'quiz.next_review_soon'.tr(),
    1 => 'quiz.next_review_tomorrow'.tr(),
    final days => 'quiz.next_review_in_days'.tr(namedArgs: {'days': '$days'}),
  };

  /// Cartes « Écouter » (CARD-09): reads the visible face's word in its own
  /// language.
  void _speakCardFace(QuizCard card, {required bool back}) {
    final direction = card.progress.direction;
    final text = back ? card.answerWords.firstOrNull : card.questionWord;
    if (text == null) return;
    unawaited(
      ref
          .read(audioDirectorProvider)
          .speak(
            text,
            back ? direction.answerLang : direction.questionLang,
            audioPath: back ? card.answerAudioPath : card.questionAudioPath,
            keepGoing: () =>
                mounted &&
                _canInteract &&
                !_quitting &&
                identical(ref.read(_quiz).currentCard, card),
          )
          .catchError((Object error) {
            sttLog('[QUIZ] card playback failed: $error');
          }),
    );
  }

  void _gradeCard(bool knew) {
    // The session is closing: too late for a grade.
    if (_quitting) return;
    ref
        .read(_quiz.notifier)
        .gradeFlashcard(knew ? FsrsRating.good : FsrsRating.again);
  }

  /// The next card, once the graded one has left the stack.
  void _advance() {
    if (!_quitting) ref.read(_quiz.notifier).advance();
  }

  Widget _buildVoiceStudy(QuizState s, QuizCard card) => VoiceStudy(
    quiz: s,
    typing: _voiceKbIndex == s.currentIndex,
    nextReview: _nextReviewText(s.scheduledDays),
    attempt: _sttStatus,
    voiceLevel: _voiceLevel,
    status: _speechStatus(s),
    onQuit: _quit,
    onSpeak: () => _startListening(card),
    onReveal: () => unawaited(
      _afterTurnStopped(
        card,
        () => ref.read(_quiz.notifier).submitVoiceAnswer(''),
      ),
    ),
    onType: () => unawaited(
      _afterTurnStopped(
        card,
        () => setState(() => _voiceKbIndex = s.currentIndex),
      ),
    ),
    onSubmit: ref.read(_quiz.notifier).submitTextAnswer,
    onAdvance: _advance,
    onListen: (card) => _speakCardFace(card, back: true),
  );

  Future<void> _afterTurnStopped(
    QuizCard card,
    FutureOr<void> Function() action,
  ) async {
    if (_turnStale(_listenToken, card)) return;
    final stopped = _interruptTurn(confirmMic: true);
    final token = _listenToken;
    if (_acceptTurnStop(await stopped, () => _turnStale(token, card))) {
      await action();
    }
  }
}

// ── Screens without a card ────────────────────────────────────────────────────

class _QuizLoading extends StatelessWidget {
  const _QuizLoading();

  @override
  Widget build(BuildContext context) => PondWater(
    child: Scaffold(
      backgroundColor: Colors.transparent,
      body: Center(
        child: CircularProgressIndicator(
          color: PondPalette.of(context).label,
          strokeWidth: 2,
        ),
      ),
    ),
  );
}

/// Why there is no card, and what to do then.
class _QuizMessage extends StatelessWidget {
  const _QuizMessage({
    required this.icon,
    required this.message,
    required this.actions,
  });

  final IconData icon;
  final String message;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final onWater = PondPalette.of(context).onWater;
    return PondWater(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: ScrollAffordance(
            hint: 'v3.scroll_hint'.tr(),
            padding: const EdgeInsets.all(32),
            fillViewport: true,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(icon, size: 48, color: onWater),
                const SizedBox(height: 16),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: PondText.body.copyWith(color: onWater),
                ),
                const SizedBox(height: 24),
                ...actions,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
