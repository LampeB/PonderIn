// ignore_for_file: invalid_use_of_internal_member
import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart' show PlayerState;
import 'package:audioplayers_platform_interface/audioplayers_platform_interface.dart'
    show GlobalAudioEvent, GlobalAudioplayersPlatformInterface;
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ponderin/core/constants/app_constants.dart';
import 'package:ponderin/core/errors/app_exception.dart';
import 'package:ponderin/core/errors/failure.dart';
import 'package:ponderin/core/grammar/grammar_drill_generator.dart';
import 'package:ponderin/core/stt_simulator.dart';
import 'package:ponderin/core/utils/answer_validator.dart';
import 'package:ponderin/core/utils/list_mastery.dart';
import 'package:ponderin/core/utils/pcm_segmenter.dart';
import 'package:ponderin/core/theme/pond_palette.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/data/datasources/local/daos/concept_dao.dart';
import 'package:ponderin/data/repositories/vocabulary_repository_impl.dart';
import 'package:ponderin/domain/entities/app_user.dart';
import 'package:ponderin/domain/entities/grammar_rule.dart';
import 'package:ponderin/domain/entities/variant_progress.dart';
import 'package:ponderin/domain/repositories/auth_repository.dart';
import 'package:ponderin/domain/repositories/progress_repository.dart';
import 'package:ponderin/domain/usecases/quiz/get_due_cards_usecase.dart';
import 'package:ponderin/presentation/navigation/shell_route_visibility.dart';
import 'package:ponderin/presentation/providers/audio/audio_provider.dart';
import 'package:ponderin/presentation/providers/auth/auth_provider.dart';
import 'package:ponderin/presentation/providers/grammar/grammar_provider.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import 'package:ponderin/presentation/providers/notifications/notification_provider.dart';
import 'package:ponderin/presentation/providers/quiz/quiz_history_provider.dart';
import 'package:ponderin/presentation/providers/quiz/streak_provider.dart';
import 'package:ponderin/presentation/providers/purchases/purchase_provider.dart';
import 'package:ponderin/presentation/providers/quiz/dive_provider.dart';
import 'package:ponderin/presentation/providers/quiz/quiz_provider.dart';
import 'package:ponderin/presentation/providers/quiz/session_choices_provider.dart';
import 'package:ponderin/presentation/providers/settings/audio_settings_provider.dart';
import 'package:ponderin/presentation/providers/settings/stt_engine_mode_provider.dart';
import 'package:ponderin/presentation/providers/speech/elevenlabs_speech_provider.dart';
import 'package:ponderin/presentation/providers/speech/shared_pcm_capture_provider.dart';
import 'package:ponderin/presentation/providers/speech/system_speech_recognition_provider.dart';
import 'package:ponderin/presentation/providers/settings/whisper_consent_provider.dart';
import 'package:ponderin/presentation/providers/settings/online_speech_consent_provider.dart';
import 'package:ponderin/presentation/providers/speech/whisper_speech_provider.dart';
import 'package:ponderin/presentation/screens/quiz/quiz_screen.dart';
import 'package:ponderin/presentation/screens/quiz/typing_study.dart';
import 'package:ponderin/presentation/screens/home/today_screen.dart';
import 'package:ponderin/presentation/screens/import/import_from_link_screen.dart';
import 'package:ponderin/presentation/screens/lists/list_detail_screen.dart';
import 'package:ponderin/presentation/widgets/mic_button.dart';
import 'package:ponderin/presentation/widgets/pond_card.dart';
import 'package:ponderin/presentation/widgets/pond_card_stack.dart';
import 'package:ponderin/presentation/widgets/pond_water.dart';
import 'package:ponderin/presentation/widgets/study/study_page.dart';
import 'package:ponderin/presentation/widgets/study/study_verdict.dart';
import 'package:ponderin/presentation/widgets/study/stt_status_strip.dart';
import 'package:ponderin/services/audio/audio_player_service.dart';
import 'package:ponderin/services/audio/audio_ports.dart';
import 'package:ponderin/services/audio/flutter_tts_service.dart';
import 'package:ponderin/services/notifications/notification_service.dart';
import 'package:ponderin/services/quiz_orchestration/audio_director.dart';
import 'package:ponderin/services/quiz_orchestration/voice_turn_machine.dart';
import 'package:ponderin/services/speech/elevenlabs_speech_service.dart';
import 'package:ponderin/services/speech/pcm_microphone.dart';
import 'package:ponderin/services/speech/shared_pcm_capture.dart';
import 'package:ponderin/services/speech/stt_engine.dart';
import 'package:ponderin/services/speech/speech_model_status.dart';
import 'package:ponderin/services/speech/whisper_speech_service.dart';
import '../../helpers/fake_remote.dart';
import '../../helpers/pump_screen.dart';
import '../../helpers/rendered_text_contrast.dart';
import 'package:ponderin/data/seed/declared_answers.dart';
import '../../helpers/local_owner.dart';

/// Quiz screen end-to-end at the widget level: flashcard flip + self-grade
/// through to the summary, and the typing mode verdict flow. Runs against a
/// real in-memory drift DB (enrichment + FSRS persistence) with the network,
/// audio, notification and review seams faked.
///
/// The timers of the spoken turns run in host tests (TEST_MODE is off), so no
/// pumpAndSettle anywhere — fixed pumps only.

final _now = DateTime(2026, 7, 3);

class _WidgetAudioGlobal extends GlobalAudioplayersPlatformInterface {
  @override
  Future<void> init() async {}

  @override
  Stream<GlobalAudioEvent> getGlobalEventStream() => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoopAudio implements AudioPlayerService {
  final spoken = <String>[];
  final spokenLanguages = <String>[];

  @override
  Future<void> warmUp(String langCode) async {}
  @override
  Future<void> prefetch(
    String text,
    String langCode, {
    String? audioPath,
  }) async {}
  @override
  Future<void> speak(
    String text,
    String langCode, {
    String? audioPath,
    bool requirePlayback = false,
    bool Function()? keepGoing,
  }) async {
    spoken.add(text);
    spokenLanguages.add(langCode);
  }

  @override
  Future<void> retryDisposal() => stop();
  @override
  Future<void> stop() async {}
  @override
  Future<PlayerState> get state async => PlayerState.stopped;
  @override
  bool get isSpeaking => false;
  @override
  void dispose() {}
}

class _TestDirector extends AudioDirector {
  _TestDirector([AudioPlayerService? audio, this.verifyAudioHandoff = false])
    : super(audio ?? _NoopAudio());

  final bool verifyAudioHandoff;
  int cues = 0;
  int endCues = 0;
  int incorrectCues = 0;
  int stops = 0;
  bool verifyNativeStop = false;
  Completer<void>? pendingStop;
  Completer<void>? pendingCue;

  @override
  Future<void> chainQuiet({
    int cycles = 3,
    Duration firstStartWindow = Duration.zero,
    Duration nextStartWindow = Duration.zero,
    Duration utteranceCap = Duration.zero,
    bool Function()? keepGoing,
  }) async {}

  @override
  Future<void> handOffToMic({Duration focusBeat = Duration.zero}) async {
    if (verifyAudioHandoff) await super.handOffToMic(focusBeat: focusBeat);
  }

  @override
  Future<void> listenCue({Duration clearance = Duration.zero}) async {
    cues++;
    await pendingCue?.future;
  }

  @override
  Future<void> playCorrect() async {}

  @override
  Future<void> playIncorrect() async => incorrectCues++;

  @override
  Future<void> playListenDone() async => endCues++;

  @override
  Future<void> stopAll() async {
    stops++;
    await pendingStop?.future;
    if (verifyNativeStop || verifyAudioHandoff) await super.stopAll();
  }
}

class _BlockingPromptAudio extends _NoopAudio {
  final utterances = <(String, String, Completer<void>)>[];
  int stops = 0;

  @override
  Future<void> speak(
    String text,
    String langCode, {
    String? audioPath,
    bool requirePlayback = false,
    bool Function()? keepGoing,
  }) {
    final done = Completer<void>();
    utterances.add((text, langCode, done));
    return done.future;
  }

  @override
  Future<void> stop() async => stops++;
}

class _DelayedQuietDirector extends _TestDirector {
  _DelayedQuietDirector(super.audio);

  final waiting = Completer<void>();
  final ready = Completer<void>();

  @override
  Future<void> quiet({Duration timeout = const Duration(seconds: 5)}) {
    waiting.complete();
    return ready.future;
  }
}

class _AudioAwaitingRelease extends _NoopAudio {
  bool playing = true;
  bool refuseStop = false;
  Future<void>? pendingStop;
  int stops = 0;

  @override
  bool get isSpeaking => playing;

  @override
  Future<void> stop() async {
    stops++;
    if (refuseStop) throw StateError('audio still playing');
    await pendingStop;
    playing = false;
  }
}

class _FakeCapture implements SharedPcmCapture {
  int opens = 0;
  bool canOpen = true;
  _FakeCaptureSession? session;
  Future<bool> Function()? checkPermission;
  void Function(_FakeCaptureSession)? onOpen;

  @override
  Duration get releaseTimeout => sttMicReleaseTimeout;

  @override
  Future<bool> ensurePermission() async {
    final check = checkPermission;
    return check == null || await check();
  }

  @override
  Future<PcmCaptureSession?> open({
    required void Function(bool) onSpeechChange,
    required void Function(PcmSegment) onSegment,
    required void Function(Object) onInterruption,
    void Function(double level)? onLevel,
  }) async {
    opens++;
    if (!canOpen) return null;
    final opened = session = _FakeCaptureSession(
      onSegment,
      onSpeechChange,
      onLevel,
    );
    onOpen?.call(opened);
    return opened;
  }

  @override
  Future<void> stop() async {
    await session?.close();
  }

  @override
  Future<void>? waitForMicrophoneRelease() => null;

  @override
  void dispose() {}
}

class _StreamingMicrophone implements PcmMicrophone {
  final recordings = <StreamController<Uint8List>>[];
  Future<void> Function()? onStop;
  int stops = 0;

  @override
  Future<bool> hasPermission() async => true;

  @override
  Future<Stream<Uint8List>> startVoiceStream() async {
    final recording = StreamController<Uint8List>.broadcast();
    recordings.add(recording);
    return recording.stream;
  }

  @override
  Future<void> stop() async {
    stops++;
    await onStop?.call();
    await recordings.last.close();
  }

  @override
  void dispose() {}
}

class _FakeCaptureSession implements PcmCaptureSession {
  _FakeCaptureSession(this.onSegment, this.onSpeechChange, this.onLevel);

  final void Function(PcmSegment) onSegment;
  final void Function(bool) onSpeechChange;
  final void Function(double)? onLevel;
  bool closed = false;
  Future<void>? pendingClose;
  Object? closeError;
  int closeCalls = 0;

  void answer() => onSegment(PcmSegment(Uint8List(32000), 1000, 5000));

  @override
  bool get inSpeech => false;

  @override
  Future<PcmSegment?> close({bool flush = false}) async {
    closeCalls++;
    await pendingClose;
    if (closeError case final error?) throw error;
    closed = true;
    return null;
  }
}

class _FakeWhisper implements WhisperSpeechService {
  int decodes = 0;
  bool ready = true;

  /// The model file is on the device (loading it needs no download).
  bool installed = true;

  /// The device can run the model (Android).
  bool supported = true;

  /// Thrown by the installed-model check, when set.
  Object? installedError;
  int modelRequests = 0;

  /// Loading an installed model ends here, when set.
  Completer<void>? pendingLoad;

  /// The allowDownload argument of each ensureModel call.
  final downloadsAllowed = <bool>[];
  Completer<String?>? pendingDecode;

  @override
  bool get isReady => ready;

  @override
  bool get isSupported => supported;

  @override
  Future<bool> isModelInstalled() async {
    if (installedError case final error?) throw error;
    return installed;
  }

  /// The real service downloads the 142 MB model here only when
  /// allowDownload is true (after consent, V1-23).
  @override
  Future<void> ensureModel({
    bool allowDownload = false,
    bool retry = false,
  }) async {
    modelRequests++;
    downloadsAllowed.add(allowDownload);
    if (retry) retries++;
    if (pendingLoad case final load?) {
      await load.future;
      ready = true;
    }
  }

  /// Calls made by the "Try again" button of a failed installation.
  int retries = 0;

  @override
  bool get isListening => false;

  @override
  Future<void> stopListening({bool keepPendingTranscripts = false}) async {}

  @override
  void cancelSharedTranscriptions() {}

  @override
  Future<String?> transcribeSegment({
    required Uint8List pcm16,
    required String langCode,
    required List<String> promptHints,
  }) async {
    decodes++;
    return pendingDecode == null
        ? promptHints.single
        : await pendingDecode!.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _InitialModelStatus extends SpeechModelStatusNotifier {
  _InitialModelStatus(this.initial);
  final SpeechModelStatus initial;

  @override
  SpeechModelStatus build() => initial;
}

class _FakeScribe implements ElevenLabsSpeechService {
  final languages = <String>[];
  String? transcript;

  @override
  bool get isListening => false;

  @override
  Future<void> stopListening() async {}

  @override
  Future<String?> transcribeSegment({
    required Uint8List pcm16,
    required String langCode,
    required String expectedWord,
  }) async {
    languages.add(langCode);
    return transcript;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _VoiceHarness {
  _VoiceHarness({
    Completer<bool>? preparePhone,
    FutureOr<bool> Function()? probePhone,
    AudioPlayerService? promptAudio,
    bool verifyAudioHandoff = false,
    FutureOr<List<String>> Function()? checkConnectivity,
    FutureOr<bool> Function(String locale)? localSystemSupport,
    FutureOr<bool> Function()? startSystem,
    bool Function()? acceptSystemStop,
    Future<void>? systemRelease,
  }) : director = _TestDirector(promptAudio, verifyAudioHandoff) {
    SttSimulator.mode = '';
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const phone = MethodChannel('ponderin/pcm_speech');
    const connectivity = MethodChannel(
      'dev.fluttercommunity.plus/connectivity',
    );
    // speech_to_text caches a successful initialize for the whole file;
    // has_permission is asked on every preparation, so a refused microphone
    // is seen anyway.
    messenger.setMockMethodCallHandler(_permissionsChannel, (call) async {
      if (call.method == 'has_permission') return systemPermission;
      return true;
    });
    messenger.setMockMethodCallHandler(_speech, (call) async {
      if (call.method == 'supportsOnDeviceRecognition') {
        final locale = call.arguments['locale'] as String;
        systemProbes.add(locale);
        return localSystemSupport == null
            ? false
            : await localSystemSupport(locale);
      }
      if (call.method == 'canAddOfflineLanguage') return canAddLanguage;
      if (call.method == 'listen') {
        systemSession = call.arguments['session'] as int;
        systemListens++;
        systemOnDevice.add(call.arguments['onDevice'] as bool);
        return startSystem == null ? true : await startSystem();
      }
      if (call.method == 'stop') {
        systemStops++;
        if (!(acceptSystemStop?.call() ?? true)) return false;
        final session = call.arguments['session'] as int;
        unawaited(() async {
          await systemRelease;
          await systemEvent('released', const {}, session: session);
        }());
        return true;
      }
      return null;
    });
    messenger.setMockMethodCallHandler(phone, (call) async {
      if (call.method == 'recognize') {
        phoneRequests++;
        return await phoneReply();
      }
      if (call.method != 'isSupported') return null;
      phonePrepares++;
      if (probePhone != null) return await probePhone();
      return preparePhone == null ? false : await preparePhone.future;
    });
    messenger.setMockMethodCallHandler(connectivity, (_) async {
      return checkConnectivity == null ? ['none'] : await checkConnectivity();
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(_speech, null);
      messenger.setMockMethodCallHandler(_permissionsChannel, null);
      messenger.setMockMethodCallHandler(phone, null);
      messenger.setMockMethodCallHandler(connectivity, null);
    });
  }

  static const _speech = MethodChannel('ponderin/system_speech');
  static const _permissionsChannel = MethodChannel(
    'plugin.csdcorp.com/speech_to_text',
  );
  final capture = _FakeCapture();
  final whisper = _FakeWhisper();
  // The phone's answer to the system recognizer's microphone permission.
  bool systemPermission = true;

  /// Whether Google voice typing said it lacks the language.
  bool canAddLanguage = false;
  final scribe = _FakeScribe();
  final _TestDirector director;
  final systemProbes = <String>[];
  int systemListens = 0;
  int systemStops = 0;
  int? systemSession;
  int phonePrepares = 0;

  /// The onDevice argument of each system listen: false may go online.
  final systemOnDevice = <bool>[];

  /// Recordings sent to the phone's service, which may go online.
  int phoneRequests = 0;
  FutureOr<Map<String, Object>?> Function() phoneReply = () => null;

  Future<void> systemFinalResult(String transcript) => systemEvent('result', {
    'isFinal': true,
    'alternates': [
      {'words': transcript, 'confidence': .95},
    ],
  });

  Future<void> systemEvent(
    String method,
    Map<String, Object?> arguments, {
    int? session,
  }) {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    return messenger.handlePlatformMessage(
      _speech.name,
      _speech.codec.encodeMethodCall(
        MethodCall(method, {'session': session ?? systemSession, ...arguments}),
      ),
      null,
    );
  }
}

class _SilentFilePlayer implements FileAudioPlayer {
  @override
  Future<void> setPlaybackRate(double rate) async {}
  @override
  Future<void> playFile(
    String path, {
    bool waitForCompletion = false,
    bool Function()? keepGoing,
  }) async {}
  @override
  Future<void> stop() async {}
  @override
  Future<PlayerState> get state async => PlayerState.stopped;
  @override
  bool get isPlaying => false;
  @override
  Future<void> release() async {}
  @override
  Future<void> dispose() async {}
}

class _RejectingFilePlayer extends _SilentFilePlayer {
  int starts = 0;
  int releases = 0;
  final released = Completer<void>();

  @override
  Future<void> playFile(
    String path, {
    bool waitForCompletion = false,
    bool Function()? keepGoing,
  }) {
    starts++;
    return Future.error(PlatformException(code: 'AndroidAudioError'));
  }

  @override
  Future<void> release() {
    releases++;
    return released.future;
  }
}

class _FakeProgressRepo implements ProgressRepository {
  _FakeProgressRepo(this.due, {this.loadFailure});
  final List<VariantProgress> due;
  final AppException? loadFailure;
  final saved = <VariantProgress>[];
  final _importedCards = <VariantProgress>[];
  int? committedDays;
  Completer<void>? pendingCommit;
  Future<void>? pendingInitialLoad;
  Future<List<VariantProgress>> Function(String, QuizDirection)? importedDue;

  @override
  Future<Result<List<VariantProgress>>> getDueCards({
    required String userId,
    required String listId,
    required QuizDirection direction,
    String? langA,
    String? langB,
    int limit = 20,
    bool includeScheduled = false,
    bool toStudyOnly = false,
  }) async {
    if (loadFailure case final failure?) return Failure(failure);
    if (listId == 'l') await pendingInitialLoad;
    final imported = importedDue;
    final cards = imported != null && listId != 'l'
        ? await imported(listId, direction)
        : due;
    if (!identical(cards, due)) _importedCards.addAll(cards);
    return Success(
      cards.where((p) => p.direction == direction).take(limit).toList(),
    );
  }

  @override
  Future<Result<List<VariantProgress>>> getAllDueCards({
    required String userId,
    required QuizDirection direction,
    String? langA,
    String? langB,
    int limit = 20,
  }) => getDueCards(
    userId: userId,
    listId: '',
    direction: direction,
    limit: limit,
  );

  @override
  Future<Result<int>> countMasteredWords(String userId) async =>
      const Success(0);

  @override
  Future<Result<VariantProgress>> mutateProgress({
    required String variantId,
    required QuizDirection direction,
    required VariantProgress Function(VariantProgress) mutate,
  }) async {
    final latest = [...saved.reversed, ...due, ..._importedCards].firstWhere(
      (progress) =>
          progress.variantId == variantId && progress.direction == direction,
    );
    await pendingCommit?.future;
    final updated = mutate(latest);
    final days = committedDays;
    final committed = days == null
        ? updated
        : updated.copyWith(scheduledDays: days);
    saved.add(committed);
    return Success(committed);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FailingAnswerVariantDao extends ConceptDao {
  _FailingAnswerVariantDao(super.db);

  final languagesRead = <String>[];

  @override
  Future<List<WordVariantsTableData>> getVariantsByConceptIds(
    List<String> conceptIds,
    String langCode, {
    bool firstPerConcept = false,
  }) async {
    languagesRead.add(langCode);
    if (langCode == 'ko') {
      throw StateError('SQLite answer-variant query failed');
    }
    return super.getVariantsByConceptIds(
      conceptIds,
      langCode,
      firstPerConcept: firstPerConcept,
    );
  }
}

class _DelayedSttMode extends SttEngineModeNotifier {
  final preference = Completer<SttEngineMode>();

  @override
  Future<SttEngineMode> get restored => preference.future;
}

class _FakeAuthRepo implements AuthRepository {
  Future<void>? pendingStreak;
  int streakUpdates = 0;
  @override
  AppUser? get currentUser => null;

  @override
  Future<Result<void>> updateStreak({
    required String userId,
    required DateTime studyDate,
  }) async {
    streakUpdates++;
    await pendingStreak;
    return const Success(null);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuthNotifier extends AuthNotifier {
  @override
  Future<AppUser?> build() async => null;
  @override
  Future<void> reloadProfile() async {}

  @override
  AppUser? useLocalSession() => ref.read(currentUserProvider);
}

class _PendingImportRemote extends FakeRemote {
  final pending = Completer<Result<Map<String, dynamic>?>>();

  @override
  Future<Result<Map<String, dynamic>?>> fetchPublicListByToken(String token) =>
      pending.future;
}

const _sharedImport = Success<Map<String, dynamic>?>({
  'name': 'Liste partagée',
  'description': null,
  'concepts': [
    {
      'word_variants': [
        {'word': 'merci', 'lang_code': 'fr', 'is_primary': true, 'position': 0},
        {'word': '감사합니다', 'lang_code': 'ko', 'is_primary': true, 'position': 0},
      ],
    },
  ],
});

AppUser _importAccount() =>
    AppUser(id: 'u', email: 'u@example.test', username: 'u', createdAt: _now);

class _CachedPrompt implements AudioAssetCache {
  final invalidated = <String>[];

  @override
  Future<String?> downloadAndCache(String audioPath) async =>
      '/cache/prompt.mp3';

  @override
  Future<void> invalidate(String audioPath) async => invalidated.add(audioPath);

  @override
  void scheduleIdleCacheCleanup() {}
}

class _DelayedPromptCache extends _CachedPrompt {
  _DelayedPromptCache(this.lookup);

  Future<String?> lookup;

  @override
  Future<String?> downloadAndCache(String audioPath) => lookup;
}

class _PendingDeviceSpeech implements DeviceSpeech {
  final playback = Completer<void>();
  final released = Completer<void>();
  int speaks = 0;
  int disposals = 0;

  @override
  Future<void> speak(
    String text,
    String langCode, {
    bool Function()? keepGoing,
  }) {
    speaks++;
    return playback.future;
  }

  @override
  Future<void> warmUp(String langCode) async {}
  @override
  Future<void> stop() async {}
  @override
  bool get isSpeaking => speaks > 0 && !playback.isCompleted;
  @override
  Future<void> dispose() {
    disposals++;
    return released.future;
  }
}

/// The settings as the learner left them: a listening time already chosen.
class _ChosenListenTime extends AudioSettingsNotifier {
  _ChosenListenTime(this.seconds);
  final int seconds;

  @override
  AudioSettings build() => AudioSettings(listenSeconds: seconds);
}

class _RestoringAudioSettings extends AudioSettingsNotifier {
  final restored = Completer<double>();

  @override
  AudioSettings build() {
    unawaited(
      restored.future.then((rate) {
        state = AudioSettings(speechRate: rate);
      }),
    );
    return const AudioSettings();
  }
}

class _FakeNotifService implements NotificationService {
  int cancelledStreaks = 0;
  bool warningArmed = false;
  final scheduledStreaks = <int>[];
  @override
  Future<void> scheduleDailyReminder({
    int hour = 9,
    int minute = 0,
    Locale? locale,
  }) async {}
  @override
  Future<void> scheduleStreakWarning(int streakDays, {Locale? locale}) async {
    scheduledStreaks.add(streakDays);
    warningArmed = true;
  }

  @override
  Future<void> cancelStreakWarning() async {
    cancelledStreaks++;
    warningArmed = false;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late List<GrammarRule> koreanRules;
  setUpAll(() async {
    await initTestLocalization();
    // Load the rule assets before individual widgets run in fake time.
    final container = ProviderContainer();
    try {
      koreanRules = await container.read(grammarRulesProvider('ko').future);
    } finally {
      container.dispose();
    }
  });

  late AppDatabase db;
  late _FakeProgressRepo progressRepo;
  String? navigatedTo;
  DiveArgs? dive;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // Skips the native speech_to_text initialization in the screen's initState.
    SttSimulator.mode = SttSimulator.correct;
  });
  tearDown(() => SttSimulator.mode = '');

  VariantProgress due(
    String variantId, [
    QuizDirection direction = QuizDirection.frToKo,
  ]) => VariantProgress(
    id: 'p-$variantId',
    userId: 'u',
    variantId: variantId,
    direction: direction,
    createdAt: _now,
    updatedAt: _now,
  );

  /// Seeds words, wires every provider seam, pumps QuizScreen in [mode].
  Future<void> pump(
    WidgetTester tester, {
    required QuizMode mode,
    required List<(String, String)> words,
    int? cardLimit,
    String? entry,
    _VoiceHarness? voice,
    PcmMicrophone? microphone,
    AudioDirector? director,
    bool grammar = false,
    List<DrillWord>? grammarWords,
    bool missingGrammarList = false,
    bool fromToday = false,
    StateProvider<AppUser?>? account,
    _FakeAuthRepo? authRepo,
    _FakeNotifService? reminders,
    _PendingImportRemote? importRemote,
    String? questionAudioPath,
    AudioPlayerService Function(Ref)? audioFactory,
    AudioDirector Function(AudioPlayerService)? directorFactory,
    bool useRealDirector = false,
    AudioSettingsNotifier? audioSettings,
    SttEngineModeNotifier? sttMode,
    VoiceTurnMachine Function()? machineFactory,
    ThemeMode themeMode = ThemeMode.light,
    AppException? loadFailure,
    Future<void>? pendingInitialLoad,
    ConceptDao Function(AppDatabase)? quizConceptDao,
    int initialTicks = 4,
    Map<String, String> seedIds = const {},
    QuizDirectionChoice direction = QuizDirectionChoice.frToKo,
    DateTime Function()? clock,
    List<DateTime> studyDays = const [],
    bool accounts = false,
    // Where the model installation stands when the quiz opens.
    SpeechModelStatus? modelStatus,
    // The saved answer about the online speech service (VOICE-19): null
    // makes a voice or hands-free quiz ask.
    String? onlineSpeech = 'granted',
  }) async {
    if (onlineSpeech != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('settings_online_speech_consent', onlineSpeech);
    }
    assert(
      direction != QuizDirectionChoice.both,
      'pump seeds one direction; both is not supported here',
    );
    final asked = direction == QuizDirectionChoice.koToFr
        ? QuizDirection.koToFr
        : QuizDirection.frToKo;
    navigatedTo = null;
    dive = null;
    final dueCards = <VariantProgress>[];
    final declared = DeclaredAnswers();
    await tester.runAsync(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      for (final day in studyDays) {
        await db
            .into(db.quizStudyDaysTable)
            .insert(
              QuizStudyDaysTableCompanion.insert(
                userId: 'u',
                studyDate: day.toIso8601String().split('T').first,
              ),
            );
      }
      final repo = VocabularyRepositoryImpl(
        db.vocabularyListDao,
        db.conceptDao,
        FakeRemote(),
        'u',
        db,
      );
      final list = (await repo.createList(name: 'Quiz')).valueOrNull!;
      for (final (fr, ko) in words) {
        final concept = (await repo.addConceptWithVariants(
          listId: list.id,
          wordA: fr,
          wordB: ko,
        )).valueOrNull!;
        if (seedIds[fr] case final seedId?) {
          await db.conceptDao.stampSeedId(concept.id, seedId);
        }
        final variants = await db.conceptDao.getVariantsByConcept(concept.id);
        final variant = variants.firstWhere(
          (v) => v.langCode == asked.questionLang,
        );
        dueCards.add(due(variant.id, asked));
        if (questionAudioPath != null) {
          await db.conceptDao.applyProvisionedAudio(
            variantId: variant.id,
            ownerId: 'u',
            word: variant.word,
            langCode: variant.langCode,
            path: questionAudioPath,
          );
        }
      }
    });
    // Asset reads need real async: warm the catalogue's Korean words here.
    await tester.runAsync(() => declared.allForms('ko'));
    progressRepo = _FakeProgressRepo(dueCards, loadFailure: loadFailure)
      ..pendingInitialLoad = pendingInitialLoad;
    if (importRemote != null) {
      progressRepo.importedDue = (listId, direction) async {
        final concepts = await db.conceptDao.getConceptsByList(listId);
        final cards = <VariantProgress>[];
        for (final concept in concepts) {
          final variants = await db.conceptDao.getVariantsByConcept(concept.id);
          cards.addAll(
            variants
                .where((variant) => variant.langCode == direction.questionLang)
                .map(
                  (variant) => due(variant.id).copyWith(direction: direction),
                ),
          );
        }
        return cards;
      };
    }
    final quiz = QuizScreen(
      args: QuizArgs(
        listId: grammar ? null : 'l',
        source: grammar ? QuizSource.grammar : QuizSource.list,
        ruleId: grammar ? 'particule-theme-eun-neun' : null,
        mode: mode,
        direction: direction,
        cardLimit: cardLimit ?? words.length,
      ),
    );
    await pumpScreen(
      tester,
      screen: fromToday
          ? const TodayScreen()
          : importRemote != null
          ? Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  key: const ValueKey('open-quiz'),
                  onPressed: () => context.push('/quiz'),
                  child: const Text('Open'),
                ),
              ),
            )
          : entry == null
          ? reminders == null
                ? quiz
                : Consumer(
                    builder: (context, ref, _) {
                      ref.watch(
                        authenticatedRemindersProvider(const Locale('fr')),
                      );
                      return quiz;
                    },
                  )
          : Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  key: ValueKey(entry),
                  onPressed: () => context.push(entry),
                  child: const Text('Entry'),
                ),
              ),
            ),
      overrides: [
        if (accounts) accountsEnabledProvider.overrideWithValue(true),
        appDatabaseProvider.overrideWithValue(db),
        declaredAnswersProvider.overrideWithValue(declared),
        if (quizConceptDao != null)
          conceptDaoProvider.overrideWithValue(quizConceptDao(db)),
        vocabularyRemoteProvider.overrideWithValue(
          importRemote ?? FakeRemote(),
        ),
        if (importRemote != null) isPremiumProvider.overrideWithValue(true),
        getDueCardsUseCaseProvider.overrideWithValue(
          GetDueCardsUseCase(progressRepo),
        ),
        progressRepositoryProvider.overrideWithValue(progressRepo),
        if (grammar) ...[
          grammarRulesProvider.overrideWith((_, _) => koreanRules),
          grammarQuizPreparationProvider.overrideWithValue(
            (_, _, _) async => (
              words:
                  grammarWords ??
                  const [
                    DrillWord(word: '학생', category: 'nom'),
                    DrillWord(word: '친구', category: 'nom'),
                    DrillWord(word: '학교', category: 'nom'),
                    DrillWord(word: '고양이', category: 'nom'),
                    DrillWord(word: '책', category: 'nom'),
                  ],
              prerequisites: (
                progress: {
                  if (!missingGrammarList)
                    'starter-greetings': const PrerequisiteProgress(
                      known: 5,
                      total: 5,
                    ),
                },
                names: const <String, String>{},
                listIds: {
                  if (!missingGrammarList) 'starter-greetings': 'greetings',
                },
                sources: const <String, String>{},
              ),
            ),
          ),
        ],
        if (audioFactory != null)
          audioPlayerServiceProvider.overrideWith(audioFactory)
        else
          audioPlayerServiceProvider.overrideWithValue(_NoopAudio()),
        if (audioSettings != null)
          audioSettingsProvider.overrideWith(() => audioSettings),
        if (voice != null) ...[
          sharedPcmCaptureProvider.overrideWithValue(
            microphone == null
                ? voice.capture
                : SharedPcmCapture(microphone: microphone),
          ),
          whisperSpeechProvider.overrideWithValue(voice.whisper),
          if (modelStatus != null)
            speechModelStatusProvider.overrideWith(
              () => _InitialModelStatus(modelStatus),
            ),
          elevenLabsSpeechProvider.overrideWithValue(voice.scribe),
        ],
        if (directorFactory != null)
          audioDirectorProvider.overrideWith(
            (ref) => directorFactory(ref.watch(audioPlayerServiceProvider)),
          )
        else if (!useRealDirector)
          audioDirectorProvider.overrideWithValue(
            director ?? voice?.director ?? _TestDirector(),
          ),
        if (fromToday) ...[
          myListsProvider.overrideWith((ref) => Stream.value([])),
          dueCountForPairProvider.overrideWith((ref, pair) => Stream.value(1)),
        ],
        if (sttMode != null) sttEngineModeProvider.overrideWith(() => sttMode),
        if (machineFactory != null)
          voiceTurnMachineFactoryProvider.overrideWithValue(machineFactory),
        if (account == null) ...signedInAs(null) else ...signedInFrom(account),
        authRepositoryProvider.overrideWithValue(authRepo ?? _FakeAuthRepo()),
        authStateProvider.overrideWith(_FakeAuthNotifier.new),
        notificationServiceProvider.overrideWithValue(
          reminders ?? _FakeNotifService(),
        ),
        if (clock != null) notificationClockProvider.overrideWithValue(clock),
      ],
      routes: [
        if (grammar && importRemote == null) ...[
          for (final path in ['/path', '/lists/greetings'])
            GoRoute(
              path: path,
              builder: (_, _) {
                navigatedTo = path;
                return const Scaffold();
              },
            ),
        ],
        if (importRemote != null) ...[
          ShellRoute(
            builder: (_, _, child) => ShellRouteVisibility(child: child),
            routes: [
              GoRoute(
                path: '/quiz',
                builder: (_, state) => state.extra == null
                    ? quiz
                    : QuizScreen(args: state.extra! as QuizArgs),
              ),
              GoRoute(
                path: '/lists/:id',
                builder: (_, state) =>
                    ListDetailScreen(listId: state.pathParameters['id']!),
              ),
            ],
          ),
          GoRoute(
            path: '/import',
            builder: (_, state) => ImportFromLinkScreen(
              token: state.uri.queryParameters['token']!,
            ),
          ),
        ],
        if (fromToday)
          GoRoute(
            path: '/quiz',
            builder: (_, state) => QuizScreen(args: state.extra! as QuizArgs),
          ),
        if (entry != null) ...[
          GoRoute(
            path: entry,
            builder: (context, _) => Scaffold(
              body: TextButton(
                key: const ValueKey('open-quiz'),
                onPressed: () => context.push('/quiz'),
                child: const Text('Open'),
              ),
            ),
          ),
          GoRoute(path: '/quiz', builder: (_, _) => quiz),
          GoRoute(
            path: '/dive',
            builder: (_, state) {
              dive = state.extra! as DiveArgs;
              return const Scaffold();
            },
          ),
        ],
        GoRoute(
          path: '/home',
          pageBuilder: (_, state) {
            navigatedTo = '/home';
            return const MaterialPage<void>(child: Scaffold(body: SizedBox()));
          },
        ),
      ],
      settle: false,
      themeMode: themeMode,
    );
    if (entry != null) {
      await tester.tap(find.byKey(ValueKey(entry)));
      await tick(tester, times: 2);
      await tester.tap(find.byKey(const ValueKey('open-quiz')));
    }
    if (importRemote != null) {
      await tester.tap(find.byKey(const ValueKey('open-quiz')));
    }
    if (fromToday) {
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.todayStart)));
    }
    await tick(tester, times: initialTicks); // loadCards + first frame
  }

  testWidgets(
    'an emptied pool offers retry and exit without a zero-score summary',
    (tester) async {
      await pump(tester, mode: QuizMode.flashcard, words: [], cardLimit: 3);
      expect(find.text('quiz.no_cards_available'.tr()), findsOneWidget);
      expect(find.byKey(const ValueKey(WidgetKeys.summary)), findsNothing);
      await tester.tap(find.text('common.retry'.tr()));
      await tick(tester, times: 4);
      expect(find.text('quiz.no_cards_available'.tr()), findsOneWidget);
      expect(find.byKey(const ValueKey(WidgetKeys.summary)), findsNothing);
      await tester.tap(find.text('common.back'.tr()));
      await tick(tester, times: 4);
      expect(navigatedTo, '/home');
      await unmountScreen(tester);
    },
  );

  testWidgets('flashcard: flip reveals the answer, grading advances to the '
      'summary, done goes home', (tester) async {
    await pump(
      tester,
      mode: QuizMode.flashcard,
      words: [('chat', '고양이'), ('chien', '개')],
    );

    // Card 1: question shown, answer hidden until flip.
    expect(find.text('chat'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.cartesCard)));
    await tick(tester, times: 4);
    expect(find.text('고양이'), findsOneWidget);

    // Swipe right grades "known" and peels the card away without a verdict
    // screen, revealing card 2 in the same physical stack position.
    await tester.fling(
      find.byKey(const ValueKey(WidgetKeys.cartesCard)),
      const Offset(300, 0),
      1000,
    );
    await tick(tester, times: 4);
    expect(find.text('chien'), findsOneWidget);
    expect(find.text('chat'), findsNothing);

    // Card 2 the same way → summary.
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.cartesCard)));
    await tick(tester, times: 4);
    await tester.fling(
      find.byKey(const ValueKey(WidgetKeys.cartesCard)),
      const Offset(300, 0),
      1000,
    );
    await tick(tester, times: 6);

    expect(progressRepo.saved, hasLength(2));
    expect(progressRepo.saved.map((progress) => progress.timesCorrect), [1, 1]);
    expect(
      progressRepo.saved.every((progress) => progress.nextReview != null),
      isTrue,
    );

    await tester.tap(find.byKey(const ValueKey(WidgetKeys.summaryDone)));
    await tick(tester, times: 2);
    expect(navigatedTo, '/home');
  });

  for (final listExists in [false, true]) {
    testWidgets(
      'blocked grammar opens the prerequisite route (list: $listExists)',
      (tester) async {
        await pump(
          tester,
          mode: QuizMode.flashcard,
          words: [],
          grammar: true,
          grammarWords: const [DrillWord(word: '학생', category: 'nom')],
          missingGrammarList: !listExists,
          cardLimit: 1,
        );
        expect(
          find.text('start_session.rule_not_enough_words'.tr()),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey(WidgetKeys.cartesCard)), findsNothing);
        expect(find.byKey(const ValueKey(WidgetKeys.summary)), findsNothing);
        await tester.tap(find.byType(FilledButton));
        await tick(tester, times: 4);
        expect(navigatedTo, listExists ? '/lists/greetings' : '/path');
        expect(progressRepo.saved, isEmpty);
        await unmountScreen(tester);
      },
    );
  }

  testWidgets('next grammar card enters centered after the previous exit', (
    tester,
  ) async {
    await pump(
      tester,
      mode: QuizMode.flashcard,
      words: [],
      grammar: true,
      cardLimit: 2,
    );
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.cartesCard)));
    await tick(tester, times: 4);
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.gradeKnew)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 460));
    await tester.pump();
    expect(find.byKey(const ValueKey(WidgetKeys.summary)), findsNothing);
    expect(
      tester.getCenter(find.byKey(const ValueKey(WidgetKeys.cartesCard))).dx,
      closeTo(tester.getCenter(find.byType(PondCardStack)).dx, 8),
    );
    expect(progressRepo.saved, isEmpty);
    await unmountScreen(tester);
  });

  testWidgets('flashcard grades are available as focusable buttons', (
    tester,
  ) async {
    await pump(
      tester,
      mode: QuizMode.flashcard,
      words: [('chat', '고양이'), ('chien', '개')],
    );
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.cartesCard)));
    await tick(tester, times: 4);
    expect(
      tester
          .widget<PondOutlineButton>(
            find.byKey(const ValueKey(WidgetKeys.gradeAgain)),
          )
          .onPressed,
      isNotNull,
    );
    expect(
      tester
          .widget<PondOutlineButton>(
            find.byKey(const ValueKey(WidgetKeys.gradeKnew)),
          )
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.gradeAgain)));
    await tick(tester, times: 4);
    expect(find.text('chien'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.cartesCard)));
    await tick(tester, times: 4);
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.gradeKnew)));
    await tick(tester, times: 6);
    expect(progressRepo.saved, hasLength(2));
    expect(progressRepo.saved.map((progress) => progress.timesCorrect), [0, 1]);
    expect(progressRepo.saved.map((progress) => progress.timesShown), [1, 1]);
    expect(
      progressRepo.saved.first.nextReview!.isBefore(
        progressRepo.saved.last.nextReview!,
      ),
      isTrue,
    );
    expect(find.text('chien'), findsNothing);
  });

  testWidgets(
    'landscape typing keeps input and validation reachable above keyboard',
    (tester) async {
      await pump(tester, mode: QuizMode.typing, words: [('chat', '고양이')]);
      tester.view.physicalSize = const Size(1704, 960);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pump();
      final input = find.byKey(const ValueKey(WidgetKeys.ecrireInput));
      final validate = find.byKey(const ValueKey(WidgetKeys.ecrireValidate));
      final editable = find.descendant(
        of: input,
        matching: find.byType(EditableText),
      );
      await tester.enterText(input, '고양이');
      final focus = tester.widget<EditableText>(editable).focusNode;
      tester.view.viewInsets = const FakeViewPadding(bottom: 540);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(tester.widget<EditableText>(editable).focusNode, same(focus));
      expect(focus.hasFocus, isTrue);
      expect(tester.widget<EditableText>(editable).controller.text, '고양이');
      final scroll = find.byKey(const ValueKey(WidgetKeys.quizPrompt));
      final scrollable = find
          .descendant(of: scroll, matching: find.byType(Scrollable))
          .first;
      expect(
        tester.state<ScrollableState>(scrollable).position.maxScrollExtent,
        greaterThan(0),
      );
      await tester.ensureVisible(validate);
      await tester.pump();
      expect(input.hitTestable(), findsOneWidget);
      expect(validate.hitTestable(), findsOneWidget);
      expect(tester.getRect(validate).bottom, lessThanOrEqualTo(140));
      await tester.tap(validate);
      tester.view.resetViewInsets();
      await tester.pump();
      expect(
        find.byKey(const ValueKey(WidgetKeys.feedbackCorrect)),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await unmountScreen(tester);
    },
  );

  for (final theme in [ThemeMode.light, ThemeMode.dark]) {
    for (final mode in [QuizMode.typing, QuizMode.voice]) {
      testWidgets('answer-language contrast in ${mode.name}/${theme.name}', (
        tester,
      ) async {
        useFallbackFontsForContrast();
        await pump(
          tester,
          mode: mode,
          words: [('chat', '고양이')],
          themeMode: theme,
        );
        final key = mode == QuizMode.typing
            ? 'quiz.write_in_lang'
            : 'quiz.say_in_lang';
        final cue = key.tr(namedArgs: {'lang': 'lang.ko'.tr()}).toUpperCase();
        expect(
          await renderedTextContrast(tester, find.text(cue)),
          greaterThanOrEqualTo(4.5),
        );
        await unmountScreen(tester);
      });
    }
  }

  for (final theme in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('flashcard review grade has readable ${theme.name} contrast', (
      tester,
    ) async {
      await pump(
        tester,
        mode: QuizMode.flashcard,
        words: [('chat', '고양이')],
        themeMode: theme,
      );
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.cartesCard)));
      await tick(tester, times: 4);

      for (final key in [WidgetKeys.gradeAgain, WidgetKeys.gradeKnew]) {
        final label = find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.descendant(
            of: find.byType(Text),
            matching: find.byType(RichText),
          ),
        );
        expect(
          await renderedTextContrast(tester, label),
          greaterThanOrEqualTo(4.5),
        );
      }
    });
  }

  testWidgets('typing: a correct answer shows the correct verdict and '
      'completes at 100%', (tester) async {
    await pump(tester, mode: QuizMode.typing, words: [('chat', '고양이')]);

    await tester.enterText(
      find.byKey(const ValueKey(WidgetKeys.ecrireInput)),
      '고양이',
    );
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.ecrireValidate)));
    await tick(tester, times: 4);

    expect(
      find.byKey(const ValueKey(WidgetKeys.feedbackCorrect)),
      findsOneWidget,
    );
    await tapIfPresent(tester, WidgetKeys.feedbackContinue);
    await tick(tester, times: 4);

    expect(progressRepo.saved.single.timesCorrect, 1);
  });

  testWidgets('typing: a wrong answer shows the wrong verdict', (tester) async {
    await pump(tester, mode: QuizMode.typing, words: [('chat', '고양이')]);

    await tester.enterText(
      find.byKey(const ValueKey(WidgetKeys.ecrireInput)),
      'nope',
    );
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.ecrireValidate)));
    await tick(tester, times: 4);

    expect(
      find.byKey(const ValueKey(WidgetKeys.feedbackWrong)),
      findsOneWidget,
    );
    expect(find.text('고양이'), findsWidgets); // the correct answer is revealed
  });

  testWidgets('typing: a declared variant of a starter word is accepted', (
    tester,
  ) async {
    // Starter word "oui" → 네 declares 예 (V1-09).
    await pump(
      tester,
      mode: QuizMode.typing,
      words: [('oui', '네')],
      seedIds: {'oui': 'oui'},
    );
    await tester.enterText(
      find.byKey(const ValueKey(WidgetKeys.ecrireInput)),
      '예',
    );
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.ecrireValidate)));
    await tick(tester, times: 4);
    expect(
      find.byKey(const ValueKey(WidgetKeys.feedbackCorrect)),
      findsOneWidget,
    );
  });

  testWidgets('typing: a wrong answer never reveals a declared variant', (
    tester,
  ) async {
    await pump(
      tester,
      mode: QuizMode.typing,
      words: [('oui', '네')],
      seedIds: {'oui': 'oui'},
    );
    await tester.enterText(
      find.byKey(const ValueKey(WidgetKeys.ecrireInput)),
      'nope',
    );
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.ecrireValidate)));
    await tick(tester, times: 4);
    expect(
      find.byKey(const ValueKey(WidgetKeys.feedbackWrong)),
      findsOneWidget,
    );
    expect(find.text('네'), findsWidgets);
    expect(find.textContaining('예'), findsNothing);
  });

  testWidgets('typing submits and continues to the next card by keyboard', (
    tester,
  ) async {
    await pump(
      tester,
      mode: QuizMode.typing,
      words: [('chat', '고양이'), ('chien', '개')],
    );
    await tester.enterText(
      find.byKey(const ValueKey(WidgetKeys.ecrireInput)),
      '고양이',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tick(tester, times: 4);
    expect(
      find.byKey(const ValueKey(WidgetKeys.feedbackCorrect)),
      findsOneWidget,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tick(tester, times: 4);
    expect(
      find.byKey(const ValueKey(WidgetKeys.feedbackCorrect)),
      findsNothing,
    );
    expect(find.text('chien'), findsOneWidget);
    expect(find.byKey(const ValueKey(WidgetKeys.ecrireInput)), findsOneWidget);
    expect(progressRepo.saved.single.timesCorrect, 1);
  });

  testWidgets(
    'vocabulary verdict shows the interval returned by the saved rating',
    (tester) async {
      await pump(tester, mode: QuizMode.typing, words: [('chat', '고양이')]);
      final commit = progressRepo.pendingCommit = Completer<void>();
      progressRepo.committedDays = 37;

      await tester.enterText(
        find.byKey(const ValueKey(WidgetKeys.ecrireInput)),
        '고양이',
      );
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.ecrireValidate)));
      await tester.pump();
      final interval = find.descendant(
        of: find.byKey(const ValueKey(WidgetKeys.feedbackCorrect)),
        matching: find.text(
          'quiz.next_review_in_days'.tr(namedArgs: {'days': '37'}),
        ),
      );
      expect(
        find.byKey(const ValueKey(WidgetKeys.feedbackCorrect)),
        findsOneWidget,
      );
      expect(interval, findsNothing);

      commit.complete();
      await tester.pump();
      expect(interval, findsOneWidget);
      expect(progressRepo.saved.single.scheduledDays, 37);
    },
  );

  for (final mode in [QuizMode.typing, QuizMode.voice]) {
    testWidgets('grammar ${mode.name} feedback has no next-review interval', (
      tester,
    ) async {
      await pump(tester, mode: mode, words: [], grammar: true, cardLimit: 1);
      if (mode == QuizMode.typing) {
        await tester.enterText(
          find.byKey(const ValueKey(WidgetKeys.ecrireInput)),
          '틀림',
        );
        await tester.tap(find.byKey(const ValueKey(WidgetKeys.ecrireValidate)));
      } else {
        await tester.tap(find.byKey(const ValueKey(WidgetKeys.micButton)));
        await tester.pump(const Duration(milliseconds: 800));
      }
      await tester.pump();
      if (mode == QuizMode.typing) {
        expect(
          find.byKey(const ValueKey(WidgetKeys.feedbackWrong)),
          findsOneWidget,
        );
        expect(
          tester.widget<TypingStudy>(find.byType(TypingStudy)).nextReview,
          isNull,
        );
      } else {
        expect(
          tester.widget<StudyVerdict>(find.byType(StudyVerdict)).nextReview,
          isNull,
        );
      }
      expect(progressRepo.saved, isEmpty);
      await unmountScreen(tester);
      // Voice schedules a feedback delay before the next card.
      await tick(tester, times: 5);
    });
  }

  for (final escape in [WidgetKeys.voiceKeyboard, WidgetKeys.voiceReveal]) {
    testWidgets('voice $escape closes PCM and drops a delayed result', (
      tester,
    ) async {
      final voice = _VoiceHarness();
      final recognizing = voice.whisper.pendingDecode = Completer<String?>();
      await pump(
        tester,
        mode: QuizMode.voice,
        words: [('chat', '고양이')],
        voice: voice,
      );
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.micButton)));
      await tester.pump();
      final capture = voice.capture.session!;
      capture.answer();
      await tester.pump();
      expect(voice.whisper.decodes, 1);

      await tester.tap(find.byKey(ValueKey(escape)));
      await tester.pump();
      expect(capture.closed, isTrue);
      recognizing.complete('고양이');
      capture.answer(); // a queued segment after capture closed is stale too
      await tester.pump();
      expect(voice.whisper.decodes, 1);
      expect(
        find.byKey(const ValueKey(WidgetKeys.feedbackCorrect)),
        findsNothing,
      );

      if (escape == WidgetKeys.voiceKeyboard) {
        final input = find.byType(TextField);
        expect(input, findsOneWidget);
        expect(progressRepo.saved, isEmpty);
        await tester.enterText(input, '고양이');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
        expect(
          find.byKey(const ValueKey(WidgetKeys.feedbackCorrect)),
          findsOneWidget,
        );
        expect(progressRepo.saved.single.timesCorrect, 1);
      } else {
        expect(
          find.byKey(const ValueKey(WidgetKeys.feedbackWrong)),
          findsOneWidget,
        );
        expect(progressRepo.saved.single.timesCorrect, 0);
        expect(progressRepo.saved.single.timesShown, 1);
      }
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 3));
    });
  }

  for (final action in [WidgetKeys.voiceReveal, WidgetKeys.voiceKeyboard]) {
    for (final rejected in [false, true]) {
      testWidgets(
        'voice $action waits for system release (refused: $rejected)',
        (tester) async {
          var refuseStop = rejected;
          final nativeRelease = Completer<void>();
          final audio = _BlockingPromptAudio();
          final voice = _VoiceHarness(
            promptAudio: audio,
            acceptSystemStop: () => !refuseStop,
            systemRelease: nativeRelease.future,
          );
          SharedPreferences.setMockInitialValues({
            'settings_stt_engine_mode': 'system',
          });
          await pump(
            tester,
            mode: QuizMode.voice,
            words: [('chat', '고양이')],
            voice: voice,
          );
          final (word, language, played) = audio.utterances.single;
          expect((word, language), ('chat', 'fr'));
          played.complete();
          audio.utterances.clear();
          await tester.tap(find.byKey(const ValueKey(WidgetKeys.micButton)));
          await tick(tester);
          expect(voice.systemListens, 1);

          final button = find.byKey(ValueKey(action));
          final wrong = find.byKey(const ValueKey(WidgetKeys.feedbackWrong));
          final input = find.byKey(const ValueKey(WidgetKeys.voiceInput));
          await tester.tap(button);
          await tester.pump();
          expect(voice.systemStops, 1);
          await voice.systemEvent(
            'released',
            const {},
            session: voice.systemSession! - 1,
          );
          await tester.pump(const Duration(seconds: 3));
          expect(button, findsOneWidget);
          expect(wrong, findsNothing);
          expect(input, findsNothing);
          expect(progressRepo.saved, isEmpty);
          expect(voice.director.incorrectCues, 0);
          expect(audio.utterances, isEmpty);
          expect(find.text('quiz.mic_release_failed'.tr()), findsOneWidget);
          // The refusal appears immediately, so its snackbar can still cover
          // the escape pills when we reach this assertion.
          await tick(tester, times: 24);

          refuseStop = false;
          await tester.tap(button);
          await tester.pump();
          expect(voice.systemStops, rejected ? 2 : 1);
          expect(progressRepo.saved, isEmpty);
          expect(audio.utterances, isEmpty);

          nativeRelease.complete();
          await tester.pump();
          if (action == WidgetKeys.voiceReveal) {
            expect(wrong, findsOneWidget);
            expect(progressRepo.saved.single.timesShown, 1);
            expect(progressRepo.saved.single.timesCorrect, 0);
            expect(voice.director.incorrectCues, 1);
            final (word, language, played) = audio.utterances.single;
            expect((word, language), ('고양이', 'ko'));
            played.complete();
          } else {
            expect(input, findsOneWidget);
            expect(progressRepo.saved, isEmpty);
            await tester.enterText(input, '고양이');
            await tester.testTextInput.receiveAction(TextInputAction.done);
            await tester.pump();
            expect(progressRepo.saved.single.timesCorrect, 1);
          }
          await unmountScreen(tester);
          await tester.pump(const Duration(seconds: 8));
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  for (final action in [WidgetKeys.voiceReveal, WidgetKeys.voiceKeyboard]) {
    testWidgets('voice $action works via Tab and Enter', (tester) async {
      final voice = _VoiceHarness();
      await pump(
        tester,
        mode: QuizMode.voice,
        words: [('chat', '고양이')],
        voice: voice,
      );
      final button = find.byKey(ValueKey(action));
      final label = find.descendant(of: button, matching: find.byType(Text));
      bool hasFocus() =>
          Focus.maybeOf(tester.element(label))?.hasPrimaryFocus ?? false;
      for (var press = 0; press < 8 && !hasFocus(); press++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      expect(hasFocus(), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();

      if (action == WidgetKeys.voiceReveal) {
        expect(
          find.byKey(const ValueKey(WidgetKeys.feedbackWrong)),
          findsOneWidget,
        );
      } else {
        tester.view.physicalSize = const Size(1704, 960);
        tester.view.viewInsets = const FakeViewPadding(bottom: 540);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pump();
        final input = find.byKey(const ValueKey(WidgetKeys.voiceInput));
        final validate = find.byKey(const ValueKey(WidgetKeys.voiceValidate));
        await tester.ensureVisible(validate);
        await tester.pump();
        expect(input.hitTestable(), findsOneWidget);
        expect(validate.hitTestable(), findsOneWidget);
        expect(tester.getRect(validate).bottom, lessThanOrEqualTo(140));
        await tester.enterText(input, '고양이');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        tester.view.resetViewInsets();
        await tester.pump();
        expect(
          find.byKey(const ValueKey(WidgetKeys.feedbackCorrect)),
          findsOneWidget,
        );
      }
      expect(voice.capture.opens, 0);
      expect(tester.takeException(), isNull);
      await unmountScreen(tester);
    });
  }

  testWidgets('a new quiz prompt waits for the covered quiz microphone', (
    tester,
  ) async {
    final released = Completer<void>();
    final voice = _VoiceHarness(systemRelease: released.future);
    final audio = _BlockingPromptAudio();
    SharedPreferences.setMockInitialValues({
      'settings_stt_engine_mode': 'system',
    });
    await pump(
      tester,
      mode: QuizMode.voice,
      words: [('chat', '고양이')],
      voice: voice,
      audioFactory: (_) => audio,
      useRealDirector: true,
      importRemote: _PendingImportRemote(),
    );
    audio.utterances.single.$3.complete();
    audio.utterances.clear();
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.micButton)));
    await tick(tester, times: 4);
    expect(voice.systemListens, 1);
    final quiz = tester.element(find.byType(QuizScreen));
    final director = ProviderScope.containerOf(
      quiz,
    ).read(audioDirectorProvider);
    await director.speak('chat', 'fr');
    expect(voice.systemStops, 0);
    expect(audio.utterances, isEmpty);
    final router = GoRouter.of(quiz);
    unawaited(
      router.push(
        '/quiz',
        extra: const QuizArgs(
          listId: 'l',
          mode: QuizMode.flashcard,
          direction: QuizDirectionChoice.frToKo,
          cardLimit: 1,
        ),
      ),
    );
    await tick(tester, times: 4);
    expect(voice.systemStops, 1);
    expect(audio.utterances, isEmpty);

    released.complete();
    await tester.pump();
    expect(audio.utterances.single.$1, 'chat');
    audio.utterances.single.$3.complete();
    await unmountScreen(tester);
    await tester.pump(const Duration(seconds: 8));
    expect(tester.takeException(), isNull);
  });

  testWidgets('flashcard playback creates neither microphone controller', (
    tester,
  ) async {
    final audio = _BlockingPromptAudio();
    await pump(
      tester,
      mode: QuizMode.flashcard,
      words: [('chat', '고양이')],
      useRealDirector: true,
      audioFactory: (_) => audio,
    );
    expect(audio.utterances.single.$1, 'chat');
    final providers = ProviderScope.containerOf(
      tester.element(find.byType(QuizScreen)),
    );
    expect(providers.exists(sharedPcmCaptureProvider), isFalse);
    expect(providers.exists(systemSpeechRecognitionProvider), isFalse);
    audio.utterances.single.$3.complete();
    await unmountScreen(tester);
    await tester.pump();
  });

  for (final terminal in [
    'error_3',
    'error_no_match',
    'ios1110',
    'ios1101',
    'done',
  ]) {
    testWidgets('system voice distinguishes terminal $terminal after release', (
      tester,
    ) async {
      final release = Completer<void>();
      final voice = _VoiceHarness(
        systemRelease: release.future,
        localSystemSupport: (_) => true,
      );
      SharedPreferences.setMockInitialValues({
        'settings_stt_engine_mode': 'system',
      });
      await pump(
        tester,
        mode: QuizMode.voice,
        words: [('chat', '고양이')],
        voice: voice,
      );
      final mic = find.byKey(const ValueKey(WidgetKeys.micButton));
      await tester.tap(mic);
      await tick(tester, times: 2);
      expect(voice.systemListens, 1);
      if (terminal == 'done') {
        await voice.systemFinalResult('개');
        await voice.systemEvent('status', {'status': 'done'});
      } else {
        if (terminal == 'error_3') {
          await voice.systemEvent('result', {
            'isFinal': false,
            'alternates': [
              {'words': '개', 'confidence': .6},
            ],
          });
          await tester.pump();
          expect(find.text('개'), findsOneWidget);
        }
        await voice.systemEvent('error', {
          'message': terminal.startsWith('ios')
              ? 'error_recognition'
              : terminal,
          if (terminal.startsWith('ios'))
            'iosErrorCode': int.parse(terminal.substring(3)),
        });
      }
      await tester.pump();
      expect(voice.systemStops, 1);
      expect(progressRepo.saved, isEmpty);
      expect(voice.director.incorrectCues, 0);
      release.complete();
      await tester.pump();
      if (terminal == 'done') {
        expect(
          find.byKey(const ValueKey(WidgetKeys.feedbackWrong)),
          findsOneWidget,
        );
        expect(progressRepo.saved.single.timesCorrect, 0);
      } else {
        final key = terminal == 'error_3' || terminal == 'ios1101'
            ? 'quiz.voice_capture_interrupted'
            : 'quiz.stt_not_recognised';
        expect(find.text(key.tr()), findsOneWidget);
        expect(progressRepo.saved, isEmpty);
        expect(voice.director.incorrectCues, 0);
        await tester.tap(mic);
        await tick(tester, times: 2);
        expect(voice.systemListens, 2);
      }
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
      expect(tester.takeException(), isNull);
    });
  }

  for (final online in [false, true]) {
    testWidgets(
      'voice Course preflights the answer locale (online: $online)',
      (tester) async {
        final voice = _VoiceHarness(
          checkConnectivity: () => [online ? 'wifi' : 'none'],
          localSystemSupport: (locale) => locale == 'fr-FR',
        );
        voice.whisper.ready = false;
        voice.scribe.transcript = '고양이';
        // The cloud lane (ElevenLabs Scribe) exists only with accounts (V2).
        await pump(
          tester,
          mode: QuizMode.voice,
          words: [('chat', '고양이')],
          voice: voice,
          accounts: true,
        );
        await tester.tap(find.byKey(const ValueKey(WidgetKeys.micButton)));
        await tick(tester, times: 2);
        expect(voice.systemProbes, ['ko-KR']);
        expect(voice.systemListens, 0);
        expect(voice.capture.opens, online ? 1 : 0);
        expect(progressRepo.saved, isEmpty);
        if (online) {
          voice.capture.session!.answer();
          await tester.pump();
          expect(voice.scribe.languages, ['ko']);
          expect(progressRepo.saved.single.timesCorrect, 1);
        } else {
          expect(voice.scribe.languages, isEmpty);
        }
        await unmountScreen(tester);
        await tester.pump(const Duration(seconds: 8));
      },
      variant: TargetPlatformVariant({TargetPlatform.iOS}),
    );
  }

  testWidgets(
    'V1 voice Course never sends an answer to the cloud recognizer (V1-05)',
    (tester) async {
      final voice = _VoiceHarness(
        checkConnectivity: () => ['wifi'],
        localSystemSupport: (locale) => locale == 'fr-FR',
      );
      voice.whisper.ready = false;
      voice.scribe.transcript = '고양이';
      await pump(
        tester,
        mode: QuizMode.voice,
        words: [('chat', '고양이')],
        voice: voice,
      );
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.micButton)));
      await tick(tester, times: 2);
      // Online, with no local lane for Korean: V1 still opens no capture
      // for the cloud and grades nothing.
      expect(voice.capture.opens, 0);
      expect(voice.scribe.languages, isEmpty);
      expect(progressRepo.saved, isEmpty);
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    },
    variant: TargetPlatformVariant({TargetPlatform.iOS}),
  );

  for (final (online, failure) in [
    (true, 'decline'),
    (true, 'language'),
    (true, 'setup'),
    (false, 'setup'),
  ]) {
    testWidgets(
      'voice Course can change lane after startup fails ($failure, online: $online)',
      (tester) async {
        final release = Completer<void>();
        final voice = _VoiceHarness(
          checkConnectivity: () => [online ? 'wifi' : 'none'],
          localSystemSupport: (_) => true,
          startSystem: () => switch (failure) {
            'decline' => false,
            'language' => true,
            _ => throw PlatformException(code: 'audioSetupFailed'),
          },
          systemRelease: release.future,
        );
        voice.whisper.ready = false;
        voice.scribe.transcript = '고양이';
        // The cloud lane (ElevenLabs Scribe) exists only with accounts (V2).
        await pump(
          tester,
          mode: QuizMode.voice,
          words: [('chat', '고양이')],
          voice: voice,
          accounts: true,
        );
        await tester.tap(find.byKey(const ValueKey(WidgetKeys.micButton)));
        await tick(tester, times: 2);
        expect(voice.systemListens, 1);
        if (failure == 'language') {
          await voice.systemEvent('error', {'message': 'error_12'});
          await tester.pump();
        }
        expect(voice.systemStops, failure == 'decline' ? 0 : 1);
        expect(voice.capture.opens, failure == 'decline' ? 1 : 0);
        expect(progressRepo.saved, isEmpty);
        release.complete();
        await tick(tester, times: 2);
        expect(voice.systemListens, 1);
        expect(voice.capture.opens, online ? 1 : 0);
        if (online) {
          voice.capture.session!.answer();
          await tester.pump();
          expect(voice.scribe.languages, ['ko']);
          expect(progressRepo.saved.single.timesCorrect, 1);
        } else {
          expect(voice.scribe.languages, isEmpty);
          expect(find.text('quiz.voice_prepare_failed'.tr()), findsOneWidget);
          expect(progressRepo.saved, isEmpty);
        }
        await unmountScreen(tester);
        await tester.pump(const Duration(seconds: 8));
      },
      variant: TargetPlatformVariant({
        failure == 'language' ? TargetPlatform.android : TargetPlatform.iOS,
      }),
    );
  }

  testWidgets('voice microphone has a localized name and opens with Enter', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final voice = _VoiceHarness();
    await pump(
      tester,
      mode: QuizMode.voice,
      words: [('chat', '고양이')],
      voice: voice,
    );
    final mic = find.byKey(const ValueKey(WidgetKeys.micButton));
    final icon = find.descendant(
      of: mic,
      matching: find.byIcon(Icons.mic_none),
    );
    expect(
      tester.getSemantics(icon),
      matchesSemantics(
        tooltip: 'quiz.voice_start_microphone'.tr(),
        isButton: true,
        isFocusable: true,
        hasEnabledState: true,
        isEnabled: true,
        hasFocusAction: true,
        hasTapAction: true,
      ),
    );
    semantics.dispose();
    bool focused() =>
        Focus.maybeOf(tester.element(icon))?.hasPrimaryFocus ?? false;
    for (var attempt = 0; attempt < 8 && !focused(); attempt++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(focused(), isTrue);
    expect(voice.capture.opens, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(voice.capture.opens, 1);
    await unmountScreen(tester);
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets(
    'compact voice scrolls status, transcript and both alternatives',
    (tester) async {
      final voice = _VoiceHarness();
      final mode = _DelayedSttMode()..preference.complete(SttEngineMode.system);
      await pump(
        tester,
        mode: QuizMode.voice,
        words: [('chat', '고양이')],
        voice: voice,
        sttMode: mode,
      );
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.micButton)));
      await tick(tester);
      expect(voice.systemListens, 1);
      tester.view.physicalSize = const Size(1704, 960);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final transcript = List.filled(
        18,
        'Un exemple de transcription',
      ).join(' ');
      await voice.systemEvent('result', {
        'isFinal': false,
        'alternates': [
          {'words': transcript, 'confidence': .95},
        ],
      });
      await tester.pump();
      await tester.pump();
      final surface = find.byKey(const ValueKey(WidgetKeys.quizPrompt));
      final scrollable = find.descendant(
        of: surface,
        matching: find.byType(Scrollable),
      );
      final scrollPosition = tester.state<ScrollableState>(scrollable).position;
      expect(scrollPosition.maxScrollExtent, greaterThan(0));
      expect(find.byType(SttStatusStrip), findsOneWidget);
      expect(find.text(transcript), findsOneWidget);
      expect(find.text('v3.scroll_hint'.tr()), findsOneWidget);
      for (final key in [WidgetKeys.voiceReveal, WidgetKeys.voiceKeyboard]) {
        final alternative = find.byKey(ValueKey(key));
        await tester.ensureVisible(alternative);
        await tester.pump();
        expect(alternative.hitTestable(), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    },
  );

  for (final mode in [QuizMode.typing, QuizMode.handsFree]) {
    testWidgets(
      'long ${mode.name} prompt scrolls on 320×568 at 2× text scale',
      (tester) async {
        final voice = mode == QuizMode.handsFree ? _VoiceHarness() : null;
        final prompt = List.filled(
          14,
          'Une consigne longue avec plusieurs formes',
        ).join(' ');
        await pump(tester, mode: mode, words: [(prompt, '답')], voice: voice);
        tester.view.physicalSize = const Size(960, 1704);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        if (mode == QuizMode.typing) {
          await tester.tap(find.byKey(const ValueKey(WidgetKeys.ecrireInput)));
          tester.view.viewInsets = const FakeViewPadding(bottom: 780);
        }
        await tester.pump();

        final scroll = find.byKey(const ValueKey(WidgetKeys.quizPrompt));
        // The first one: the field on the same sheet scrolls by itself too.
        final scrollable = find
            .descendant(of: scroll, matching: find.byType(Scrollable))
            .first;
        final position = tester.state<ScrollableState>(scrollable).position;
        expect(position.maxScrollExtent, greaterThan(0));
        expect(
          find.ancestor(of: scrollable, matching: find.byType(Scrollbar)),
          findsOneWidget,
        );
        await tester.drag(scrollable, const Offset(0, -80));
        await tester.pump();
        expect(position.pixels, greaterThan(0));
        final keys = mode == QuizMode.handsFree
            ? [WidgetKeys.hfRepeat, WidgetKeys.hfPause, WidgetKeys.hfSkip]
            : [WidgetKeys.ecrireInput, WidgetKeys.ecrireValidate];
        for (final key in keys) {
          final control = find.byKey(ValueKey(key));
          await tester.ensureVisible(control);
          await tester.pump();
          expect(control.hitTestable(), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
        await unmountScreen(tester);
        await tester.pump(const Duration(seconds: 3));
      },
    );
  }

  for (final theme in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets(
      'hands-free cues and summary score are readable in ${theme.name}',
      (tester) async {
        // French interface: the score reads "100 %".
        final previousLocale = Intl.defaultLocale;
        Intl.defaultLocale = 'fr';
        addTearDown(() => Intl.defaultLocale = previousLocale);
        final voice = _VoiceHarness();
        await pump(
          tester,
          mode: QuizMode.handsFree,
          words: [('chat', '고양이')],
          voice: voice,
          themeMode: theme,
        );
        final accent =
            (theme == ThemeMode.light ? PondPalette.light : PondPalette.dark)
                .label;
        final cue = find.byKey(const ValueKey(WidgetKeys.hfCue));
        final countdown = tester.widget<Text>(
          find.byKey(const ValueKey('hf_countdown')),
        );
        expect(countdown.style!.color, accent);
        expect(tester.widget<Text>(cue).style!.color, accent);
        await tick(tester, times: 8);
        expect(tester.widget<Text>(cue).style!.color, accent);
        expect(
          await renderedTextContrast(tester, cue),
          greaterThanOrEqualTo(4.5),
        );
        voice.capture.session!.answer();
        await tick(tester, times: 6);
        expect(
          await renderedTextContrast(tester, find.text('100\u00a0%')),
          greaterThanOrEqualTo(4.5),
        );
        await unmountScreen(tester);
        await tester.pump(const Duration(seconds: 3));
      },
    );
  }

  testWidgets('compact summary announces scroll and exposes both actions', (
    tester,
  ) async {
    await pump(tester, mode: QuizMode.flashcard, words: [('chat', '고양이')]);
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.cartesCard)));
    await tick(tester, times: 2);
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.gradeAgain)));
    await tick(tester, times: 4);
    tester.view.physicalSize = const Size(1704, 960);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tick(tester, times: 4);
    final summary = find.byKey(const ValueKey(WidgetKeys.summary));
    expect(summary, findsOneWidget);
    final cue = find.descendant(
      of: summary,
      matching: find.text('v3.scroll_hint'.tr()),
    );
    expect(cue, findsOneWidget);
    final opacity = find
        .ancestor(of: cue, matching: find.byType(AnimatedOpacity))
        .first;
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 1);
    for (final key in [WidgetKeys.summaryRestart, WidgetKeys.summaryDone]) {
      final action = find.byKey(ValueKey(key));
      await tester.ensureVisible(action);
      await tick(tester);
      expect(action.hitTestable(), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
    await unmountScreen(tester);
  });

  testWidgets('summary actions can restart and return to setup by keyboard', (
    tester,
  ) async {
    await pump(
      tester,
      mode: QuizMode.flashcard,
      words: [('chat', '고양이')],
      entry: '/start-session',
    );
    Future<void> finish() async {
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.cartesCard)));
      await tick(tester, times: 2);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.gradeKnew)));
      await tick(tester, times: 4);
      expect(find.byKey(const ValueKey(WidgetKeys.summary)), findsOneWidget);
    }

    // The way back comes first, then "Restart".
    await finish();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tick(tester, times: 4);
    expect(find.byKey(const ValueKey(WidgetKeys.cartesCard)), findsOneWidget);

    await finish();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tick(tester, times: 4);
    expect(find.byKey(const ValueKey('open-quiz')), findsOneWidget);
    expect(find.byType(QuizScreen), findsNothing);
    expect(navigatedTo, isNull);
  });

  for (final locale in ['fr', 'en', 'ko']) {
    testWidgets(
      'a failed card read is localized and returns by keyboard ($locale)',
      (tester) async {
        final raw = (await tester.runAsync(
          () => rootBundle.loadString('assets/translations/$locale.json'),
        ))!;
        final strings = jsonDecode(raw) as Map<String, dynamic>;
        final translations = Translations(strings);
        Localization.load(
          Locale(locale),
          translations: translations,
          fallbackTranslations: translations,
        );
        addTearDown(initTestLocalization);
        const details = 'SQLite SELECT variant_progress: missing table';
        await pump(
          tester,
          mode: QuizMode.flashcard,
          words: [('chat', '고양이')],
          entry: '/start-session',
          loadFailure: const StorageException(details),
        );

        expect(
          find.text(strings['quiz.load_failed'] as String),
          findsOneWidget,
        );
        expect(find.textContaining(details), findsNothing);
        expect(find.textContaining('Failed to load cards'), findsNothing);
        expect(
          find.widgetWithText(FilledButton, strings['common.back'] as String),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('open-quiz')), findsNothing);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tick(tester, times: 4);
        expect(find.byKey(const ValueKey('open-quiz')), findsOneWidget);
        expect(find.byType(QuizScreen), findsNothing);
        expect(navigatedTo, isNull);
        await unmountScreen(tester);
      },
    );
  }

  testWidgets('an exception enriching selected cards returns to the setup '
      'by keyboard', (tester) async {
    late _FailingAnswerVariantDao dao;
    await pump(
      tester,
      mode: QuizMode.flashcard,
      words: [('chat', '고양이')],
      entry: '/start-session',
      quizConceptDao: (db) => dao = _FailingAnswerVariantDao(db),
    );

    expect(progressRepo.due, isNotEmpty);
    expect(dao.languagesRead, ['fr', 'ko']);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('quiz.load_failed'.tr()), findsOneWidget);
    expect(
      find.textContaining('SQLite answer-variant query failed'),
      findsNothing,
    );
    expect(
      find.widgetWithText(FilledButton, 'common.back'.tr()),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('open-quiz')), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tick(tester, times: 4);
    expect(find.byKey(const ValueKey('open-quiz')), findsOneWidget);
    expect(find.byType(QuizScreen), findsNothing);
    expect(navigatedTo, isNull);
    await unmountScreen(tester);
  });

  testWidgets('a vocabulary session keeps its mode for Today, a grammar one '
      'does not', (tester) async {
    Future<String?> kept() async =>
        (await SharedPreferences.getInstance()).getString('session_choices');
    await pump(tester, mode: QuizMode.typing, words: [], grammar: true);
    expect(await kept(), isNull);
    await unmountScreen(tester);
    await pump(tester, mode: QuizMode.typing, words: [('chat', '고양이')]);
    expect(SessionChoices.decode((await kept())!).mode, QuizMode.typing);
    await unmountScreen(tester);
  });

  testWidgets('an empty session returns to the screen that opened it', (
    tester,
  ) async {
    await pump(
      tester,
      mode: QuizMode.flashcard,
      words: [],
      entry: '/start-session',
    );
    expect(find.text('quiz.no_cards_available'.tr()), findsOneWidget);
    expect(find.byKey(const ValueKey(WidgetKeys.summary)), findsNothing);
    await tester.tap(find.text('common.back'.tr()));
    await tick(tester, times: 3);
    expect(find.byKey(const ValueKey('open-quiz')), findsOneWidget);
    expect(find.byType(QuizScreen), findsNothing);
    expect(navigatedTo, isNull);
  });

  testWidgets('a long flashcard scrolls at 320×568 and 2× text scale', (
    tester,
  ) async {
    final question = List.filled(
      6,
      'Une expression particulièrement longue',
    ).join(' ');
    final answer = List.filled(8, '아주 긴 표현을 공부합니다').join(' ');
    await pump(tester, mode: QuizMode.flashcard, words: [(question, answer)]);
    tester.view.physicalSize = const Size(960, 1704);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tick(tester);
    expect(tester.takeException(), isNull);

    final card = find.byKey(const ValueKey(WidgetKeys.cartesCard));
    final scrollable = find.descendant(
      of: card,
      matching: find.byType(Scrollable),
    );
    expect(
      tester.state<ScrollableState>(scrollable).position.maxScrollExtent,
      greaterThan(0),
    );
    expect(tester.takeException(), isNull);
    await tester.tap(card);
    await tick(tester, times: 3);
    expect(find.text(answer), findsOneWidget);
    expect(
      tester.state<ScrollableState>(scrollable).position.maxScrollExtent,
      greaterThan(0),
    );

    await tester.drag(scrollable, const Offset(0, -110));
    await tick(tester);
    expect(
      tester.state<ScrollableState>(scrollable).position.pixels,
      greaterThan(0),
    );
    expect(
      find.byKey(const ValueKey(WidgetKeys.gradeAgain)).hitTestable(),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.gradeKnew)));
    await tick(tester, times: 4);
    expect(find.byKey(const ValueKey(WidgetKeys.summary)), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final entry in ['/start-session', '/lists/l']) {
    testWidgets('close stops audio before returning to $entry', (tester) async {
      final director = _TestDirector()..pendingStop = Completer<void>();
      await pump(
        tester,
        mode: QuizMode.flashcard,
        entry: entry,
        words: [('chat', '고양이')],
        director: director,
      );
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tick(tester);
      expect(director.stops, 1);
      expect(find.byType(QuizScreen), findsOneWidget);

      director.pendingStop!.complete();
      await tick(tester, times: 3);
      expect(find.byKey(const ValueKey('open-quiz')), findsOneWidget);
      expect(navigatedTo, isNull);
    });
  }

  for (final hangs in [false, true]) {
    testWidgets('system back handles PCM cleanup failure (hangs: $hangs)', (
      tester,
    ) async {
      final voice = _VoiceHarness();
      await pump(
        tester,
        mode: QuizMode.handsFree,
        entry: '/start-session',
        words: [('chat', '고양이')],
        voice: voice,
      );
      await tick(tester, times: 8);
      final capture = voice.capture.session!;
      final closing = Completer<void>();
      if (hangs) {
        capture.pendingClose = closing.future;
      } else {
        capture.closeError = StateError('recorder still active');
      }
      final providers = ProviderScope.containerOf(
        tester.element(find.byType(QuizScreen)),
      );
      await providers
          .read(sttEngineModeProvider.notifier)
          .set(SttEngineMode.system);
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tick(tester, times: 12);
      expect(find.byType(QuizScreen), findsNothing);
      expect(find.byKey(const ValueKey('open-quiz')), findsOneWidget);
      expect(capture.closeCalls, greaterThan(0));
      expect(capture.closed, isFalse);
      expect(tester.takeException(), isNull);

      // A new route cannot switch to the exclusive recognizer while the app's
      // earlier shared microphone has not confirmed release.
      await tester.tap(find.byKey(const ValueKey('open-quiz')));
      await tick(tester, times: 16);
      expect(find.text('quiz.mic_release_failed_hf'.tr()), findsOneWidget);
      expect(voice.systemListens, 0);
      expect(voice.director.cues, 1);
      expect(voice.director.endCues, 0);
      if (hangs) closing.complete();
      capture.closeError = null;
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfRepeat)));
      await tick(tester, times: 10);
      expect(voice.systemListens, 1);
      expect(voice.director.cues, 2);
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a rejected connectivity channel lets Course continue locally', (
    tester,
  ) async {
    final network = Completer<List<String>>();
    var checks = 0;
    final voice = _VoiceHarness(
      checkConnectivity: () {
        checks++;
        return network.future;
      },
    );
    await pump(
      tester,
      mode: QuizMode.handsFree,
      words: [('chat', '고양이')],
      voice: voice,
    );
    expect(checks, 1);
    expect(voice.director.cues, 0);
    expect(voice.capture.opens, 0);

    network.completeError(PlatformException(code: 'ConnectivityUnavailable'));
    await tick(tester, times: 8);
    expect(voice.director.cues, 1);
    expect(voice.capture.opens, 1);
    expect(voice.systemListens, 0);
    voice.capture.session!.answer();
    await tick(tester, times: 3);
    expect(voice.whisper.decodes, 1);
    expect(progressRepo.saved, hasLength(1));
    expect(tester.takeException(), isNull);
    await unmountScreen(tester);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('System starts without consulting the connectivity channel', (
    tester,
  ) async {
    var checks = 0;
    final voice = _VoiceHarness(
      checkConnectivity: () async {
        checks++;
        throw PlatformException(code: 'ConnectivityUnavailable');
      },
    );
    final mode = _DelayedSttMode()..preference.complete(SttEngineMode.system);
    await pump(
      tester,
      mode: QuizMode.voice,
      words: [('chat', '고양이')],
      voice: voice,
      sttMode: mode,
    );
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.micButton)));
    await tick(tester, times: 4);
    expect(checks, 0);
    expect(voice.systemListens, 1);
    expect(voice.capture.opens, 0);
    expect(tester.takeException(), isNull);
    await unmountScreen(tester);
  });

  // VOICE-13 and VOICE-14 (V1-23): under Course, the default setting, the
  // 142 MB Whisper download needs the user's consent, asked with the size
  // shown before the session starts, in voice and hands-free alike. The fake
  // replaces ensureModel(), so these tests check that the screen asks before
  // it allows a download, and that a refusal or a closed dialog allows none.
  Future<void> answerConsent(WidgetTester tester, String key) async {
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('quiz.whisper_consent_body'.tr()), findsOneWidget);
    expect(find.textContaining('142'), findsWidgets);
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pump();
    await tick(tester, times: 4);
  }

  Future<void> startWithoutWaiting(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.speechModelStart)));
    await tick(tester, times: 4);
    expect(find.byType(AlertDialog), findsNothing);
  }

  testWidgets('voice Course asks before downloading the Whisper model', (
    tester,
  ) async {
    final voice = _VoiceHarness();
    voice.whisper
      ..ready = false
      ..installed = false;
    await pump(
      tester,
      mode: QuizMode.voice,
      words: [('chat', '고양이')],
      voice: voice,
    );
    await tick(tester, times: 2);
    expect(voice.whisper.modelRequests, 0);
    await answerConsent(tester, WidgetKeys.whisperConsentDownload);
    expect(voice.whisper.downloadsAllowed, [true]);
    await startWithoutWaiting(tester);
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.micButton)));
    await tick(tester, times: 4);
    // Listening itself never starts a download.
    expect(voice.whisper.downloadsAllowed, [true, false]);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('settings_whisper_model_consent'), 'granted');
    expect(tester.takeException(), isNull);
    await unmountScreen(tester);
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('hands-free Course also asks before downloading the Whisper '
      'model', (tester) async {
    final voice = _VoiceHarness();
    voice.whisper
      ..ready = false
      ..installed = false;
    await pump(
      tester,
      mode: QuizMode.handsFree,
      words: [('chat', '고양이')],
      voice: voice,
    );
    await tick(tester, times: 8);
    // The session waits for the answer: no prompt, no listening yet.
    expect(voice.whisper.modelRequests, 0);
    expect(voice.director.cues, 0);
    await answerConsent(tester, WidgetKeys.whisperConsentDownload);
    await tick(tester, times: 8);
    // It also waits for the installation.
    expect(voice.whisper.downloadsAllowed, [true]);
    expect(voice.director.cues, 0);
    await startWithoutWaiting(tester);
    await tick(tester, times: 8);
    expect(voice.whisper.downloadsAllowed, [true, false]);
    expect(tester.takeException(), isNull);
    await unmountScreen(tester);
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('a refused Whisper download fetches nothing and the phone '
      'recognizer listens', (tester) async {
    final voice = _VoiceHarness(localSystemSupport: (_) => true);
    voice.whisper
      ..ready = false
      ..installed = false;
    await pump(
      tester,
      mode: QuizMode.voice,
      words: [('chat', '고양이')],
      voice: voice,
    );
    await tick(tester, times: 2);
    await answerConsent(tester, WidgetKeys.whisperConsentRefuse);
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.micButton)));
    await tick(tester, times: 4);
    // Only an installed model may load; with none, nothing is fetched.
    expect(voice.whisper.downloadsAllowed, [false]);
    expect(voice.systemListens, 1);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('settings_whisper_model_consent'), 'refused');
    expect(tester.takeException(), isNull);
    await unmountScreen(tester);
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('a refused Whisper download is not asked again', (tester) async {
    SharedPreferences.setMockInitialValues({
      'settings_whisper_model_consent': 'refused',
    });
    final voice = _VoiceHarness();
    voice.whisper
      ..ready = false
      ..installed = false;
    await pump(
      tester,
      mode: QuizMode.voice,
      words: [('chat', '고양이')],
      voice: voice,
    );
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.micButton)));
    await tick(tester, times: 4);
    expect(find.byType(AlertDialog), findsNothing);
    expect(voice.whisper.downloadsAllowed, [false]);
    expect(tester.takeException(), isNull);
    await unmountScreen(tester);
    await tester.pump(const Duration(seconds: 8));
  });

  // Thomas's feedback on build 238: the consent was saved, the model was not
  // on the phone, and 142 MB came down without a word during the session.
  for (final answer in ['refused', 'dismissed']) {
    testWidgets('a missing model is asked for even after an earlier yes '
        '($answer)', (tester) async {
      SharedPreferences.setMockInitialValues({
        'settings_whisper_model_consent': 'granted',
      });
      final voice = _VoiceHarness(localSystemSupport: (_) => true);
      voice.whisper
        ..ready = false
        ..installed = false;
      await pump(
        tester,
        mode: QuizMode.voice,
        words: [('chat', '고양이')],
        voice: voice,
      );
      await tick(tester, times: 2);
      if (answer == 'refused') {
        await answerConsent(tester, WidgetKeys.whisperConsentRefuse);
      } else {
        expect(find.byType(AlertDialog), findsOneWidget);
        await tester.tapAt(const Offset(5, 5));
        await tick(tester, times: 4);
      }
      expect(find.byType(AlertDialog), findsNothing);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.micButton)));
      await tick(tester, times: 4);
      expect(voice.whisper.downloadsAllowed, [false]);
      expect(voice.systemListens, 1);
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString('settings_whisper_model_consent'),
        answer == 'refused' ? 'refused' : 'granted',
      );
      expect(tester.takeException(), isNull);
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    });
  }

  // VOICE-30: once the download is accepted, the session waits for its end.
  testWidgets('an accepted download holds the session until it is installed', (
    tester,
  ) async {
    final voice = _VoiceHarness();
    voice.whisper
      ..ready = false
      ..installed = false;
    await pump(
      tester,
      mode: QuizMode.handsFree,
      words: [('chat', '고양이')],
      voice: voice,
    );
    await tick(tester, times: 2);
    await answerConsent(tester, WidgetKeys.whisperConsentDownload);
    final status = ProviderScope.containerOf(
      tester.element(find.byType(QuizScreen)),
    ).read(speechModelStatusProvider.notifier);
    final start = find.byKey(const ValueKey(WidgetKeys.speechModelStart));

    status.set(const SpeechModelStatus.downloading(45));
    await tick(tester);
    expect(
      find.text('speech_model.downloading'.tr(namedArgs: {'percent': '45'})),
      findsOneWidget,
    );
    final bar = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(LinearProgressIndicator),
    );
    expect(tester.widget<LinearProgressIndicator>(bar).value, .45);
    expect(find.text('speech_model.start_now'.tr()), findsOneWidget);
    // Neither a tap beside the message nor Android's Back starts the session.
    await tester.tapAt(const Offset(5, 5));
    await tick(tester, times: 4);
    await tester.binding.handlePopRoute();
    await tick(tester, times: 4);
    expect(start, findsOneWidget);
    expect(voice.director.cues, 0);

    status.set(SpeechModelStatus.preparing);
    await tick(tester);
    expect(find.text('speech_model.preparing'.tr()), findsOneWidget);
    voice.whisper
      ..ready = true
      ..installed = true;
    status.set(SpeechModelStatus.installed);
    await tick(tester, times: 8);
    expect(find.text('speech_model.installed'.tr()), findsOneWidget);
    expect(find.text('start_session.start'.tr()), findsOneWidget);
    expect(voice.director.cues, 0);

    await tester.tap(start);
    await tick(tester, times: 8);
    expect(find.byType(AlertDialog), findsNothing);
    // Already told: the first card does not repeat it.
    expect(
      find.byKey(const ValueKey(WidgetKeys.speechModelStatus)),
      findsNothing,
    );
    expect(voice.director.cues, 1);
    expect(tester.takeException(), isNull);
    await unmountScreen(tester);
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('a download that fails before the session can be tried again or '
      'left', (tester) async {
    final voice = _VoiceHarness(localSystemSupport: (_) => true);
    voice.whisper
      ..ready = false
      ..installed = false;
    await pump(
      tester,
      mode: QuizMode.voice,
      words: [('chat', '고양이')],
      voice: voice,
    );
    await tick(tester, times: 2);
    await answerConsent(tester, WidgetKeys.whisperConsentDownload);
    ProviderScope.containerOf(tester.element(find.byType(QuizScreen)))
        .read(speechModelStatusProvider.notifier)
        .set(const SpeechModelStatus.failed(SpeechModelFailure.network));
    await tick(tester);
    expect(find.text('speech_model.failed_network'.tr()), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.speechModelRetry)));
    await tick(tester);
    expect(voice.whisper.downloadsAllowed, [true, true]);
    expect(find.text('speech_model.start_without'.tr()), findsOneWidget);
    await startWithoutWaiting(tester);
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.micButton)));
    await tick(tester, times: 4);
    expect(voice.systemListens, 1);
    expect(tester.takeException(), isNull);
    await unmountScreen(tester);
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('a download still going from an earlier quiz asks nothing', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'settings_whisper_model_consent': 'granted',
    });
    final voice = _VoiceHarness();
    voice.whisper
      ..ready = false
      ..installed = false;
    await pump(
      tester,
      mode: QuizMode.voice,
      words: [('chat', '고양이')],
      voice: voice,
      modelStatus: const SpeechModelStatus.downloading(45),
    );
    await tick(tester, times: 4);
    expect(find.byType(AlertDialog), findsNothing);
    expect(
      find.text('speech_model.downloading'.tr(namedArgs: {'percent': '45'})),
      findsOneWidget,
    );
    expect(voice.whisper.downloadsAllowed, isEmpty);
    await unmountScreen(tester);
    await tester.pump(const Duration(seconds: 8));
  });

  for (final size in const [Size(320, 568), Size(568, 320)]) {
    testWidgets('the model question and its download fit a small screen '
        '(${size.width.toInt()} wide)', (tester) async {
      final voice = _VoiceHarness();
      voice.whisper
        ..ready = false
        ..installed = false;
      await pump(
        tester,
        mode: QuizMode.voice,
        words: [('chat', '고양이')],
        voice: voice,
      );
      tester.view.physicalSize = size * 3;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tick(tester, times: 4);
      final yes = find.byKey(const ValueKey(WidgetKeys.whisperConsentDownload));
      await tester.ensureVisible(yes);
      await tester.pump();
      await tester.tap(yes);
      await tick(tester, times: 4);
      ProviderScope.containerOf(tester.element(find.byType(QuizScreen)))
          .read(speechModelStatusProvider.notifier)
          .set(const SpeechModelStatus.failed(SpeechModelFailure.rejected));
      await tick(tester, times: 4);
      for (final key in [
        WidgetKeys.speechModelRetry,
        WidgetKeys.speechModelStart,
      ]) {
        final button = find.byKey(ValueKey(key));
        await tester.ensureVisible(button);
        await tester.pump();
        expect(button.hitTestable(), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    });
  }

  testWidgets('a dismissed Whisper question downloads nothing and asks '
      'again next time', (tester) async {
    final voice = _VoiceHarness(localSystemSupport: (_) => true);
    voice.whisper
      ..ready = false
      ..installed = false;
    await pump(
      tester,
      mode: QuizMode.voice,
      words: [('chat', '고양이')],
      voice: voice,
    );
    await tick(tester, times: 2);
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tick(tester, times: 4);
    expect(find.byType(AlertDialog), findsNothing);
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.micButton)));
    await tick(tester, times: 4);
    expect(voice.whisper.downloadsAllowed, [false]);
    expect(voice.systemListens, 1);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('settings_whisper_model_consent'), isNull);
    expect(tester.takeException(), isNull);
    await unmountScreen(tester);
    await tester.pump(const Duration(seconds: 8));

    // The next quiz asks again.
    await pump(
      tester,
      mode: QuizMode.voice,
      words: [('chat', '고양이')],
      voice: _VoiceHarness()
        ..whisper.ready = false
        ..whisper.installed = false,
    );
    await tick(tester, times: 2);
    expect(find.byType(AlertDialog), findsOneWidget);
    await unmountScreen(tester);
    await tester.pump(const Duration(seconds: 8));
  });

  for (final reason in ['unsupported', 'check fails']) {
    testWidgets('no Whisper question when $reason, and the session starts', (
      tester,
    ) async {
      final voice = _VoiceHarness(localSystemSupport: (_) => true);
      voice.whisper
        ..ready = false
        ..installed = false;
      if (reason == 'unsupported') {
        voice.whisper.supported = false;
      } else {
        voice.whisper.installedError = StateError('storage unavailable');
      }
      await pump(
        tester,
        mode: QuizMode.voice,
        words: [('chat', '고양이')],
        voice: voice,
      );
      await tick(tester, times: 2);
      expect(find.byType(AlertDialog), findsNothing);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.micButton)));
      await tick(tester, times: 4);
      expect(voice.whisper.downloadsAllowed, everyElement(isFalse));
      expect(voice.systemListens, 1);
      expect(tester.takeException(), isNull);
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    });
  }

  testWidgets('an installed Whisper model loads without asking or '
      'downloading', (tester) async {
    final voice = _VoiceHarness(localSystemSupport: (_) => true);
    voice.whisper.ready = false;
    await pump(
      tester,
      mode: QuizMode.voice,
      words: [('chat', '고양이')],
      voice: voice,
    );
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.micButton)));
    await tick(tester, times: 4);
    expect(find.byType(AlertDialog), findsNothing);
    expect(voice.whisper.downloadsAllowed, [false]);
    expect(voice.systemListens, 1);
    expect(tester.takeException(), isNull);
    await unmountScreen(tester);
    await tester.pump(const Duration(seconds: 8));
  });

  // VOICE-17 and VOICE-18: the quiz tells where the model download stands.
  for (final mode in [QuizMode.voice, QuizMode.handsFree]) {
    testWidgets('the speech model download shows its progress, its end or its '
        'failure (${mode.name})', (tester) async {
      SharedPreferences.setMockInitialValues({
        'settings_whisper_model_consent': 'granted',
      });
      final voice = _VoiceHarness();
      voice.whisper
        ..ready = false
        ..installed = false;
      await pump(
        tester,
        mode: mode,
        words: [('chat', '고양이'), ('chien', '개')],
        voice: voice,
      );
      await tick(tester, times: 4);
      await answerConsent(tester, WidgetKeys.whisperConsentDownload);
      await startWithoutWaiting(tester);
      final retriesBefore = voice.whisper.retries;
      final line = find.byKey(const ValueKey(WidgetKeys.speechModelStatus));
      expect(line, findsNothing);
      final status = ProviderScope.containerOf(
        tester.element(find.byType(QuizScreen)),
      ).read(speechModelStatusProvider.notifier);

      status.set(const SpeechModelStatus.downloading(45));
      await tick(tester);
      expect(
        find.text('speech_model.downloading'.tr(namedArgs: {'percent': '45'})),
        findsOneWidget,
      );
      status.set(SpeechModelStatus.preparing);
      await tick(tester);
      expect(find.text('speech_model.preparing'.tr()), findsOneWidget);
      status.set(SpeechModelStatus.installed);
      await tick(tester);
      expect(find.text('speech_model.installed'.tr()), findsOneWidget);
      if (mode == QuizMode.handsFree) {
        // Told once: the next card no longer says it.
        await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfSkip)));
        await tick(tester, times: 4);
        expect(line, findsNothing);
      }

      for (final (failure, key) in [
        (SpeechModelFailure.network, 'speech_model.failed_network'),
        (SpeechModelFailure.rejected, 'speech_model.failed_rejected'),
        (SpeechModelFailure.device, 'speech_model.failed_device'),
      ]) {
        status.set(SpeechModelStatus.failed(failure));
        await tick(tester);
        expect(find.text(key.tr()), findsOneWidget);
      }
      expect(voice.whisper.retries, retriesBefore);
      final retry = find.byKey(const ValueKey(WidgetKeys.speechModelRetry));
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      expect(voice.whisper.retries, retriesBefore + 1);
      expect(voice.whisper.downloadsAllowed.last, isTrue);
      // Turned off in the settings: nothing left to try again.
      await ProviderScope.containerOf(
        tester.element(find.byType(QuizScreen)),
      ).read(whisperConsentProvider.notifier).set(WhisperConsent.refused);
      await tick(tester);
      expect(line, findsNothing);
      expect(tester.takeException(), isNull);
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    });
  }

  // The longest message, with its button, on small screens and doubled text.
  for (final mode in [QuizMode.voice, QuizMode.handsFree]) {
    for (final size in const [Size(320, 568), Size(568, 320)]) {
      testWidgets('a failed speech model fits a small screen '
          '(${mode.name}, ${size.width.toInt()} wide)', (tester) async {
        SharedPreferences.setMockInitialValues({
          'settings_whisper_model_consent': 'granted',
        });
        final voice = _VoiceHarness();
        voice.whisper.ready = false;
        await pump(tester, mode: mode, words: [('chat', '고양이')], voice: voice);
        tester.view.physicalSize = size * 3;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        ProviderScope.containerOf(tester.element(find.byType(QuizScreen)))
            .read(speechModelStatusProvider.notifier)
            .set(const SpeechModelStatus.failed(SpeechModelFailure.rejected));
        await tick(tester, times: 8);
        final retry = find.byKey(const ValueKey(WidgetKeys.speechModelRetry));
        await tester.ensureVisible(retry);
        await tester.pump();
        expect(retry.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
        await unmountScreen(tester);
        await tester.pump(const Duration(seconds: 8));
      });
    }
  }

  testWidgets('voice System never asks for the Whisper model', (tester) async {
    final voice = _VoiceHarness();
    voice.whisper
      ..ready = false
      ..installed = false;
    final mode = _DelayedSttMode()..preference.complete(SttEngineMode.system);
    await pump(
      tester,
      mode: QuizMode.voice,
      words: [('chat', '고양이')],
      voice: voice,
      sttMode: mode,
    );
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.micButton)));
    await tick(tester, times: 4);
    expect(voice.systemListens, 1);
    expect(voice.whisper.modelRequests, 0);
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.takeException(), isNull);
    await unmountScreen(tester);
  });

  for (final cancel in [false, true]) {
    testWidgets('a rejected native recorder permission allows a safe retry '
        '(cancelled first: $cancel)', (tester) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const channel = MethodChannel('com.llfbandit.record/messages');
      final permission = Completer<bool>();
      final retryPermission = Completer<bool>();
      var permissionChecks = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method != 'hasPermission') return null;
        return ++permissionChecks == 1
            ? await permission.future
            : await retryPermission.future;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final recorder = RecordPcmMicrophone();
      final voice = _VoiceHarness();
      voice.capture.checkPermission = recorder.hasPermission;
      await pump(
        tester,
        mode: QuizMode.handsFree,
        words: [('chat', '고양이')],
        voice: voice,
      );
      expect(permissionChecks, 1);
      expect(voice.director.cues, 0);
      expect(voice.capture.opens, 0);
      if (cancel) {
        await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfPause)));
        await tester.pump();
      }

      permission.completeError(
        PlatformException(code: 'PermissionQueryFailed'),
      );
      await tick(tester, times: 2);
      final message = find.text('quiz.voice_prepare_failed'.tr());
      expect(message, cancel ? findsNothing : findsOneWidget);
      expect(voice.director.cues, 0);
      expect(voice.capture.opens, 0);
      await tester.tap(
        find.byKey(
          ValueKey(cancel ? WidgetKeys.hfResume : WidgetKeys.hfRepeat),
        ),
      );
      await tick(tester, times: 5);
      expect(permissionChecks, 2);
      expect(voice.director.cues, 0);
      expect(voice.capture.opens, 0);

      retryPermission.complete(true);
      await tick(tester, times: 8);
      expect(message, findsNothing);
      expect(voice.director.cues, 1);
      expect(voice.capture.opens, 1);
      expect(tester.takeException(), isNull);
      await unmountScreen(tester);
      recorder.dispose();
      await tester.pump();
    });
  }

  testWidgets('a failed partial mic start releases before a newer retry', (
    tester,
  ) async {
    final release = Completer<void>();
    final voice = _VoiceHarness();
    voice.capture.onOpen = (session) {
      if (voice.capture.opens == 1) {
        session.pendingClose = release.future;
        throw PlatformException(code: 'RecorderStartFailed');
      }
    };
    await pump(
      tester,
      mode: QuizMode.handsFree,
      words: [('chat', '고양이')],
      voice: voice,
    );
    await tick(tester, times: 8);
    final partial = voice.capture.session!;
    expect(partial.closeCalls, greaterThan(0));
    expect(partial.closed, isFalse);
    expect(find.text('quiz.voice_prepare_failed'.tr()), findsNothing);

    await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfRepeat)));
    await tick(tester, times: 2);
    expect(voice.capture.opens, 1);
    expect(voice.director.cues, 1);
    release.complete();
    await tick(tester, times: 12);
    expect(partial.closed, isTrue);
    expect(voice.capture.opens, 2);
    expect(voice.director.cues, 2);
    expect(find.text('quiz.voice_prepare_failed'.tr()), findsNothing);
    expect(tester.takeException(), isNull);
    await unmountScreen(tester);
  });

  for (final staleBy in ['current', 'pause', 'account']) {
    testWidgets('native phone preparation failure is contained ($staleBy)', (
      tester,
    ) async {
      final firstProbe = Completer<bool>();
      final nextProbe = Completer<bool>();
      var probes = 0;
      final voice = _VoiceHarness(
        probePhone: () => ++probes == 1 ? firstProbe.future : nextProbe.future,
      );
      final account = StateProvider<AppUser?>((_) => _importAccount());
      await pump(
        tester,
        mode: QuizMode.handsFree,
        words: [('chat', '고양이')],
        voice: voice,
        account: account,
      );
      await tick(tester, times: 5);
      expect(voice.phonePrepares, 1);
      expect(voice.director.cues, 0);
      expect(voice.capture.opens, 0);

      if (staleBy == 'pause') {
        await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfPause)));
      } else if (staleBy == 'account') {
        final providers = ProviderScope.containerOf(
          tester.element(find.byType(QuizScreen)),
        );
        providers.read(account.notifier).state = null;
      }
      await tester.pump();
      firstProbe.completeError(PlatformException(code: 'PhoneProbeFailed'));
      await tick(tester, times: 3);
      final message = find.text('quiz.voice_prepare_failed'.tr());
      expect(message, staleBy == 'current' ? findsOneWidget : findsNothing);
      expect(voice.director.cues, 0);
      expect(voice.capture.opens, 0);
      expect(tester.takeException(), isNull);

      if (staleBy != 'account') {
        final cue = voice.director.pendingCue = Completer<void>();
        await tester.tap(
          find.byKey(
            ValueKey(
              staleBy == 'current' ? WidgetKeys.hfRepeat : WidgetKeys.hfResume,
            ),
          ),
        );
        await tick(tester, times: 8);
        expect(voice.phonePrepares, 2);
        expect(voice.director.cues, 0);
        expect(voice.capture.opens, 0);
        nextProbe.complete(false);
        await tick(tester, times: 8);
        expect(message, findsNothing);
        expect(voice.director.cues, 1);
        expect(voice.capture.opens, 0);
        cue.complete();
        await tick(tester, times: 2);
        expect(voice.capture.opens, 1);
      }
      await unmountScreen(tester);
    });
  }

  testWidgets('hands-free pause during countdown prevents cue and capture', (
    tester,
  ) async {
    final voice = _VoiceHarness();
    await pump(
      tester,
      mode: QuizMode.handsFree,
      words: [('chat', '고양이')],
      voice: voice,
    );
    expect(find.byKey(const ValueKey('hf_countdown')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfPause)));
    await tick(tester, times: 8);
    expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
    expect(voice.director.cues, 0);
    expect(voice.capture.opens, 0);
    await unmountScreen(tester);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('hands-free pause cancels the scheduled retry', (tester) async {
    final voice = _VoiceHarness();
    voice.capture.canOpen = false;
    await pump(
      tester,
      mode: QuizMode.handsFree,
      words: [('chat', '고양이')],
      voice: voice,
    );
    await tick(tester, times: 8);
    expect(voice.capture.opens, 1);
    expect(voice.director.cues, 1);

    await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfPause)));
    voice.capture.canOpen = true;
    // VoiceTurnMachine paces retries on the real clock.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 3600)),
    );
    await tick(tester, times: 12);

    expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
    expect(voice.director.cues, 1);
    expect(voice.capture.opens, 1);
    await unmountScreen(tester);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets(
    'hands-free awaits the grammar instruction and word on both cards',
    (tester) async {
      final previousLocale = Intl.defaultLocale;
      Intl.defaultLocale = 'fr';
      addTearDown(() => Intl.defaultLocale = previousLocale);
      final audio = _BlockingPromptAudio();
      final voice = _VoiceHarness(promptAudio: audio);
      await pump(
        tester,
        mode: QuizMode.handsFree,
        words: [],
        cardLimit: 2,
        grammar: true,
        voice: voice,
      );

      for (var index = 0; index < 2; index++) {
        await tick(tester, times: 8);
        expect(audio.utterances, hasLength(index * 2 + 1));
        final (instruction, instructionLang, instructionDone) =
            audio.utterances.last;
        expect(instruction, contains('les formes de la particule'));
        expect(instructionLang, 'fr');
        expect(voice.director.cues, index);
        expect(voice.capture.opens, index);

        instructionDone.complete();
        await tick(tester, times: 8);
        expect(audio.utterances, hasLength(index * 2 + 2));
        final (word, wordLang, wordDone) = audio.utterances.last;
        expect(
          word,
          anyOf('은. 는. 학생', '은. 는. 친구', '은. 는. 학교', '은. 는. 고양이', '은. 는. 책'),
        );
        expect(wordLang, 'ko');
        expect(voice.director.cues, index);
        expect(voice.capture.opens, index);

        wordDone.complete();
        await tick(tester, times: 8);
        expect(voice.director.cues, index + 1);
        expect(voice.capture.opens, index + 1);
        voice.capture.session!.answer();
        await tick(tester, times: 5);
      }

      expect(audio.utterances[1].$1, isNot(audio.utterances[3].$1));
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 3));
    },
  );

  testWidgets(
    'hands-free vocabulary awaits native configuration and both prompts',
    (tester) async {
      const channel = MethodChannel('flutter_tts');
      final messenger = tester.binding.defaultBinaryMessenger;
      final configuration = Completer<int>();
      final utterances = <(String, Completer<int>)>[];
      int configurationCalls = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'getEngines':
            return <Object>[];
          case 'setLanguage':
            if (++configurationCalls == 1) return configuration.future;
          case 'speak':
            final done = Completer<int>();
            utterances.add((call.arguments as String, done));
            return done.future;
        }
        return 1;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final tts = FlutterTtsService();
      final voice = _VoiceHarness(
        promptAudio: AudioPlayerService(
          usePremium: false,
          filePlayer: _SilentFilePlayer(),
          tts: tts,
        ),
      );
      await pump(
        tester,
        mode: QuizMode.handsFree,
        words: [('chat', '고양이'), ('félin', '고양이')],
        voice: voice,
      );
      expect(configurationCalls, 1);
      await tick(tester, times: 16);
      expect(tts.isSpeaking, isFalse);
      expect(utterances, isEmpty);
      expect(voice.director.cues, 0);
      expect(voice.capture.opens, 0);
      configuration.complete(1);
      for (var index = 0; index < 2; index++) {
        await tick(tester, times: 12);
        expect(utterances, hasLength(index + 1));
        expect(voice.director.cues, index);
        expect(voice.capture.opens, index);
        utterances.last.$2.complete(1);
        await tick(tester, times: 8);
        expect(voice.director.cues, index + 1);
        expect(voice.capture.opens, index + 1);
        voice.capture.session!.answer();
        await tick(tester, times: 6);
      }
      expect(utterances.map((utterance) => utterance.$1), ['chat', 'félin']);
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    },
  );

  for (final timesOut in [false, true]) {
    testWidgets(
      'vocabulary prompt can be repeated after failure (timeout: $timesOut)',
      (tester) async {
        final audio = _BlockingPromptAudio();
        final voice = _VoiceHarness(promptAudio: audio);
        await pump(
          tester,
          mode: QuizMode.handsFree,
          words: [('chat', '고양이')],
          voice: voice,
        );
        if (timesOut) {
          await tester.pump(const Duration(seconds: 16));
        } else {
          audio.utterances.single.$3.completeError(
            StateError('Prompt rejected'),
          );
          await tester.pump();
        }
        await tester.pump();
        expect(find.text('quiz.grammar_prompt_failed'.tr()), findsOneWidget);
        expect(voice.director.cues, 0);
        expect(voice.capture.opens, 0);
        await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfRepeat)));
        await tester.pump();
        expect(audio.utterances, hasLength(2));
        audio.utterances.last.$3.complete();
        await tick(tester, times: 8);
        expect(voice.director.cues, 1);
        expect(voice.capture.opens, 1);
        await unmountScreen(tester);
        await tester.pump(const Duration(seconds: 8));
      },
    );
  }

  testWidgets('file error releases before device fallback and listening', (
    tester,
  ) async {
    final file = _RejectingFilePlayer();
    final cache = _CachedPrompt();
    final speech = _PendingDeviceSpeech();
    final audio = AudioPlayerService(
      usePremium: true,
      assetCache: cache,
      filePlayer: file,
      tts: speech,
    );
    final voice = _VoiceHarness(promptAudio: audio, verifyAudioHandoff: true);
    await pump(
      tester,
      mode: QuizMode.handsFree,
      words: [('chat', '고양이')],
      voice: voice,
      questionAudioPath: 'seed/v1/fr/chat.mp3',
      initialTicks: 2,
    );
    expect(file.starts, 1);
    expect(file.releases, 1);
    expect(speech.speaks, 0);
    expect(voice.director.cues, 0);
    expect(voice.capture.opens, 0);
    expect(tester.takeException(), isNull);

    file.released.complete();
    await tick(tester, times: 8);
    expect(cache.invalidated, ['seed/v1/fr/chat.mp3']);
    expect(speech.speaks, 1);
    expect(voice.director.cues, 0);
    expect(voice.capture.opens, 0);
    speech.playback.complete();
    await tick(tester, times: 8);
    expect(voice.director.cues, 1);
    expect(voice.capture.opens, 1);
    speech.released.complete();
    await unmountScreen(tester);
    audio.dispose();
    await audio.stop();
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets(
    'restored speech rate replaces a held prompt and waits for replay',
    (tester) async {
      final voice = _VoiceHarness();
      final settings = _RestoringAudioSettings();
      final voices = <_PendingDeviceSpeech>[];
      final directors = <_TestDirector>[];
      await pump(
        tester,
        mode: QuizMode.handsFree,
        words: [('chat', '고양이')],
        voice: voice,
        audioSettings: settings,
        audioFactory: (ref) {
          final rate = ref.watch(
            audioSettingsProvider.select((state) => state.speechRate),
          );
          final tts = _PendingDeviceSpeech();
          voices.add(tts);
          final audio = AudioPlayerService(
            usePremium: false,
            speechRate: rate,
            tts: tts,
            filePlayer: _SilentFilePlayer(),
          );
          ref.onDispose(audio.dispose);
          return audio;
        },
        directorFactory: (audio) {
          final director = _TestDirector(audio);
          directors.add(director);
          return director;
        },
      );
      final oldVoice = voices.single;
      expect(oldVoice.speaks, 1);
      settings.restored.complete(.7);
      await tester.pump();
      expect(oldVoice.disposals, 1);
      expect(voices, hasLength(2));
      expect(voices.last.speaks, 0);
      oldVoice.playback.complete();
      await tester.pump();
      expect(voice.capture.opens, 0);
      expect(directors.every((director) => director.cues == 0), isTrue);

      oldVoice.released.complete();
      await tick(tester, times: 10);
      expect(voices.last.speaks, 1);
      expect(voice.capture.opens, 0);
      expect(directors.every((director) => director.cues == 0), isTrue);
      voices.last.playback.complete();
      await tick(tester, times: 8);
      expect(voice.capture.opens, 1);
      expect(directors.map((director) => director.cues), [0, 1]);
      voices.last.released.complete();
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    },
  );

  testWidgets(
    'native opening cue requires completion across failures and director changes',
    (tester) async {
      const codec = StandardMethodCodec();
      const global = MethodChannel('xyz.luan/audioplayers.global');
      const globalEvents = MethodChannel('xyz.luan/audioplayers.global/events');
      const player = MethodChannel('xyz.luan/audioplayers');
      final messenger = tester.binding.defaultBinaryMessenger;
      final events = <String, MethodChannel>{};
      var preparationCalls = 0;
      var playbackCalls = 0;
      var successfulCues = 0;
      String? lastCuePlayer;
      String? preparingPlayer;
      Completer<void>? preparing;
      String? loadingBytesPlayer;
      Completer<void>? loadingBytes;
      String? stoppingPlayer;
      Completer<void>? stopping;
      final stopRequests = <String>[];
      Future<void> until(bool Function() ready) async {
        for (var attempt = 0; attempt < 300 && !ready(); attempt++) {
          await tester.pump(const Duration(milliseconds: 10));
        }
        expect(ready(), isTrue);
      }

      Future<void> finishCue(String id) => messenger.handlePlatformMessage(
        events[id]!.name,
        codec.encodeSuccessEnvelope({'event': 'audio.onComplete'}),
        null,
      );
      messenger.setMockMethodCallHandler(global, (_) async => null);
      messenger.setMockMethodCallHandler(globalEvents, (_) async => null);
      messenger.setMockMethodCallHandler(player, (call) async {
        final id = call.arguments['playerId'] as String;
        switch (call.method) {
          case 'setAudioContext':
            if (++preparationCalls == 1) {
              throw PlatformException(code: 'NativeCuePreparationRefused');
            }
            final initializing = preparing;
            if (initializing != null) {
              preparingPlayer = id;
              preparing = null;
              await initializing.future;
            }
          case 'create':
            final channel = events[id] = MethodChannel(
              'xyz.luan/audioplayers/events/$id',
            );
            messenger.setMockMethodCallHandler(channel, (_) async => null);
          case 'setSourceBytes':
            final loading = loadingBytes;
            if (loading != null) {
              loadingBytesPlayer = id;
              loadingBytes = null;
              await loading.future;
            }
            await messenger.handlePlatformMessage(
              events[id]!.name,
              codec.encodeSuccessEnvelope({
                'event': 'audio.onPrepared',
                'value': true,
              }),
              null,
            );
          case 'getCurrentPosition':
            return 0;
          case 'resume':
            if (++playbackCalls == 1) {
              throw PlatformException(code: 'NativeCuePlaybackRefused');
            }
            successfulCues++;
            lastCuePlayer = id;
          case 'stop':
            stopRequests.add(id);
            if (id == stoppingPlayer) await stopping?.future;
        }
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(global, null);
        messenger.setMockMethodCallHandler(globalEvents, null);
        messenger.setMockMethodCallHandler(player, null);
        for (final channel in events.values) {
          messenger.setMockMethodCallHandler(channel, null);
        }
      });

      final voice = _VoiceHarness();
      final audioPlayers = <_NoopAudio>[];
      await pump(
        tester,
        mode: QuizMode.handsFree,
        words: [('chat', '고양이')],
        voice: voice,
        useRealDirector: true,
        audioFactory: (ref) {
          ref.watch(
            audioSettingsProvider.select((s) => (s.speechRate, s.pitch)),
          );
          final audio = _NoopAudio();
          audioPlayers.add(audio);
          return audio;
        },
      );
      final providers = ProviderScope.containerOf(
        tester.element(find.byType(QuizScreen)),
      );
      final director = providers.read(audioDirectorProvider);
      await tick(tester, times: 12);
      expect(preparationCalls, 1);
      expect(playbackCalls, 0);
      expect(successfulCues, 0);
      expect(voice.capture.opens, 0);
      expect(find.text('quiz.listen_cue_failed'.tr()), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfRepeat)));
      await tick(tester, times: 12);
      expect(preparationCalls, 2);
      expect(playbackCalls, 1);
      expect(successfulCues, 0);
      expect(voice.capture.opens, 0);
      expect(find.text('quiz.listen_cue_failed'.tr()), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfRepeat)));
      await tick(tester, times: 12);
      expect(preparationCalls, 3);
      expect(playbackCalls, 2);
      expect(successfulCues, 1);
      expect(voice.capture.opens, 0);
      final timedOut = lastCuePlayer!;
      await tick(tester, times: 10);
      expect(find.text('quiz.listen_cue_failed'.tr()), findsOneWidget);
      expect(voice.capture.opens, 0);

      await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfRepeat)));
      await tick(tester, times: 12);
      expect(successfulCues, 2);
      final paused = lastCuePlayer!;
      expect(paused, isNot(timedOut));
      await finishCue(timedOut);
      await tester.pump();
      expect(voice.capture.opens, 0);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfPause)));
      await tester.pump();
      await finishCue(paused);
      await tester.pump();
      expect(voice.capture.opens, 0);
      expect(find.byKey(const ValueKey(WidgetKeys.hfResume)), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfResume)));
      await tick(tester, times: 12);
      expect(successfulCues, 3);
      expect(lastCuePlayer, isNot(paused));
      expect(voice.capture.opens, 0);
      await finishCue(lastCuePlayer!);
      await tick(tester, times: 2);
      expect(voice.capture.opens, 1);

      await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfPause)));
      await tester.pump();
      final nativePreparation = preparing = Completer<void>();
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfResume)));
      await until(() => preparingPlayer != null);
      final blockedPlayer = preparingPlayer!;
      final preparedAt = tester.binding.clock.now();
      expect(successfulCues, 3);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfRepeat)));
      await until(() => successfulCues == 4);
      final replacement = lastCuePlayer!;
      expect(replacement, isNot(blockedPlayer));
      expect(stopRequests, contains(blockedPlayer));
      final elapsed = tester.binding.clock.now().difference(preparedAt);
      expect(elapsed, lessThan(const Duration(seconds: 2)));
      await tester.pump(const Duration(milliseconds: 2100) - elapsed);
      expect(stopRequests, isNot(contains(replacement)));
      expect(voice.capture.opens, 1);
      await finishCue(replacement);
      await tick(tester, times: 2);
      expect(voice.capture.opens, 2);
      nativePreparation.complete();
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfPause)));
      await tester.pump();
      unawaited(director.playListenDone());
      await until(() => successfulCues == 5);
      final optional = stoppingPlayer = lastCuePlayer!;
      final oldStop = stopping = Completer<void>();
      final nativeBytes = loadingBytes = Completer<void>();
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfResume)));
      await until(() => stopRequests.contains(optional));
      await tester.pump(const Duration(milliseconds: 150));
      expect(loadingBytesPlayer, isNull);
      expect(voice.capture.opens, 2);

      oldStop.complete();
      await until(() => loadingBytesPlayer != null);
      final current = loadingBytesPlayer!;
      expect(current, isNot(optional));
      await finishCue(optional);
      nativeBytes.complete();
      await until(() => successfulCues == 6);
      await tester.pump(const Duration(milliseconds: 250));
      expect(lastCuePlayer, current);
      expect(voice.capture.opens, 2);
      await finishCue(current);
      await tick(tester, times: 2);
      expect(voice.capture.opens, 3);

      await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfPause)));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfResume)));
      await until(() => successfulCues == 7);
      final retired = stoppingPlayer = lastCuePlayer!;
      final pendingRetirement = stopping = Completer<void>();
      final settings = providers.read(audioSettingsProvider.notifier);
      await settings.setSpeechRate(.7);
      await until(() => stopRequests.contains(retired));
      expect(providers.read(audioDirectorProvider), isNot(same(director)));

      // Replacing the replacement still leaves the first native stop pending.
      await settings.setPitch(1.1);
      await tester.pump();
      final repeat = find.byKey(const ValueKey(WidgetKeys.hfRepeat));
      await tester.tap(repeat);
      await until(
        () => find
            .text('quiz.audio_release_failed_hf'.tr())
            .evaluate()
            .isNotEmpty,
      );
      expect(audioPlayers.last.spoken, isEmpty);
      expect(successfulCues, 7);
      expect(voice.capture.opens, 3);
      expect(stopRequests.where((id) => id == retired), hasLength(1));

      pendingRetirement.completeError(PlatformException(code: 'StopRefused'));
      await tester.pump();
      final retryRetirement = stopping = Completer<void>();
      await tester.tap(repeat);
      await until(() => stopRequests.where((id) => id == retired).length == 2);
      expect(audioPlayers.last.spoken, isEmpty);
      expect(voice.capture.opens, 3);

      retryRetirement.complete();
      await until(() => successfulCues == 8);
      expect(audioPlayers.last.spoken, ['chat']);
      expect(voice.capture.opens, 3);
      final replacementCue = lastCuePlayer!;
      expect(replacementCue, isNot(retired));
      await finishCue(retired);
      await tester.pump();
      expect(voice.capture.opens, 3);
      await finishCue(replacementCue);
      await tick(tester, times: 2);
      expect(voice.capture.opens, 4);
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets('Repeat waits for mobile TTS release after native refusal', (
    tester,
  ) async {
    const channel = MethodChannel('ponderin/device_speech');
    final messenger = tester.binding.defaultBinaryMessenger;
    final playback = <Completer<int>>[];
    final confirmed = Completer<int>();
    var stops = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'speak':
          final done = Completer<int>();
          playback.add(done);
          return done.future;
        case 'stop':
          switch (++stops) {
            case 1:
              return 0;
            case 2:
              return confirmed.future;
          }
      }
      return 1;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final voice = _VoiceHarness();
    final settings = _RestoringAudioSettings();
    final directors = <_TestDirector>[];
    await pump(
      tester,
      mode: QuizMode.handsFree,
      words: [('chat', '고양이')],
      voice: voice,
      audioSettings: settings,
      audioFactory: (ref) {
        final rate = ref.watch(
          audioSettingsProvider.select((settings) => settings.speechRate),
        );
        final audio = AudioPlayerService(
          usePremium: false,
          tts: FlutterTtsService(speechRate: rate, mobileChannel: channel),
          filePlayer: _SilentFilePlayer(),
        );
        ref.onDispose(audio.dispose);
        return audio;
      },
      directorFactory: (audio) {
        final director = _TestDirector(audio);
        directors.add(director);
        return director;
      },
    );
    expect(playback, hasLength(1));
    settings.restored.complete(.7);
    await tick(tester, times: 3);
    expect(stops, 1);
    expect(find.text('quiz.audio_release_failed_hf'.tr()), findsOneWidget);
    expect(voice.capture.opens, 0);

    await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfRepeat)));
    await tester.pump();
    expect(stops, 2);
    expect(playback, hasLength(1));
    // The retry remains pending until the old utterance actually stops.
    expect(voice.capture.opens, 0);
    expect(directors.every((director) => director.cues == 0), isTrue);

    playback.first.complete(0);
    confirmed.complete(1);
    await tick(tester, times: 10);
    expect(playback, hasLength(2));
    expect(voice.capture.opens, 0);
    expect(directors.every((director) => director.cues == 0), isTrue);
    playback.last.complete(1);
    await tick(tester, times: 10);
    expect(voice.capture.opens, 1);
    expect(directors.map((director) => director.cues), [0, 1]);
    await unmountScreen(tester);
    await tester.pump(const Duration(seconds: 8));
  });

  for (final startsWithClip in [false, true]) {
    testWidgets('Repeat joins current native stop before switching playback '
        '(starts with clip: $startsWithClip)', (tester) async {
      const clipPath = '/cache/prompt.mp3';
      const tts = MethodChannel('ponderin/device_speech');
      const player = MethodChannel('xyz.luan/audioplayers');
      final messenger = tester.binding.defaultBinaryMessenger;
      // The package caches a global Future. Give each widget's fake clock its
      // own initialization while using the real per-player method channels.
      final global = GlobalAudioplayersPlatformInterface.instance;
      GlobalAudioplayersPlatformInterface.instance = _WidgetAudioGlobal();
      final events = <String, MethodChannel>{};
      final clipStarts = <String>[];
      final ttsStarts = <Completer<int>>[];
      final firstStop = Completer<bool>();
      final confirmedStop = Completer<bool>();
      var stops = 0;
      Future<bool> stopOriginalPlayer() => switch (++stops) {
        1 => firstStop.future,
        2 => confirmedStop.future,
        _ => Future.value(true),
      };
      Future<void> audioEvent(String id, String event, [Object? value]) =>
          messenger.handlePlatformMessage(
            events[id]!.name,
            const StandardMethodCodec().encodeSuccessEnvelope({
              'event': event,
              'value': value,
            }),
            null,
          );
      messenger.setMockMethodCallHandler(tts, (call) async {
        switch (call.method) {
          case 'speak':
            final playback = Completer<int>();
            ttsStarts.add(playback);
            return playback.future;
          case 'stop' when !startsWithClip:
            return await stopOriginalPlayer() ? 1 : 0;
        }
        return 1;
      });
      messenger.setMockMethodCallHandler(player, (call) async {
        final id = call.arguments['playerId'] as String;
        switch (call.method) {
          case 'create':
            final channel = events[id] = MethodChannel(
              'xyz.luan/audioplayers/events/$id',
            );
            messenger.setMockMethodCallHandler(channel, (_) async => null);
          case 'setSourceUrl':
            expect(call.arguments['url'], clipPath);
            await audioEvent(id, 'audio.onPrepared', true);
          case 'resume':
            clipStarts.add(id);
          case 'getCurrentPosition':
            return 0;
          case 'stop' when startsWithClip && clipStarts.contains(id):
            if (!await stopOriginalPlayer()) {
              throw PlatformException(code: 'StopRefused');
            }
        }
        return null;
      });
      addTearDown(() {
        GlobalAudioplayersPlatformInterface.instance = global;
        for (final channel in [tts, player, ...events.values]) {
          messenger.setMockMethodCallHandler(channel, null);
        }
      });

      final fetch = Completer<String?>();
      final cache = _DelayedPromptCache(fetch.future);
      if (startsWithClip) fetch.complete(clipPath);
      final audio = AudioPlayerService(
        usePremium: true,
        tts: FlutterTtsService(mobileChannel: tts),
        assetCache: cache,
      );
      final voice = _VoiceHarness(promptAudio: audio);
      voice.director.verifyNativeStop = true;
      await pump(
        tester,
        mode: QuizMode.handsFree,
        words: [('chat', '고양이')],
        voice: voice,
        questionAudioPath: 'seed/v1/fr/chat.mp3',
      );
      await tick(tester, times: 4);
      expect(ttsStarts, hasLength(startsWithClip ? 0 : 1));
      expect(clipStarts, hasLength(startsWithClip ? 1 : 0));
      if (startsWithClip) {
        cache.lookup = Future.value(null);
      } else {
        fetch.complete(clipPath);
      }

      final repeat = find.byKey(const ValueKey(WidgetKeys.hfRepeat));
      await tester.tap(repeat);
      await tick(tester, times: 2);
      if (startsWithClip) {
        await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfPause)));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfResume)));
      } else {
        await tester.tap(repeat);
      }
      await tick(tester, times: 9);
      expect(stops, 1);
      expect(ttsStarts, hasLength(startsWithClip ? 0 : 1));
      expect(clipStarts, hasLength(startsWithClip ? 1 : 0));
      expect(voice.director.cues, 0);
      expect(voice.capture.opens, 0);
      expect(find.text('quiz.audio_release_failed_hf'.tr()), findsOneWidget);

      firstStop.complete(false);
      await tester.pump();
      await tester.tap(repeat);
      await tick(tester, times: 2);
      expect(stops, 2);
      expect(ttsStarts, hasLength(startsWithClip ? 0 : 1));
      expect(clipStarts, hasLength(startsWithClip ? 1 : 0));
      expect(voice.capture.opens, 0);

      confirmedStop.complete(true);
      await tick(tester, times: 3);
      expect(ttsStarts, hasLength(1));
      expect(clipStarts, hasLength(1));
      expect(voice.director.cues, 0);
      if (startsWithClip) {
        await audioEvent(clipStarts.single, 'audio.onComplete');
      } else {
        ttsStarts.single.complete(0);
      }
      await tester.pump();
      expect(voice.director.cues, 0);
      expect(voice.capture.opens, 0);

      if (startsWithClip) {
        ttsStarts.single.complete(1);
      } else {
        await audioEvent(clipStarts.single, 'audio.onComplete');
      }
      await tick(tester, times: 10);
      expect(voice.director.cues, 1);
      expect(voice.capture.opens, 1);
      expect(cache.invalidated, isEmpty);
      expect(tester.takeException(), isNull);
      await unmountScreen(tester);
      audio.dispose();
      await tester.pump(const Duration(seconds: 8));
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  }

  testWidgets('flipping a card cancels its question while waiting for quiet', (
    tester,
  ) async {
    final audio = _NoopAudio();
    final director = _DelayedQuietDirector(audio);
    await pump(
      tester,
      mode: QuizMode.flashcard,
      words: [('chat', '고양이'), ('chien', '개')],
      director: director,
    );
    expect(audio.spoken, ['chat']);
    final face = find.byKey(const ValueKey(WidgetKeys.cartesCard));
    await tester.tap(face);
    await tick(tester, times: 2);
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.gradeKnew)));
    await tick(tester, times: 5);
    expect(director.waiting.isCompleted, isTrue);
    expect(find.text('chien'), findsOneWidget);

    await tester.tap(face);
    await tick(tester, times: 2);
    expect(audio.spoken, ['chat', '고양이', '개']);
    director.ready.complete();
    await tick(tester, times: 2);
    expect(audio.spoken, ['chat', '고양이', '개']);
    await unmountScreen(tester);
  });

  testWidgets('the review started from Today rates its one due card once', (
    tester,
  ) async {
    await pump(
      tester,
      mode: QuizMode.flashcard,
      words: [('chat', '고양이')],
      fromToday: true,
    );
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.cartesCard)));
    await tick(tester, times: 2);
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.gradeKnew)));
    await tick(tester, times: 6);
    expect(find.byKey(const ValueKey(WidgetKeys.summary)), findsOneWidget);
    expect(progressRepo.saved, hasLength(1));
    expect(progressRepo.saved.single.timesShown, 1);
    await unmountScreen(tester);
  });

  testWidgets('switching accounts hides cards and cancels captured speech', (
    tester,
  ) async {
    AppUser user(String id) => AppUser(
      id: id,
      email: '$id@example.com',
      username: id,
      createdAt: _now,
    );
    final account = StateProvider<AppUser?>((_) => user('u'));
    final voice = _VoiceHarness();
    final decoding = voice.whisper.pendingDecode = Completer<String?>();
    await pump(
      tester,
      mode: QuizMode.voice,
      words: [('chat', '고양이')],
      account: account,
      voice: voice,
    );
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.micButton)));
    await tester.pump();
    final capture = voice.capture.session!;
    capture.answer();
    await tester.pump();

    final providers = ProviderScope.containerOf(
      tester.element(find.byType(QuizScreen)),
    );
    providers.read(account.notifier).state = user('b');
    await tester.pump();
    expect(capture.closed, isTrue);
    expect(find.text('chat'), findsNothing);
    expect(find.text('quiz.account_changed'.tr()), findsOneWidget);
    decoding.complete('고양이');
    await tick(tester, times: 3);
    expect(progressRepo.saved, isEmpty);
    await tester.runAsync(() async {
      expect(await db.reviewEventDao.getByUser('b'), isEmpty);
    });
    await unmountScreen(tester);
  });

  testWidgets('the hands-free end cue waits for the capture to close', (
    tester,
  ) async {
    final voice = _VoiceHarness();
    final decoding = voice.whisper.pendingDecode = Completer<String?>();
    await pump(
      tester,
      mode: QuizMode.handsFree,
      words: [('chat', '고양이')],
      voice: voice,
    );
    await tick(tester, times: 8);
    final capture = voice.capture.session!;
    final closing = Completer<void>();
    capture.pendingClose = closing.future;
    await tester.pump(const Duration(seconds: 4));
    capture.answer();
    await tester.pump();
    expect(voice.whisper.decodes, 1);
    expect(voice.director.endCues, 0);
    await tester.pump(const Duration(seconds: 2));
    expect(capture.closed, isFalse);
    expect(voice.director.endCues, 0);
    closing.complete();
    await tester.pump();
    expect(capture.closed, isTrue);
    expect(voice.director.endCues, 1);
    decoding.complete();
    await unmountScreen(tester);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('unconfirmed capture release has no cue or overlapping retry', (
    tester,
  ) async {
    final voice = _VoiceHarness();
    await pump(
      tester,
      mode: QuizMode.handsFree,
      words: [('chat', '고양이')],
      voice: voice,
    );
    await tick(tester, times: 8);
    final capture = voice.capture.session!;
    final release = Completer<void>();
    capture.pendingClose = release.future;
    capture.answer();
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(voice.director.endCues, 0);
    expect(progressRepo.saved, isEmpty);
    expect(find.text('quiz.mic_release_failed_hf'.tr()), findsOneWidget);

    final repeat = find.byKey(const ValueKey(WidgetKeys.hfRepeat));
    await tester.tap(repeat);
    await tick(tester, times: 23);
    expect(voice.capture.opens, 1);
    expect(voice.director.cues, 1);
    expect(voice.director.endCues, 0);

    release.complete();
    await tester.pump();
    await tester.tap(repeat);
    await tick(tester, times: 12);
    expect(voice.director.cues, 2);
    expect(voice.capture.opens, 2);
    await unmountScreen(tester);
    await tester.pump(const Duration(seconds: 8));
  });

  for (final closesStream in [false, true]) {
    testWidgets('live PCM interruption allows retry (EOF: $closesStream)', (
      tester,
    ) async {
      final release = Completer<void>();
      final mic = _StreamingMicrophone()..onStop = () => release.future;
      final voice = _VoiceHarness();
      await pump(
        tester,
        mode: QuizMode.handsFree,
        words: [('chat', '고양이')],
        voice: voice,
        microphone: mic,
      );
      await tick(tester, times: 8);
      expect(mic.recordings, hasLength(1));
      final capture = mic.recordings.single;
      if (closesStream) {
        unawaited(capture.close());
      } else {
        capture.addError(StateError('recorder stream failed'));
      }
      await tester.pump();
      expect(mic.stops, 1, reason: 'stop before the original listen deadline');
      expect(voice.director.endCues, 0);
      expect(progressRepo.saved, isEmpty);
      final interrupted = find.text('quiz.voice_capture_interrupted'.tr());
      expect(interrupted, findsNothing);

      release.complete();
      await tester.pump();
      expect(interrupted, findsOneWidget);
      expect(voice.director.endCues, 0);
      expect(voice.director.incorrectCues, 0);
      expect(progressRepo.saved, isEmpty);

      await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfRepeat)));
      await tick(tester, times: 12);
      expect(mic.recordings, hasLength(2));
      expect(voice.director.cues, 2);
      expect(interrupted, findsNothing);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfPause)));
      await tester.pump();
      expect(mic.stops, 2);
      expect(interrupted, findsNothing);
      expect(progressRepo.saved, isEmpty);
      expect(tester.takeException(), isNull);
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    });
  }

  for (final rejected in [false, true]) {
    testWidgets(
      'interrupted PCM quarantines failed release (refused: $rejected)',
      (tester) async {
        final release = Completer<void>();
        var refuseStop = rejected;
        final mic = _StreamingMicrophone()
          ..onStop = () async {
            if (refuseStop) throw StateError('recorder refused to stop');
            await release.future;
          };
        final voice = _VoiceHarness();
        await pump(
          tester,
          mode: QuizMode.handsFree,
          words: [('chat', '고양이')],
          voice: voice,
          microphone: mic,
        );
        await tick(tester, times: 8);
        mic.recordings.single.addError(StateError('recorder stream failed'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 3));
        expect(find.text('quiz.mic_release_failed_hf'.tr()), findsOneWidget);
        expect(mic.stops, 1);
        expect(voice.director.endCues, 0);
        expect(voice.director.incorrectCues, 0);
        expect(progressRepo.saved, isEmpty);

        refuseStop = false;
        await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfRepeat)));
        await tester.pump();
        expect(mic.stops, rejected ? 2 : 1);
        expect(mic.recordings, hasLength(1));
        expect(voice.director.cues, 1);
        expect(voice.director.endCues, 0);

        release.complete();
        await tick(tester, times: 12);
        expect(mic.recordings, hasLength(2));
        expect(voice.director.cues, 2);
        expect(voice.director.endCues, 0);
        expect(progressRepo.saved, isEmpty);
        await unmountScreen(tester);
        await tester.pump(const Duration(seconds: 8));
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final hangs in [false, true]) {
    testWidgets(
      'system release blocks grading and a switch to PCM (hangs: $hangs)',
      (tester) async {
        var reject = !hangs;
        final nativeStop = Completer<void>();
        final voice = _VoiceHarness(
          acceptSystemStop: () => !reject,
          systemRelease: hangs ? nativeStop.future : null,
        );
        SharedPreferences.setMockInitialValues({
          'settings_stt_engine_mode': 'system',
        });
        await pump(
          tester,
          mode: QuizMode.handsFree,
          entry: '/start-session',
          words: [('chat', '고양이')],
          voice: voice,
        );
        await tick(tester, times: 8);
        expect(voice.systemListens, 1);
        expect(voice.director.cues, 1);
        await voice.systemFinalResult('고양이');
        await tester.pump();
        await tester.pump(const Duration(seconds: 3));
        expect(voice.systemStops, 1);
        expect(voice.director.endCues, 0);
        expect(progressRepo.saved, isEmpty);
        expect(find.text('quiz.mic_release_failed_hf'.tr()), findsOneWidget);
        if (hangs) {
          await voice.systemEvent(
            'released',
            const {},
            session: voice.systemSession! - 1,
          );
        }

        final providers = ProviderScope.containerOf(
          tester.element(find.byType(QuizScreen)),
        );
        await providers
            .read(sttEngineModeProvider.notifier)
            .set(SttEngineMode.race);
        final repeat = find.byKey(const ValueKey(WidgetKeys.hfRepeat));
        await tester.tap(repeat);
        await tick(tester, times: 24);
        expect(voice.capture.opens, 0);
        expect(voice.systemListens, 1);
        expect(voice.director.cues, 1);
        expect(voice.director.endCues, 0);
        if (hangs) {
          expect(await tester.binding.handlePopRoute(), isTrue);
          await tick(tester, times: 12);
          await tester.tap(find.byKey(const ValueKey('open-quiz')));
          await tick(tester, times: 16);
          expect(find.text('quiz.mic_release_failed_hf'.tr()), findsOneWidget);
          expect(voice.capture.opens, 0);
          expect(voice.director.cues, 1);
          expect(voice.systemStops, 1);
          nativeStop.complete();
        }
        reject = false;
        await tester.pump();
        await tester.tap(repeat);
        await tick(tester, times: 12);
        expect(voice.capture.opens, 1);
        expect(voice.director.cues, 2);
        expect(voice.director.endCues, 0);
        expect(progressRepo.saved, isEmpty);
        voice.capture.session!.answer();
        await tick(tester, times: 3);
        expect(progressRepo.saved, hasLength(1));
        await unmountScreen(tester);
        await tester.pump(const Duration(seconds: 8));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('iOS silence retries hands-free only after native release', (
    tester,
  ) async {
    final release = Completer<void>();
    final voice = _VoiceHarness(systemRelease: release.future);
    SharedPreferences.setMockInitialValues({
      'settings_stt_engine_mode': 'system',
    });
    await pump(
      tester,
      mode: QuizMode.handsFree,
      words: [('chat', '고양이')],
      voice: voice,
      machineFactory: () => VoiceTurnMachine(clock: tester.binding.clock.now),
    );
    await tick(tester, times: 8);
    expect(voice.systemListens, 1);
    await voice.systemEvent('error', {
      'message': 'error_recognition',
      'iosErrorCode': 1110,
    });
    await tester.pump();
    expect(voice.systemStops, 1);
    await tester.pump(const Duration(milliseconds: 400));
    expect(voice.systemListens, 1);
    expect(progressRepo.saved, isEmpty);
    release.complete();
    await tick(tester, times: 16);
    expect(voice.systemListens, 2);
    expect(progressRepo.saved, isEmpty);
    expect(voice.director.incorrectCues, 0);
    await unmountScreen(tester);
    await tester.pump(const Duration(seconds: 8));
    expect(tester.takeException(), isNull);
  });

  testWidgets('hands-free deferred cards show their actual retry position', (
    tester,
  ) async {
    final voice = _VoiceHarness();
    await pump(
      tester,
      mode: QuizMode.handsFree,
      words: [('chat', '고양이'), ('chien', '개'), ('pomme', '사과')],
      voice: voice,
    );
    await tick(tester, times: 8);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfSkip)));
      await tick(tester, times: 8);
    }
    for (var i = 1; i <= 3; i++) {
      expect(
        find.text('quiz.review_tail'.tr(namedArgs: {'n': '$i', 'm': '3'})),
        findsOneWidget,
      );
      expect(find.text('v3.stack_last'.tr()), findsNothing);
      expect(
        progressRepo.saved,
        isEmpty,
        reason: 'deferring never grades a card',
      );
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfSkip)));
      await tick(tester, times: 8);
    }
    await unmountScreen(tester);
    await tester.pump(const Duration(seconds: 8));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'hands-free skip stays on the card until the microphone releases',
    (tester) async {
      final release = Completer<void>();
      final voice = _VoiceHarness(systemRelease: release.future);
      SharedPreferences.setMockInitialValues({
        'settings_stt_engine_mode': 'system',
      });
      await pump(
        tester,
        mode: QuizMode.handsFree,
        words: [('chat', '고양이'), ('chien', '개')],
        voice: voice,
      );
      await tick(tester, times: 8);
      final prompt = find.byType(StudyWord);
      final firstWord = tester.widget<StudyWord>(prompt).text;
      final skip = find.byKey(const ValueKey(WidgetKeys.hfSkip));
      await tester.tap(skip);
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(voice.systemStops, 1);
      expect(find.text('quiz.mic_release_failed_hf'.tr()), findsOneWidget);
      expect(tester.widget<StudyWord>(prompt).text, firstWord);
      expect(voice.director.cues, 1);
      expect(progressRepo.saved, isEmpty);

      await tester.tap(skip);
      await tester.pump();
      expect(voice.systemStops, 1);
      expect(tester.widget<StudyWord>(prompt).text, firstWord);
      release.complete();
      await tick(tester, times: 12);
      expect(tester.widget<StudyWord>(prompt).text, isNot(firstWord));
      expect(voice.systemListens, 2);
      expect(voice.director.cues, 2);
      expect(progressRepo.saved, isEmpty);
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
      expect(tester.takeException(), isNull);
    },
  );

  for (final hangs in [false, true]) {
    testWidgets(
      'unconfirmed audio stop keeps cue and mic idle (hangs: $hangs)',
      (tester) async {
        final release = Completer<void>();
        final audio = _AudioAwaitingRelease()
          ..pendingStop = hangs ? release.future : null
          ..refuseStop = !hangs;
        final voice = _VoiceHarness(
          promptAudio: audio,
          verifyAudioHandoff: true,
        );
        await pump(
          tester,
          mode: QuizMode.handsFree,
          words: [('chat', '고양이')],
          voice: voice,
        );
        await tick(tester, times: 8);
        expect(find.text('quiz.audio_release_failed_hf'.tr()), findsOneWidget);
        expect(audio.playing, isTrue);
        expect(audio.stops, 1);
        expect(voice.director.cues, 0);
        expect(voice.capture.opens, 0);
        expect(voice.systemListens, 0);

        final repeat = find.byKey(const ValueKey(WidgetKeys.hfRepeat));
        if (hangs) {
          await tester.tap(repeat);
          await tick(tester, times: 8);
          expect(audio.stops, 1);
          expect(voice.director.cues, 0);
          expect(voice.capture.opens, 0);
          release.complete();
          await tester.pump();
        } else {
          audio.refuseStop = false;
        }
        await tester.tap(repeat);
        await tick(tester, times: 10);
        expect(audio.playing, isFalse);
        expect(voice.director.cues, 1);
        expect(voice.capture.opens, 1);
        await unmountScreen(tester);
        await tester.pump(const Duration(seconds: 8));
      },
    );
  }

  // V1: the streak is the run of local study days of the local profile
  // (decision 3 of the local identity page); no server chain is read.
  testWidgets(
    'offline quiz completion keeps the streak warning off after restart',
    (tester) async {
      final learner = AppUser(
        id: 'u',
        email: 'u@example.test',
        username: 'u',
        createdAt: _now,
      );
      final user = StateProvider<AppUser?>((_) => learner);
      final reminders = _FakeNotifService();
      final today = DateTime.now();
      await pump(
        tester,
        mode: QuizMode.flashcard,
        words: [('chat', '고양이')],
        account: user,
        reminders: reminders,
        studyDays: [
          for (var back = 1; back <= 6; back++)
            DateTime(today.year, today.month, today.day - back),
        ],
      );
      expect(reminders.scheduledStreaks, [6]);
      expect(reminders.warningArmed, isTrue);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.cartesCard)));
      await tick(tester, times: 2);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.gradeKnew)));
      await tick(tester, times: 3);
      expect(reminders.cancelledStreaks, greaterThan(0));
      expect(reminders.warningArmed, isFalse);
      expect(
        await db.quizSessionDao.getSessionsByUser(learner.id),
        hasLength(1),
      );
      await unmountScreen(tester);

      final afterRestart = _FakeNotifService();
      final restarted = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          ...signedInFrom(user),
          notificationServiceProvider.overrideWithValue(afterRestart),
        ],
      );
      addTearDown(restarted.dispose);
      final restored = authenticatedRemindersProvider(const Locale('ko'));
      restarted.listen(restored, (_, _) {});
      await restarted.read(restored.future);
      expect(afterRestart.cancelledStreaks, 1);
      expect(afterRestart.warningArmed, isFalse);
      expect(afterRestart.scheduledStreaks, isEmpty);
    },
  );

  testWidgets('recognizer preflight precedes first and retry opening cues', (
    tester,
  ) async {
    final prepared = Completer<bool>();
    final retryConnectivity = Completer<List<String>>();
    var connectivityChecks = 0;
    final voice = _VoiceHarness(
      preparePhone: prepared,
      checkConnectivity: () =>
          ++connectivityChecks == 1 ? ['none'] : retryConnectivity.future,
    );
    final firstCue = voice.director.pendingCue = Completer<void>();
    await pump(
      tester,
      mode: QuizMode.handsFree,
      words: [('chat', '고양이')],
      voice: voice,
      machineFactory: () => VoiceTurnMachine(
        retryPacing: Duration.zero,
        ladderBeat: Duration.zero,
      ),
    );
    expect(voice.phonePrepares, 1);
    expect(connectivityChecks, 0);
    expect(voice.director.cues, 0);
    expect(voice.capture.opens, 0);

    prepared.complete(false);
    await tick(tester, times: 8);
    expect(voice.director.cues, 1);
    expect(voice.capture.opens, 0);
    firstCue.complete();
    await tester.pump();
    expect(voice.capture.opens, 1);

    await tester.pump(const Duration(seconds: 8));
    await tick(tester, times: 4);
    expect(connectivityChecks, 2);
    expect(voice.director.cues, 1);
    expect(voice.capture.opens, 1);
    final retryCue = voice.director.pendingCue = Completer<void>();
    retryConnectivity.complete(['none']);
    await tick(tester, times: 8);
    expect(voice.director.cues, 2);
    expect(voice.capture.opens, 1);
    retryCue.complete();
    await tester.pump();
    expect(voice.capture.opens, 2);
    await unmountScreen(tester);
    await tester.pump(const Duration(seconds: 8));
  });

  for (final listening in [false, true]) {
    testWidgets(
      'short scaled hands-free surface scrolls (listening: $listening)',
      (tester) async {
        final prepared = Completer<bool>();
        final voice = _VoiceHarness(preparePhone: prepared);
        await pump(
          tester,
          mode: QuizMode.handsFree,
          words: [('un long mot à lire avant de répondre', '고양이')],
          voice: voice,
        );
        tester.view.physicalSize = const Size(1704, 960);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        prepared.complete(false);
        await tester.pump();
        if (listening) {
          await tick(tester, times: 8);
          expect(voice.capture.opens, 1);
          expect(find.byType(SttStatusStrip), findsOneWidget);
        } else {
          expect(find.byKey(const ValueKey('hf_countdown')), findsOneWidget);
        }

        final surface = find.byKey(const ValueKey(WidgetKeys.quizPrompt));
        final scrollable = find.descendant(
          of: surface,
          matching: find.byType(Scrollable),
        );
        expect(
          tester.state<ScrollableState>(scrollable).position.maxScrollExtent,
          greaterThan(0),
        );
        expect(
          find.descendant(
            of: surface,
            matching: find.text('v3.scroll_hint'.tr()),
          ),
          findsOneWidget,
        );
        for (final key in [
          WidgetKeys.hfRepeat,
          WidgetKeys.hfPause,
          WidgetKeys.hfSkip,
        ]) {
          final control = find.byKey(ValueKey(key));
          await tester.ensureVisible(control);
          await tester.pump();
          expect(control.hitTestable(), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
        await unmountScreen(tester);
        await tester.pump(const Duration(seconds: 8));
      },
    );
  }

  testWidgets('Enter resumes an automatic hands-free pause', (tester) async {
    final voice = _VoiceHarness();
    voice.capture.canOpen = false;
    await pump(
      tester,
      mode: QuizMode.handsFree,
      words: [('chat', '고양이'), ('chien', '개')],
      voice: voice,
      machineFactory: () =>
          VoiceTurnMachine(maxListenAttempts: 1, silentCardsBeforePause: 1),
    );
    await tick(tester, times: 10);
    expect(find.text('quiz.hf_paused_silence'.tr()), findsOneWidget);
    expect(find.byKey(const ValueKey(WidgetKeys.hfResume)), findsOneWidget);
    for (final key in [
      WidgetKeys.hfRepeat,
      WidgetKeys.hfPause,
      WidgetKeys.hfSkip,
    ]) {
      expect(find.byKey(ValueKey(key)), findsNothing);
    }
    voice.capture.canOpen = true;
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tick(tester, times: 8);
    expect(find.byKey(const ValueKey(WidgetKeys.hfResume)), findsNothing);
    expect(find.byKey(const ValueKey(WidgetKeys.hfPause)), findsOneWidget);
    expect(voice.capture.opens, 2);
    await unmountScreen(tester);
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('the first listen uses the restored recognizer mode', (
    tester,
  ) async {
    final delayed = _DelayedSttMode();
    final voice = _VoiceHarness();
    await pump(
      tester,
      mode: QuizMode.handsFree,
      words: [('chat', '고양이')],
      voice: voice,
      sttMode: delayed,
    );
    await tick(tester, times: 8);
    expect(voice.director.cues, 0);
    expect(voice.phonePrepares, 0);
    expect(voice.capture.opens, 0);
    delayed.preference.complete(SttEngineMode.system);
    await tick(tester, times: 8);
    expect(voice.director.cues, 1);
    expect(voice.systemListens, 1);
    expect(voice.phonePrepares, 0);
    expect(voice.capture.opens, 0);
    await voice.systemEvent('status', const {'status': 'done'});
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 3600)),
    );
    await tester.pump(const Duration(seconds: 4));
    await tick(tester, times: 8);
    expect(voice.systemListens, 2, reason: 'retry reuses the prepared mode');
    expect(voice.capture.opens, 0);
    await unmountScreen(tester);
    await tester.pump(const Duration(seconds: 12));
  });

  for (final timesOut in [false, true]) {
    testWidgets('grammar TTS failure permits a retry (timeout: $timesOut)', (
      tester,
    ) async {
      final audio = _BlockingPromptAudio();
      final voice = _VoiceHarness(promptAudio: audio);
      await pump(
        tester,
        mode: QuizMode.handsFree,
        words: [],
        grammar: true,
        cardLimit: 1,
        voice: voice,
      );
      expect(find.textContaining('은/는'), findsOneWidget);
      if (timesOut) {
        await tester.pump(const Duration(seconds: 60));
      } else {
        audio.utterances.single.$3.completeError(StateError('TTS failed'));
        await tester.pump();
      }
      await tick(tester, times: 2);
      expect(find.text('quiz.grammar_prompt_failed'.tr()), findsOneWidget);
      expect(audio.stops, 1);
      expect(voice.director.cues, 0);
      expect(voice.capture.opens, 0);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfRepeat)));
      await tester.pump();
      expect(audio.utterances, hasLength(2));
      audio.utterances.last.$3.complete();
      await tester.pump();
      audio.utterances.last.$3.complete();
      await tick(tester, times: 8);
      expect(voice.director.cues, 1);
      expect(voice.capture.opens, 1);
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 12));
    });
  }

  for (final rejectedOperation in ['setLanguage', 'speak']) {
    testWidgets(
      'native $rejectedOperation rejection keeps grammar mic closed',
      (tester) async {
        const channel = MethodChannel('flutter_tts');
        final messenger = tester.binding.defaultBinaryMessenger;
        var reject = true;
        messenger.setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'getEngines') return <Object>[];
          return reject && call.method == rejectedOperation ? 0 : 1;
        });
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
        final tts = FlutterTtsService();
        final voice = _VoiceHarness(
          promptAudio: AudioPlayerService(
            usePremium: false,
            filePlayer: _SilentFilePlayer(),
            tts: tts,
          ),
        );
        await pump(
          tester,
          mode: QuizMode.handsFree,
          words: [],
          grammar: true,
          cardLimit: 1,
          voice: voice,
        );
        expect(find.text('quiz.grammar_prompt_failed'.tr()), findsOneWidget);
        expect(voice.director.cues, 0);
        expect(voice.capture.opens, 0);
        reject = false;
        await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfRepeat)));
        await tick(tester, times: 10);
        expect(voice.director.cues, 1);
        expect(voice.capture.opens, 1);
        await unmountScreen(tester);
        await tester.pump(const Duration(seconds: 8));
      },
    );
  }

  testWidgets('grammar Repeat recovers from a missing setLanguage reply', (
    tester,
  ) async {
    const channel = MethodChannel('flutter_tts');
    final messenger = tester.binding.defaultBinaryMessenger;
    final missingReply = Completer<void>();
    final spokenLocales = <String>[];
    var configuredLocale = '';
    var languageCalls = 0;
    var stopCalls = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'getEngines':
          return <Object>[];
        case 'setLanguage':
          configuredLocale = call.arguments as String;
          if (++languageCalls == 1) await missingReply.future;
        case 'speak':
          spokenLocales.add(configuredLocale);
        case 'stop':
          stopCalls++;
      }
      return 1;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final tts = FlutterTtsService();
    final voice = _VoiceHarness(
      promptAudio: AudioPlayerService(
        usePremium: false,
        filePlayer: _SilentFilePlayer(),
        tts: tts,
      ),
    );
    await pump(
      tester,
      mode: QuizMode.handsFree,
      words: [],
      grammar: true,
      cardLimit: 1,
      voice: voice,
    );
    expect(languageCalls, 1);
    final instructionLocale = configuredLocale;
    await tester.pump(const Duration(seconds: 60));
    await tester.pump();
    expect(find.text('quiz.grammar_prompt_failed'.tr()), findsOneWidget);
    expect(stopCalls, 1);
    expect(voice.director.cues, 0);
    expect(voice.capture.opens, 0);
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfRepeat)));
    await tick(tester, times: 10);
    expect(spokenLocales, [instructionLocale, 'ko-KR']);
    expect(voice.director.cues, 1);
    expect(voice.capture.opens, 1);
    missingReply.complete();
    await tester.pump();
    expect(languageCalls, 3);
    expect(spokenLocales, [instructionLocale, 'ko-KR']);
    expect(configuredLocale, 'ko-KR');
    await unmountScreen(tester);
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('warm import hides the hands-free quiz until its detail closes', (
    tester,
  ) async {
    final voice = _VoiceHarness();
    final decoding = voice.whisper.pendingDecode = Completer<String?>();
    final sharedList = _PendingImportRemote();
    final account = StateProvider<AppUser?>((_) => _importAccount());
    await pump(
      tester,
      mode: QuizMode.handsFree,
      words: [('chat', '고양이')],
      voice: voice,
      account: account,
      importRemote: sharedList,
    );
    await tick(tester, times: 8);
    expect(voice.capture.opens, 1);
    final oldCapture = voice.capture.session!;
    oldCapture.answer();
    await tester.pump();
    expect(voice.whisper.decodes, 1);
    final router = GoRouter.of(tester.element(find.byType(QuizScreen)));
    unawaited(router.push('/import?token=warm-link'));
    await tick(tester, times: 3);
    expect(find.byType(ImportFromLinkScreen), findsOneWidget);
    expect(find.byType(QuizScreen, skipOffstage: false), findsOneWidget);
    expect(oldCapture.closed, isTrue);
    decoding.complete('고양이');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tick(tester, times: 8);
    expect(progressRepo.saved, isEmpty);
    expect(voice.capture.opens, 1);

    sharedList.pending.complete(_sharedImport);
    await tick(tester, times: 8);
    expect(find.byType(ListDetailScreen), findsOneWidget);
    expect(voice.capture.opens, 1);
    expect(voice.director.cues, 1);
    expect(progressRepo.saved, isEmpty);
    router.pop();
    await tick(tester, times: 11);
    expect(find.byType(QuizScreen), findsOneWidget);
    expect(voice.capture.opens, 2);
    expect(voice.director.cues, 2);
    voice.capture.session!.answer();
    await tick(tester, times: 6);
    expect(progressRepo.saved.single.timesCorrect, 1);
    await unmountScreen(tester);
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets(
    'a quiz opened by imported list detail keeps the covered quiz intact',
    (tester) async {
      final voice = _VoiceHarness();
      final sharedList = _PendingImportRemote();
      await pump(
        tester,
        mode: QuizMode.handsFree,
        words: [('chat', '고양이'), ('félin', '고양이')],
        voice: voice,
        account: StateProvider<AppUser?>((_) => _importAccount()),
        importRemote: sharedList,
      );
      await tick(tester, times: 8);
      voice.capture.session!.answer();
      await tick(tester, times: 7);
      expect(find.text('félin'), findsOneWidget);
      expect(progressRepo.saved.single.timesCorrect, 1);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfPause)));
      await tester.pump();

      final router = GoRouter.of(tester.element(find.byType(QuizScreen)));
      unawaited(router.push('/import?token=warm-link'));
      await tick(tester, times: 3);
      sharedList.pending.complete(_sharedImport);
      await tick(tester, times: 6);
      expect(find.byType(ListDetailScreen), findsOneWidget);
      // The list opens in the last mode used: another one, here.
      await ProviderScope.containerOf(
        tester.element(find.byType(ListDetailScreen)),
      ).read(sessionChoicesProvider.notifier).rememberMode(QuizMode.flashcard);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.listStudy)));
      await tick(tester, times: 6);
      expect(find.byType(QuizScreen, skipOffstage: false), findsNWidgets(2));
      expect(find.byKey(const ValueKey(WidgetKeys.cartesCard)), findsOneWidget);
      expect(
        find.text('merci').evaluate().isNotEmpty ||
            find.text('감사합니다').evaluate().isNotEmpty,
        isTrue,
      );
      expect(voice.capture.opens, 1);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tick(tester, times: 4);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.listDetailBack)));
      await tick(tester, times: 4);

      expect(find.byKey(const ValueKey(WidgetKeys.hfResume)), findsOneWidget);
      expect(voice.capture.opens, 1);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfResume)));
      await tick(tester, times: 8);
      expect(find.text('félin'), findsOneWidget);
      expect(voice.capture.opens, 2);
      voice.capture.session!.answer();
      await tick(tester, times: 7);
      expect(find.text('2 / 2 corrects'), findsOneWidget);
      expect(progressRepo.saved, hasLength(2));
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    },
  );

  testWidgets('a quiz close waits for the route above it to dismiss', (
    tester,
  ) async {
    final voice = _VoiceHarness();
    final sharedList = _PendingImportRemote();
    await pump(
      tester,
      mode: QuizMode.handsFree,
      words: [('chat', '고양이')],
      voice: voice,
      account: StateProvider<AppUser?>((_) => _importAccount()),
      importRemote: sharedList,
    );
    await tick(tester, times: 8);
    final router = GoRouter.of(tester.element(find.byType(QuizScreen)));
    final stopping = voice.director.pendingStop = Completer<void>();
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pump();
    expect(voice.director.stops, 1);
    unawaited(router.push('/import?token=warm-link'));
    await tick(tester, times: 3);

    stopping.complete();
    await tick(tester, times: 3);
    expect(find.byType(ImportFromLinkScreen), findsOneWidget);
    expect(find.byType(QuizScreen, skipOffstage: false), findsOneWidget);

    sharedList.pending.complete(_sharedImport);
    await tick(tester, times: 6);
    expect(find.byType(ListDetailScreen), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.listDetailBack)));
    await tick(tester, times: 5);
    expect(find.byType(QuizScreen, skipOffstage: false), findsNothing);
    expect(find.byKey(const ValueKey('open-quiz')), findsOneWidget);
    expect(voice.capture.opens, 1);
    await unmountScreen(tester);
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets(
    'a covered quiz loading cards cannot stop the visible System mic',
    (tester) async {
      final voice = _VoiceHarness();
      final firstLoad = Completer<void>();
      final sharedList = _PendingImportRemote();
      SharedPreferences.setMockInitialValues({
        'settings_stt_engine_mode': 'system',
      });
      await pump(
        tester,
        mode: QuizMode.handsFree,
        words: [('chat', '고양이')],
        voice: voice,
        account: StateProvider<AppUser?>((_) => _importAccount()),
        importRemote: sharedList,
        pendingInitialLoad: firstLoad.future,
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      final router = GoRouter.of(tester.element(find.byType(QuizScreen)));
      unawaited(router.push('/import?token=warm-link'));
      await tick(tester, times: 3);
      sharedList.pending.complete(_sharedImport);
      await tick(tester, times: 6);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.listDetailMenu)));
      await tick(tester, times: 4);
      await tester.tap(
        find.byKey(const ValueKey(WidgetKeys.listDetailHandsFree)),
      );
      await tick(tester, times: 12);
      expect(find.byType(QuizScreen, skipOffstage: false), findsNWidgets(2));
      expect(voice.systemListens, 1);
      expect(voice.systemStops, 0);
      final answer = find.text('merci').evaluate().isNotEmpty
          ? '감사합니다'
          : 'merci';

      firstLoad.complete();
      await tick(tester, times: 2);
      expect(
        find.descendant(
          of: find.byType(QuizScreen, skipOffstage: false),
          matching: find.byType(CircularProgressIndicator, skipOffstage: false),
          skipOffstage: false,
        ),
        findsNothing,
      );
      expect(voice.systemListens, 1);
      expect(voice.systemStops, 0);

      await voice.systemFinalResult(answer);
      await tester.pump();
      expect(
        find.byKey(const ValueKey(WidgetKeys.feedbackCorrect)),
        findsOneWidget,
      );
      expect(progressRepo.saved.single.timesCorrect, 1);
      expect(voice.systemStops, 1);
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    },
  );

  testWidgets(
    'a hands-free verdict advances once after background and resume',
    (tester) async {
      final voice = _VoiceHarness();
      await pump(
        tester,
        mode: QuizMode.handsFree,
        words: [('chat', '고양이'), ('chien', '개')],
        voice: voice,
      );
      await tick(tester, times: 8);
      expect(voice.capture.opens, 1);
      voice.capture.session!.answer();
      await tester.pump();
      expect(voice.whisper.decodes, 1);
      expect(voice.systemListens, 0);
      expect(
        find.byKey(const ValueKey(WidgetKeys.feedbackCorrect)),
        findsOneWidget,
      );

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tick(tester, times: 6);
      expect(progressRepo.saved, hasLength(1));
      expect(voice.capture.opens, 1);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tick(tester, times: 4);
      expect(
        find.byKey(const ValueKey(WidgetKeys.feedbackCorrect)),
        findsNothing,
      );
      expect(find.text('chien'), findsOneWidget);
      expect(progressRepo.saved, hasLength(1));
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 3));
    },
  );

  testWidgets('leaving during asynchronous STT preparation never opens a mic', (
    tester,
  ) async {
    final prepared = Completer<bool>();
    final voice = _VoiceHarness(preparePhone: prepared);
    await pump(
      tester,
      mode: QuizMode.handsFree,
      words: [('chat', '고양이')],
      voice: voice,
    );
    await tick(tester, times: 8);
    expect(voice.phonePrepares, 1);
    expect(voice.director.cues, 0);
    expect(voice.capture.opens, 0);

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tick(tester, times: 3);
    expect(navigatedTo, '/home');
    prepared.complete(true);
    await tester.pump(const Duration(seconds: 3));
    expect(voice.capture.opens, 0);
    expect(voice.systemListens, 0);
    expect(voice.director.cues, 0);
    expect(tester.takeException(), isNull);
  });

  // Catalogue sections 12 and 13: what the learner sees after a spoken
  // verdict, through the real listening path (phone recognizer channel, turn
  // machine, GradeCorrect / GradeWrong), and the rating written to the
  // review log of the in-memory database.
  final signedIn = StateProvider<AppUser?>(
    (_) => AppUser(
      id: 'u',
      email: 'u@example.com',
      username: 'u',
      createdAt: _now,
    ),
  );
  Future<(bool, String, String)> storedRating(WidgetTester tester) async {
    final events = await tester.runAsync(
      () => db.reviewEventDao.getByUser('u'),
    );
    final event = events!.single;
    return (event.correct, event.rating, event.mode);
  }

  group('hands-free verdicts', () {
    Future<(_VoiceHarness, _NoopAudio)> answer(
      WidgetTester tester,
      String heard,
    ) async {
      final audio = _NoopAudio();
      final voice = _VoiceHarness(promptAudio: audio);
      SharedPreferences.setMockInitialValues({
        'settings_stt_engine_mode': 'system',
      });
      await pump(
        tester,
        mode: QuizMode.handsFree,
        words: [('chat', '고양이'), ('chien', '개')],
        voice: voice,
        account: signedIn,
        machineFactory: () => VoiceTurnMachine(clock: tester.binding.clock.now),
      );
      await tick(tester, times: 8);
      expect(voice.systemListens, 1);
      expect(audio.spoken, ['chat']);
      await voice.systemFinalResult(heard);
      await voice.systemEvent('status', {'status': 'done'});
      await tick(tester);
      return (voice, audio);
    }

    for (final (heard, icon, texts) in [
      ('고양이', Icons.check_rounded, ['quiz.feedback_correct']),
      ('강아지', Icons.close_rounded, ['quiz.feedback_wrong', '고양이']),
    ]) {
      testWidgets('a hands-free verdict is centred on the screen ($heard)', (
        tester,
      ) async {
        await answer(tester, heard);
        final middle = tester.getCenter(find.byType(QuizScreen)).dx;
        final verdict = find.byType(StudyVerdict);
        Finder shown(Finder part) =>
            find.descendant(of: verdict, matching: part);
        expect(
          tester.getCenter(shown(find.byIcon(icon))).dx,
          closeTo(middle, 1),
        );
        for (final text in texts) {
          expect(
            tester.getCenter(shown(find.text(text.tr()))).dx,
            closeTo(middle, 1),
            reason: text,
          );
        }
        await unmountScreen(tester);
        await tester.pump(const Duration(seconds: 8));
      });
    }

    testWidgets('a right spoken answer shows JUSTE and is not read back', (
      tester,
    ) async {
      final (_, audio) = await answer(tester, '고양이');
      final screen = find.byKey(const ValueKey(WidgetKeys.feedbackCorrect));
      expect(screen, findsOneWidget);
      expect(
        find.descendant(
          of: screen,
          matching: find.text('quiz.feedback_correct'.tr()),
        ),
        findsOneWidget,
      );
      expect(progressRepo.saved.single.timesCorrect, 1);
      expect(await storedRating(tester), (true, 'good', 'handsFree'));
      // The next card is read straight after: the answer never was.
      for (var i = 0; i < 20 && audio.spoken.length < 2; i++) {
        await tick(tester);
      }
      expect(audio.spoken, ['chat', 'chien']);
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    });

    testWidgets('a wrong spoken answer reads the right one aloud and is '
        'graded a miss', (tester) async {
      final (_, audio) = await answer(tester, '강아지');
      expect(
        find.byKey(const ValueKey(WidgetKeys.feedbackWrong)),
        findsOneWidget,
      );
      expect(progressRepo.saved.single.timesCorrect, 0);
      expect(await storedRating(tester), (false, 'again', 'handsFree'));
      for (var i = 0; i < 8 && audio.spoken.length < 2; i++) {
        await tick(tester);
      }
      expect(audio.spoken, ['chat', '고양이']);
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    });

    testWidgets('an unsure wrong answer says it was not understood and '
        'listens again', (tester) async {
      // 고야 scores 0.67 against 고양이: close, but below the tolerance.
      final (voice, audio) = await answer(tester, '고야');
      expect(
        find.byKey(const ValueKey(WidgetKeys.feedbackWrong)),
        findsNothing,
      );
      expect(find.textContaining('quiz.hf_misheard'.tr()), findsOneWidget);
      expect(progressRepo.saved, isEmpty);
      for (var i = 0; i < 40 && voice.systemListens == 1; i++) {
        await tick(tester);
      }
      expect(voice.systemListens, 2);
      await tick(tester, times: 2);
      await voice.systemFinalResult('고양이');
      await voice.systemEvent('status', {'status': 'done'});
      await tick(tester);
      expect(
        find.byKey(const ValueKey(WidgetKeys.feedbackCorrect)),
        findsOneWidget,
      );
      expect(await storedRating(tester), (true, 'good', 'handsFree'));
      expect(audio.spoken.first, 'chat');
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    });
  });

  group('voice verdicts', () {
    for (final (heard, verdict, label) in [
      ('고양이', WidgetKeys.feedbackCorrect, 'quiz.feedback_correct'),
      ('강아지', WidgetKeys.feedbackWrong, 'quiz.feedback_wrong'),
    ]) {
      testWidgets('saying $heard shows its verdict screen with the answer', (
        tester,
      ) async {
        final voice = _VoiceHarness();
        SharedPreferences.setMockInitialValues({
          'settings_stt_engine_mode': 'system',
        });
        await pump(
          tester,
          mode: QuizMode.voice,
          words: [('chat', '고양이'), ('chien', '개')],
          voice: voice,
          account: signedIn,
        );
        await tester.tap(find.byKey(const ValueKey(WidgetKeys.micButton)));
        await tick(tester, times: 2);
        expect(voice.systemListens, 1);
        await voice.systemFinalResult(heard);
        await voice.systemEvent('status', {'status': 'done'});
        await tick(tester, times: 2);
        final screen = find.byKey(ValueKey(verdict));
        expect(screen, findsOneWidget);
        expect(
          find.descendant(of: screen, matching: find.text(label.tr())),
          findsOneWidget,
        );
        // The right answer is shown under the verdict.
        expect(
          find.descendant(of: screen, matching: find.text('고양이')),
          findsOneWidget,
        );
        final right = verdict == WidgetKeys.feedbackCorrect;
        expect(progressRepo.saved.single.timesCorrect, right ? 1 : 0);
        expect(await storedRating(tester), (
          right,
          right ? 'good' : 'again',
          'voice',
        ));
        await unmountScreen(tester);
        await tester.pump(const Duration(seconds: 8));
      });
    }
  });

  group('another known Korean word said for the answer (VOICE-21)', () {
    Future<_VoiceHarness> asking(
      WidgetTester tester,
      QuizMode mode,
      List<(String, String)> words,
    ) async {
      final voice = _VoiceHarness();
      SharedPreferences.setMockInitialValues({
        'settings_stt_engine_mode': 'system',
      });
      await pump(
        tester,
        mode: mode,
        words: words,
        cardLimit: 1,
        voice: voice,
        account: signedIn,
        machineFactory: () => VoiceTurnMachine(clock: tester.binding.clock.now),
      );
      if (mode == QuizMode.voice) {
        await tester.tap(find.byKey(const ValueKey(WidgetKeys.micButton)));
      }
      await tick(tester, times: mode == QuizMode.voice ? 2 : 8);
      expect(voice.systemListens, 1);
      return voice;
    }

    Future<void> say(
      WidgetTester tester,
      _VoiceHarness voice,
      String heard,
    ) async {
      await voice.systemFinalResult(heard);
      await voice.systemEvent('status', {'status': 'done'});
      await tick(tester, times: 2);
    }

    for (final (name, words, heard, accepted) in [
      ('of the catalogue', [('acheter', '사다')], '가다', false),
      ('of a list', [('acheter', '사다'), ('mot', '사더')], '사더', false),
      ('unknown to the app', [('acheter', '사다')], '사더', true),
      (
        'with the same question',
        [('acheter', '사다'), ('Acheter', '사더')],
        '사더',
        true,
      ),
    ]) {
      testWidgets('voice: a close word $name is '
          '${accepted ? 'accepted' : 'refused'}', (tester) async {
        final voice = await asking(tester, QuizMode.voice, words);
        await say(tester, voice, heard);
        final verdict = find.byKey(
          ValueKey(
            accepted ? WidgetKeys.feedbackCorrect : WidgetKeys.feedbackWrong,
          ),
        );
        expect(verdict, findsOneWidget);
        expect(
          find.descendant(of: verdict, matching: find.text('사다')),
          findsOneWidget,
        );
        expect(await storedRating(tester), (
          accepted,
          accepted ? 'good' : 'again',
          'voice',
        ));
        await unmountScreen(tester);
        await tester.pump(const Duration(seconds: 8));
      });
    }

    testWidgets('a skipped card refuses it too when it comes back', (
      tester,
    ) async {
      final voice = await asking(tester, QuizMode.handsFree, [
        ('acheter', '사다'),
      ]);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfSkip)));
      for (var i = 0; i < 40 && voice.systemListens == 1; i++) {
        await tick(tester);
      }
      expect(voice.systemListens, 2);
      await tick(tester, times: 2);
      await say(tester, voice, '가다');
      expect(
        find.byKey(const ValueKey(WidgetKeys.feedbackCorrect)),
        findsNothing,
      );
      expect(find.textContaining('quiz.hf_misheard'.tr()), findsOneWidget);
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    });

    testWidgets('hands-free asks to say it again, then grades a miss', (
      tester,
    ) async {
      final voice = await asking(tester, QuizMode.handsFree, [
        ('acheter', '사다'),
      ]);
      for (var attempt = 1; attempt < 3; attempt++) {
        await say(tester, voice, '가다');
        expect(find.textContaining('quiz.hf_misheard'.tr()), findsOneWidget);
        expect(progressRepo.saved, isEmpty);
        for (var i = 0; i < 40 && voice.systemListens == attempt; i++) {
          await tick(tester);
        }
        expect(voice.systemListens, attempt + 1);
        await tick(tester, times: 2);
      }
      await say(tester, voice, '가다');
      expect(
        find.byKey(const ValueKey(WidgetKeys.feedbackWrong)),
        findsOneWidget,
      );
      expect(await storedRating(tester), (false, 'again', 'handsFree'));
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    });
  });

  group('hands-free session', () {
    for (final (direction, asked, answers) in [
      (
        QuizDirectionChoice.frToKo,
        'fr',
        {'chat': '고양이', 'chien': '개', 'eau': '물'},
      ),
      (
        QuizDirectionChoice.koToFr,
        'ko',
        {'고양이': 'chat', '개': 'chien', '물': 'eau'},
      ),
    ]) {
      testWidgets('a whole hands-free session runs to its summary without a '
          'touch, each word read in its language (${direction.name})', (
        tester,
      ) async {
        final audio = _NoopAudio();
        final voice = _VoiceHarness(promptAudio: audio);
        SharedPreferences.setMockInitialValues({
          'settings_stt_engine_mode': 'system',
        });
        await pump(
          tester,
          mode: QuizMode.handsFree,
          words: [('chat', '고양이'), ('chien', '개'), ('eau', '물')],
          voice: voice,
          direction: direction,
          machineFactory: () =>
              VoiceTurnMachine(clock: tester.binding.clock.now),
        );
        for (var card = 0; card < answers.length; card++) {
          for (var i = 0; i < 40 && voice.systemListens == card; i++) {
            await tick(tester);
          }
          expect(voice.systemListens, card + 1);
          await tick(tester, times: 2);
          // The card just read is the one being answered.
          await voice.systemFinalResult(answers[audio.spoken.last]!);
          await voice.systemEvent('status', {'status': 'done'});
          await tick(tester);
        }
        final summary = find.byKey(const ValueKey(WidgetKeys.summary));
        for (var i = 0; i < 40 && summary.evaluate().isEmpty; i++) {
          await tick(tester);
        }
        expect(summary, findsOneWidget);
        // HF-02: every word was read once, in the language it is written in.
        expect(audio.spoken, unorderedEquals(answers.keys));
        expect(audio.spokenLanguages, [asked, asked, asked]);
        expect(progressRepo.saved.map((p) => p.timesCorrect), [1, 1, 1]);
        await unmountScreen(tester);
        await tester.pump(const Duration(seconds: 8));
      });
    }
  });

  group('hands-free silence', () {
    testWidgets('silence retries with essai n/3, skips ungraded, then pauses', (
      tester,
    ) async {
      final audio = _NoopAudio();
      final voice = _VoiceHarness(promptAudio: audio);
      SharedPreferences.setMockInitialValues({
        'settings_stt_engine_mode': 'system',
      });
      await pump(
        tester,
        mode: QuizMode.handsFree,
        words: [('chat', '고양이'), ('chien', '개')],
        voice: voice,
        machineFactory: () => VoiceTurnMachine(clock: tester.binding.clock.now),
      );
      // The cue is drawn in capitals.
      String retry(int attempt) => 'quiz.hf_not_heard_retry'.tr(
        namedArgs: {'attempt': '$attempt', 'total': '3'},
      );
      // Waits for the next listen to open, then lets it settle (MicOpened on
      // the turn machine) before the recognizer reports anything: a real
      // recognizer cannot answer before it has started.
      Future<void> nextListen(int previous) async {
        for (var i = 0; i < 40 && voice.systemListens == previous; i++) {
          await tick(tester);
        }
        expect(voice.systemListens, previous + 1);
        await tick(tester, times: 2);
      }

      Future<void> silence() async {
        await voice.systemEvent('error', {'message': 'error_no_match'});
        await tick(tester);
      }

      Future<void> silenceThenNextListen() async {
        final listens = voice.systemListens;
        await silence();
        await nextListen(listens);
      }

      await nextListen(0);
      // HF-09: each silent attempt says which attempt comes next.
      await silence();
      expect(find.text(retry(2)), findsOneWidget);
      await nextListen(1);
      await silence();
      expect(find.text(retry(3)), findsOneWidget);
      await nextListen(2);

      // HF-10: the last silent attempt moves on without grading the card.
      await silenceThenNextListen();
      expect(audio.spoken, ['chat', 'chien']);
      expect(progressRepo.saved, isEmpty);
      expect(voice.director.incorrectCues, 0);

      // HF-12: a second silent card in a row pauses the session.
      await silenceThenNextListen();
      await silenceThenNextListen();
      await silence();
      await tick(tester, times: 3);
      expect(find.text('quiz.hf_paused_silence'.tr()), findsOneWidget);
      final listens = voice.systemListens;
      await tick(tester, times: 20);
      expect(voice.systemListens, listens);
      expect(progressRepo.saved, isEmpty);
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    });
  });

  // SETG-09: the listening time chosen in the settings is the time the
  // microphone stays open for an answer.
  group('hands-free listening time', () {
    for (final seconds in [4, 12]) {
      testWidgets('a listening time of $seconds s keeps the microphone open '
          'that long', (tester) async {
        final audio = _NoopAudio();
        final voice = _VoiceHarness(promptAudio: audio);
        SharedPreferences.setMockInitialValues({
          'settings_stt_engine_mode': 'system',
        });
        await pump(
          tester,
          mode: QuizMode.handsFree,
          words: [('chat', '고양이'), ('chien', '개')],
          voice: voice,
          audioSettings: _ChosenListenTime(seconds),
          machineFactory: () =>
              VoiceTurnMachine(clock: tester.binding.clock.now),
        );
        for (var i = 0; i < 40 && voice.systemListens == 0; i++) {
          await tick(tester);
        }
        expect(voice.systemListens, 1);
        // The learner says nothing: the microphone is still open half a
        // second before the chosen time…
        for (var ms = 0; ms < seconds * 1000 - 500; ms += 100) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(voice.systemStops, 0);
        // …and closed by half a second after it.
        for (var ms = 0; ms < 1000; ms += 100) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(voice.systemStops, 1);
        await unmountScreen(tester);
        await tester.pump(const Duration(seconds: 8));
      });
    }
  });

  group('hands-free controls while listening', () {
    Future<(_VoiceHarness, _NoopAudio)> listening(
      WidgetTester tester, {
      StateProvider<AppUser?>? account,
    }) async {
      final audio = _NoopAudio();
      final voice = _VoiceHarness(promptAudio: audio);
      SharedPreferences.setMockInitialValues({
        'settings_stt_engine_mode': 'system',
      });
      await pump(
        tester,
        mode: QuizMode.handsFree,
        words: [('chat', '고양이'), ('chien', '개')],
        voice: voice,
        account: account,
        machineFactory: () => VoiceTurnMachine(clock: tester.binding.clock.now),
      );
      await tick(tester, times: 8);
      expect(voice.systemListens, 1);
      expect(voice.systemStops, 0);
      return (voice, audio);
    }

    testWidgets('once the phone no longer hears the learner, the answer is '
        'analysed until the verdict', (tester) async {
      final (voice, _) = await listening(tester);
      expect(find.text('quiz.hf_analyzing'.tr()), findsNothing);
      await voice.systemEvent('status', {'status': 'notListening'});
      await tick(tester);
      expect(find.text('quiz.hf_analyzing'.tr()), findsOneWidget);
      await voice.systemFinalResult('고양이');
      await tick(tester, times: 2);
      expect(find.text('quiz.hf_analyzing'.tr()), findsNothing);
      expect(find.text('quiz.feedback_correct'.tr()), findsOneWidget);
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    });

    testWidgets('Pause stops the open microphone and nothing relaunches it', (
      tester,
    ) async {
      final (voice, _) = await listening(tester);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfPause)));
      await tick(tester, times: 2);
      expect(voice.systemStops, 1);
      expect(find.text('quiz.hf_paused'.tr()), findsOneWidget);
      expect(find.byKey(const ValueKey(WidgetKeys.hfPause)), findsNothing);
      // 5 s on the test clock, past the machine's 3.5 s retry pacing.
      await tick(tester, times: 20);
      expect(voice.systemListens, 1);
      expect(voice.director.cues, 1);
      expect(progressRepo.saved, isEmpty);
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    });

    testWidgets(
      'quitting a paused session leaves as the cross: the answers are '
      'kept, not the session',
      (tester) async {
        final (voice, _) = await listening(tester, account: signedIn);
        await voice.systemFinalResult('고양이');
        await voice.systemEvent('status', {'status': 'done'});
        for (var i = 0; i < 20 && voice.systemListens < 2; i++) {
          await tick(tester);
        }
        expect(find.text('chien'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfPause)));
        await tick(tester, times: 2);
        expect(find.text('quiz.hf_answers_kept'.tr()), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfQuit)));
        await tick(tester, times: 4);
        expect(find.byType(QuizScreen), findsNothing);
        expect(progressRepo.saved.single.timesCorrect, 1);
        expect(
          await tester.runAsync(() => db.quizSessionDao.getSessionsByUser('u')),
          isEmpty,
        );
        expect(voice.systemListens, 2);
        await unmountScreen(tester);
        await tester.pump(const Duration(seconds: 8));
      },
    );

    testWidgets('a pause without any answer does not say that some are kept', (
      tester,
    ) async {
      await listening(tester);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfPause)));
      await tick(tester, times: 2);
      expect(find.text('quiz.hf_paused'.tr()), findsOneWidget);
      expect(find.text('quiz.hf_answers_kept'.tr()), findsNothing);
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    });

    /// What Android says of the phone (PhoneCallMonitor.kt).
    Future<void> phoneCall(WidgetTester tester, {required bool active}) async {
      const codec = StandardMethodCodec();
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'ponderin/phone_call',
        codec.encodeMethodCall(MethodCall('changed', active)),
        null,
      );
      await tick(tester, times: 2);
    }

    testWidgets('a ringing phone closes the microphone and the card is read '
        'again after the call', (tester) async {
      final (voice, audio) = await listening(tester);
      await phoneCall(tester, active: true);
      expect(voice.systemStops, 1);
      expect(find.text('quiz.hf_paused'.tr()), findsOneWidget);
      // 5 s on the test clock, past the machine's 3.5 s retry pacing.
      await tick(tester, times: 20);
      expect(voice.systemListens, 1);
      expect(audio.spoken, ['chat']);

      await phoneCall(tester, active: false);
      for (var i = 0; i < 20 && voice.systemListens < 2; i++) {
        await tick(tester);
      }
      expect(voice.systemListens, 2);
      expect(audio.spoken, ['chat', 'chat']);
      expect(find.text('quiz.hf_paused'.tr()), findsNothing);
      expect(progressRepo.saved, isEmpty);
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    });

    testWidgets('the end of a call does not resume a session paused by hand', (
      tester,
    ) async {
      final (voice, _) = await listening(tester);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfPause)));
      await tick(tester, times: 2);
      await phoneCall(tester, active: true);
      await phoneCall(tester, active: false);
      await tick(tester, times: 20);
      expect(voice.systemListens, 1);
      expect(find.byKey(const ValueKey(WidgetKeys.hfResume)), findsOneWidget);
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    });

    testWidgets('a phone that rings during a session can still be left', (
      tester,
    ) async {
      await listening(tester);
      await phoneCall(tester, active: true);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tick(tester, times: 3);
      expect(navigatedTo, '/home');
      await tester.pump(const Duration(seconds: 8));
    });

    testWidgets('Répéter reads the word again before any failed attempt', (
      tester,
    ) async {
      final (voice, audio) = await listening(tester);
      expect(audio.spoken, ['chat']);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfRepeat)));
      for (var i = 0; i < 20 && audio.spoken.length < 2; i++) {
        await tick(tester);
      }
      expect(audio.spoken, ['chat', 'chat']);
      expect(audio.spokenLanguages, ['fr', 'fr']);
      // The open microphone was closed once before the word was read again.
      expect(voice.systemStops, 1);
      expect(progressRepo.saved, isEmpty);
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    });
  });

  group('voice microphone', () {
    testWidgets('Activer le microphone opens a visible listening state', (
      tester,
    ) async {
      final voice = _VoiceHarness();
      SharedPreferences.setMockInitialValues({
        'settings_stt_engine_mode': 'system',
      });
      await pump(
        tester,
        mode: QuizMode.voice,
        words: [('chat', '고양이')],
        voice: voice,
      );
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.micButton)));
      await tick(tester, times: 2);
      expect(voice.systemListens, 1);
      expect(
        tester.widget<MicButton>(find.byType(MicButton)).isListening,
        isTrue,
      );
      expect(
        find.descendant(
          of: find.byType(SttStatusStrip),
          matching: find.text(
            '${'quiz.stt_engine_system'.tr()} · ${'quiz.stt_engine_waiting'.tr()}',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.text('quiz.stt_listening'.tr(namedArgs: {'lang': 'lang.ko'.tr()})),
        findsOneWidget,
      );
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    });

    final analyzing = find.byKey(const ValueKey(WidgetKeys.voiceAnalyzing));
    final listening = find.byKey(const ValueKey(WidgetKeys.voiceListening));
    double micWidth(WidgetTester tester) => tester
        .getRect(
          find.descendant(
            of: find.byType(MicButton),
            matching: find.byType(IconButton),
          ),
        )
        .width;

    Future<_VoiceHarness> speak(WidgetTester tester, String engine) async {
      final voice = _VoiceHarness();
      SharedPreferences.setMockInitialValues({
        'settings_stt_engine_mode': engine,
      });
      await pump(
        tester,
        mode: QuizMode.voice,
        words: [('chat', '고양이')],
        voice: voice,
      );
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.micButton)));
      await tick(tester, times: 4);
      return voice;
    }

    testWidgets('the phone recognizer: the microphone follows the voice, then '
        'the answer is analysed until the verdict', (tester) async {
      final voice = await speak(tester, 'system');
      expect(voice.systemListens, 1);
      final rest = micWidth(tester);
      await voice.systemEvent('level', {'level': -2.0});
      await tick(tester, times: 2);
      expect(micWidth(tester), rest);
      await voice.systemEvent('level', {'level': 9.0});
      await tick(tester, times: 2);
      expect(micWidth(tester), greaterThan(rest));
      final water = find
          .descendant(
            of: find.byType(PondWater),
            matching: find.byType(CustomPaint),
          )
          .at(1);
      expect(water, paints..circle(), reason: 'the voice sends a wave');
      expect(listening, findsOneWidget);
      expect(analyzing, findsNothing);

      await voice.systemEvent('status', {'status': 'notListening'});
      await tick(tester, times: 2);
      expect(micWidth(tester), rest);
      expect(listening, findsNothing);
      expect(tester.widget<Text>(analyzing).data, 'quiz.hf_analyzing'.tr());

      await voice.systemFinalResult('고양이');
      await tick(tester, times: 2);
      expect(analyzing, findsNothing);
      expect(find.text('quiz.feedback_correct'.tr()), findsOneWidget);
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    });

    testWidgets('a recorded answer: heard, then analysed while the microphone '
        'is still open, until the verdict', (tester) async {
      final voice = await speak(tester, 'race');
      final session = voice.capture.session!;
      voice.whisper.pendingDecode = Completer<String?>();
      expect(listening, findsOneWidget);
      session.onLevel!(.8);
      session.onSpeechChange(true);
      await tick(tester, times: 2);
      expect(tester.widget<Text>(listening).data, 'quiz.stt_hearing'.tr());
      expect(micWidth(tester), greaterThan(96));

      session.onSpeechChange(false);
      session.answer();
      await tick(tester, times: 2);
      expect(session.closed, isFalse);
      expect(analyzing, findsOneWidget);
      expect(listening, findsNothing);
      // A noise during the analysis sends no wave from the still microphone.
      await tick(tester, times: 8);
      session.onLevel!(.8);
      await tick(tester, times: 2);
      expect(micWidth(tester), 96);
      expect(
        find
            .descendant(
              of: find.byType(PondWater),
              matching: find.byType(CustomPaint),
            )
            .at(1),
        // The rings of the tap on the microphone are thinner.
        isNot(
          paints..something(
            (method, arguments) =>
                method == #drawCircle &&
                (arguments[2] as Paint).strokeWidth > 1.5,
          ),
        ),
      );

      voice.whisper.pendingDecode!.complete('고양이');
      await tick(tester, times: 2);
      expect(analyzing, findsNothing);
      expect(find.text('quiz.feedback_correct'.tr()), findsOneWidget);
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    });

    // The speech plugin caches a successful initialization for the whole
    // test file, so "no recognizer" is reached the way a phone without one
    // reaches it under Course: no local engine is ready.
    Future<void> unavailable(
      WidgetTester tester, {
      required String engineMode,
      required String message,
      required void Function(_VoiceHarness) setUp,
    }) async {
      final voice = _VoiceHarness();
      setUp(voice);
      SharedPreferences.setMockInitialValues({
        'settings_stt_engine_mode': engineMode,
      });
      await pump(
        tester,
        mode: QuizMode.voice,
        words: [('chat', '고양이')],
        voice: voice,
      );
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.micButton)));
      await tick(tester, times: 2);
      expect(voice.systemListens, 0);
      expect(find.text(message.tr()), findsOneWidget);
      expect(find.text('quiz.stt_not_recognised'.tr()), findsNothing);
      expect(find.byKey(const ValueKey(WidgetKeys.voiceInput)), findsOneWidget);
      expect(progressRepo.saved, isEmpty);
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    }

    testWidgets('hands-free with a refused microphone says so and grades '
        'nothing', (tester) async {
      final voice = _VoiceHarness()..systemPermission = false;
      SharedPreferences.setMockInitialValues({
        'settings_stt_engine_mode': 'system',
      });
      await pump(
        tester,
        mode: QuizMode.handsFree,
        words: [('chat', '고양이')],
        voice: voice,
        machineFactory: () => VoiceTurnMachine(clock: tester.binding.clock.now),
      );
      await tick(tester, times: 8);
      expect(voice.systemListens, 0);
      expect(find.text('quiz.stt_unavailable'.tr()), findsOneWidget);
      await tick(tester, times: 20);
      expect(voice.systemListens, 0);
      expect(progressRepo.saved, isEmpty);
      expect(
        find.byKey(const ValueKey(WidgetKeys.feedbackWrong)),
        findsNothing,
      );
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    });

    testWidgets('the voice keyboard ignores an empty answer', (tester) async {
      await pump(
        tester,
        mode: QuizMode.voice,
        words: [('chat', '고양이')],
        voice: _VoiceHarness(),
      );
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.voiceKeyboard)));
      await tick(tester, times: 2);
      await tester.enterText(
        find.byKey(const ValueKey(WidgetKeys.voiceInput)),
        '  ',
      );
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.voiceValidate)));
      await tick(tester, times: 2);
      expect(find.byKey(const ValueKey(WidgetKeys.voiceInput)), findsOneWidget);
      expect(progressRepo.saved, isEmpty);
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    });

    testWidgets(
      'a refused microphone under Système says so and offers the keyboard',
      (tester) => unavailable(
        tester,
        engineMode: 'system',
        message: 'quiz.stt_unavailable',
        setUp: (v) => v.systemPermission = false,
      ),
    );
    testWidgets(
      'a refused microphone under Course says so and offers the keyboard',
      (tester) => unavailable(
        tester,
        engineMode: 'race',
        message: 'quiz.stt_unavailable',
        setUp: (v) => v.capture.checkPermission = () async => false,
      ),
    );
    testWidgets(
      'no ready recognizer says so and offers the keyboard',
      (tester) => unavailable(
        tester,
        engineMode: 'race',
        message: 'quiz.stt_no_engine',
        setUp: (v) => v.whisper.ready = false,
      ),
    );
  });

  // D2 of the December 2026 acceptance test: a phone without the Korean
  // language pack refused every listening (error 13) and hands-free took it
  // for a silence, asking the learner to repeat.
  group('a language the phone does not have', () {
    String unavailable() =>
        'quiz.stt_language_unavailable'.tr(namedArgs: {'lang': 'lang.ko'.tr()});
    final kbInput = find.byKey(const ValueKey(WidgetKeys.voiceInput));

    /// A phone whose on-device recognizer refuses the language at start, on
    /// Wi-Fi, with no speech model.
    _VoiceHarness phoneWithoutKorean() =>
        _VoiceHarness(
            checkConnectivity: () => ['wifi'],
            localSystemSupport: (_) => true,
            probePhone: () => true,
          )
          ..whisper.ready = false
          ..whisper.installed = false;

    Future<void> start(
      WidgetTester tester,
      _VoiceHarness voice, {
      QuizMode mode = QuizMode.handsFree,
      String engine = 'race',
      required String onlineSpeech,
    }) async {
      SharedPreferences.setMockInitialValues({
        'settings_whisper_model_consent': 'refused',
        'settings_stt_engine_mode': engine,
      });
      await pump(
        tester,
        mode: mode,
        words: [('chat', '고양이'), ('chien', '개')],
        voice: voice,
        onlineSpeech: onlineSpeech,
        machineFactory: () => VoiceTurnMachine(clock: tester.binding.clock.now),
      );
      if (mode == QuizMode.voice) {
        await tester.tap(find.byKey(const ValueKey(WidgetKeys.micButton)));
      }
      for (var i = 0; i < 20 && voice.systemListens == 0; i++) {
        await tick(tester);
      }
      expect(voice.systemListens, 1);
      await tick(tester);
    }

    Future<void> refuseLanguage(
      WidgetTester tester,
      _VoiceHarness voice,
    ) async {
      await voice.systemEvent('error', {'message': 'error_13'});
      await tick(tester, times: 4);
    }

    Future<void> close(WidgetTester tester) async {
      expect(tester.takeException(), isNull);
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 12));
    }

    testWidgets('hands-free passes at once to the online service, without '
        'asking to repeat', (tester) async {
      final voice = phoneWithoutKorean()
        ..phoneReply = () => {
          'texts': ['고양이'],
          'isFinal': true,
        };
      await start(tester, voice, onlineSpeech: 'granted');
      expect(voice.director.cues, 1);
      await refuseLanguage(tester, voice);
      expect(voice.capture.opens, 1);
      expect(voice.director.cues, 1);
      expect(find.textContaining('2/3'), findsNothing);
      voice.capture.session!.answer();
      await tick(tester, times: 2);
      // The phone's service analyses the recording once the microphone is
      // closed, or at once when no engine of the phone listens.
      expect(voice.phoneRequests, 1);
      expect(progressRepo.saved.single.timesCorrect, 1);

      // The next card goes straight to that service.
      for (var i = 0; i < 40 && voice.capture.opens == 1; i++) {
        await tick(tester);
      }
      expect(voice.capture.opens, 2);
      expect(voice.systemListens, 1);
      await close(tester);
    });

    testWidgets('hands-free without another engine says so and offers the '
        'keyboard', (tester) async {
      final voice = phoneWithoutKorean();
      await start(tester, voice, onlineSpeech: 'refused');
      await refuseLanguage(tester, voice);
      expect(find.text(unavailable()), findsOneWidget);
      expect(kbInput, findsOneWidget);
      expect(voice.capture.opens, 0);
      expect(voice.phoneRequests, 0);
      expect(progressRepo.saved, isEmpty);

      await tester.enterText(kbInput, '고양이');
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.voiceValidate)));
      await tick(tester, times: 2);
      expect(progressRepo.saved.single.timesCorrect, 1);
      expect(
        find.byKey(const ValueKey(WidgetKeys.feedbackCorrect)),
        findsOneWidget,
      );

      // The session goes on by itself. The next card says it before any cue:
      // the learner never speaks for nothing again.
      for (var i = 0; i < 60 && kbInput.evaluate().isEmpty; i++) {
        await tick(tester);
      }
      expect(kbInput, findsOneWidget);
      expect(find.text('chien'), findsOneWidget);
      expect(voice.director.cues, 1);
      expect(voice.systemListens, 1);
      expect(voice.phoneRequests, 0);
      await close(tester);
    });

    testWidgets('the hands-free keyboard keeps the microphone closed after a '
        'return to the app', (tester) async {
      final voice = phoneWithoutKorean();
      await start(tester, voice, onlineSpeech: 'refused');
      await refuseLanguage(tester, voice);
      expect(kbInput, findsOneWidget);
      final cues = voice.director.cues;
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tick(tester, times: 20);
      expect(kbInput, findsOneWidget);
      expect(voice.systemListens, 1);
      expect(voice.capture.opens, 0);
      expect(voice.director.cues, cues);
      await close(tester);
    });

    testWidgets('the hands-free keyboard can skip the card, ungraded', (
      tester,
    ) async {
      final voice = phoneWithoutKorean();
      await start(tester, voice, onlineSpeech: 'refused');
      await refuseLanguage(tester, voice);
      final skip = find.byKey(const ValueKey(WidgetKeys.hfSkip));
      await tester.ensureVisible(skip);
      await tester.tap(skip);
      for (var i = 0; i < 40 && find.text('chien').evaluate().isEmpty; i++) {
        await tick(tester);
      }
      expect(find.text('chien'), findsOneWidget);
      expect(progressRepo.saved, isEmpty);
      await close(tester);
    });

    testWidgets('a language Google voice typing can take: the message says '
        'where to add it', (tester) async {
      final voice = phoneWithoutKorean()..canAddLanguage = true;
      await start(tester, voice, onlineSpeech: 'refused');
      await refuseLanguage(tester, voice);
      expect(
        find.text('${unavailable()} ${'quiz.stt_add_language'.tr()}'),
        findsOneWidget,
      );
      expect(kbInput, findsOneWidget);
      await close(tester);
    });

    testWidgets('no engine but Google voice typing, without the language: '
        'says where to add it, with no cue', (tester) async {
      SharedPreferences.setMockInitialValues({
        'settings_whisper_model_consent': 'refused',
      });
      final voice =
          _VoiceHarness(
              checkConnectivity: () => ['wifi'],
              localSystemSupport: (_) => false,
            )
            ..canAddLanguage = true
            ..whisper.ready = false
            ..whisper.installed = false;
      await pump(
        tester,
        mode: QuizMode.handsFree,
        words: [('chat', '고양이')],
        voice: voice,
        onlineSpeech: 'refused',
        machineFactory: () => VoiceTurnMachine(clock: tester.binding.clock.now),
      );
      for (var i = 0; i < 20 && kbInput.evaluate().isEmpty; i++) {
        await tick(tester);
      }
      expect(
        find.text('${unavailable()} ${'quiz.stt_add_language'.tr()}'),
        findsOneWidget,
      );
      expect(voice.systemListens, 0);
      expect(voice.director.cues, 0);
      expect(voice.phoneRequests, 0);
      await close(tester);
    });

    testWidgets('voice without another engine says so and offers the '
        'keyboard', (tester) async {
      final voice = phoneWithoutKorean();
      await start(tester, voice, mode: QuizMode.voice, onlineSpeech: 'refused');
      await refuseLanguage(tester, voice);
      expect(find.text(unavailable()), findsOneWidget);
      expect(kbInput, findsOneWidget);
      expect(voice.phoneRequests, 0);
      await close(tester);
    });

    testWidgets('an installed speech model still loading is waited for', (
      tester,
    ) async {
      final voice = phoneWithoutKorean();
      voice.whisper
        ..installed = true
        ..pendingLoad = Completer<void>();
      await start(tester, voice, onlineSpeech: 'granted');
      await refuseLanguage(tester, voice);
      expect(voice.capture.opens, 0);
      expect(kbInput, findsNothing);

      voice.whisper.pendingLoad!.complete();
      await tick(tester, times: 8);
      // The learner waited: a new cue says when to speak.
      expect(voice.director.cues, 2);
      expect(voice.capture.opens, 1);
      voice.capture.session!.answer();
      await tick(tester, times: 2);
      expect(voice.whisper.decodes, 1);
      expect(voice.phoneRequests, 0);
      expect(progressRepo.saved.single.timesCorrect, 1);
      await close(tester);
    });

    for (final code in ['error_13', 'error_2']) {
      testWidgets('a failure of the online service too ($code) leads to the '
          'keyboard', (tester) async {
        final voice = phoneWithoutKorean()
          ..phoneReply = () => throw PlatformException(code: code);
        await start(tester, voice, onlineSpeech: 'granted');
        await refuseLanguage(tester, voice);
        voice.capture.session!.answer();
        // The listening window ends, with nothing left to analyse.
        for (var i = 0; i < 80 && kbInput.evaluate().isEmpty; i++) {
          await tick(tester);
        }
        expect(voice.phoneRequests, 1);
        expect(kbInput, findsOneWidget);
        // Only a missing language is called one.
        expect(
          find.text(
            code == 'error_13' ? unavailable() : 'quiz.stt_failed'.tr(),
          ),
          findsOneWidget,
        );
        expect(progressRepo.saved, isEmpty);
        await close(tester);
      });
    }

    testWidgets('a decoding failure of the speech model is not a missing '
        'language: the learner tries again', (tester) async {
      final voice = phoneWithoutKorean();
      voice.whisper
        ..installed = true
        ..pendingLoad = Completer<void>();
      await start(tester, voice, onlineSpeech: 'refused');
      await refuseLanguage(tester, voice);
      voice.whisper.pendingLoad!.complete();
      await tick(tester, times: 8);
      expect(voice.capture.opens, 1);
      final decode = Completer<String?>();
      voice.whisper.pendingDecode = decode;
      voice.capture.session!.answer();
      await tick(tester, times: 2);
      decode.completeError(StateError('decoder'));
      for (var i = 0; i < 80 && voice.capture.opens == 1; i++) {
        await tick(tester);
      }
      expect(voice.capture.opens, 2);
      expect(find.text(unavailable()), findsNothing);
      expect(kbInput, findsNothing);
      await close(tester);
    });

    for (final mode in [QuizMode.handsFree, QuizMode.voice]) {
      testWidgets('System: a network error of the online service leads to the '
          'keyboard (${mode.name})', (tester) async {
        final voice = phoneWithoutKorean();
        await start(
          tester,
          voice,
          mode: mode,
          engine: 'system',
          onlineSpeech: 'granted',
        );
        await refuseLanguage(tester, voice);
        expect(voice.systemOnDevice, [true, false]);
        await voice.systemEvent('error', {'message': 'error_2'});
        await tick(tester, times: 4);
        expect(find.text('quiz.stt_failed'.tr()), findsOneWidget);
        expect(kbInput, findsOneWidget);
        expect(find.text(unavailable()), findsNothing);
        expect(progressRepo.saved, isEmpty);
        await close(tester);
      });
    }

    testWidgets('voice does not say that it listens while the installed speech '
        'model loads', (tester) async {
      final voice = phoneWithoutKorean();
      voice.whisper
        ..installed = true
        ..pendingLoad = Completer<void>();
      await start(tester, voice, mode: QuizMode.voice, onlineSpeech: 'refused');
      final listening = find.byKey(const ValueKey(WidgetKeys.voiceListening));
      expect(listening, findsOneWidget);
      await refuseLanguage(tester, voice);
      expect(voice.capture.opens, 0);
      expect(listening, findsNothing);

      voice.whisper.pendingLoad!.complete();
      await tick(tester, times: 4);
      expect(voice.capture.opens, 1);
      expect(listening, findsOneWidget);
      await close(tester);
    });

    testWidgets('a typed card separates two silent ones: no automatic pause', (
      tester,
    ) async {
      final voice = phoneWithoutKorean()
        ..phoneReply = () => throw PlatformException(code: 'error_2');
      SharedPreferences.setMockInitialValues({
        'settings_whisper_model_consent': 'refused',
      });
      await pump(
        tester,
        mode: QuizMode.handsFree,
        words: [('chat', '고양이'), ('chien', '개'), ('eau', '물'), ('pain', '빵')],
        voice: voice,
        onlineSpeech: 'granted',
        machineFactory: () => VoiceTurnMachine(clock: tester.binding.clock.now),
      );
      for (var i = 0; i < 20 && voice.systemListens == 0; i++) {
        await tick(tester);
      }
      await refuseLanguage(tester, voice);
      Future<void> until(Finder word) async {
        for (var i = 0; i < 400 && word.evaluate().isEmpty; i++) {
          await tick(tester);
        }
        expect(word, findsOneWidget);
      }

      // The first card stays silent, the second one is typed.
      await until(find.text('chien'));
      final opens = voice.capture.opens;
      for (var i = 0; i < 40 && voice.capture.opens == opens; i++) {
        await tick(tester);
      }
      voice.capture.session!.answer();
      await until(kbInput);
      await tester.enterText(kbInput, '개');
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.voiceValidate)));
      // The third one stays silent too: the session goes on.
      await until(find.text('eau'));
      await until(find.text('pain'));
      expect(find.text('quiz.hf_paused_silence'.tr()), findsNothing);
      await close(tester);
    });

    for (final engine in ['race', 'system']) {
      testWidgets('a phone with no recognizer of its own: a failure of the '
          'online service leads to the keyboard ($engine)', (tester) async {
        final voice =
            _VoiceHarness(
                checkConnectivity: () => ['wifi'],
                localSystemSupport: (_) => false,
                probePhone: () => true,
              )
              ..whisper.ready = false
              ..whisper.installed = false
              ..phoneReply = () => throw PlatformException(code: 'error_2');
        SharedPreferences.setMockInitialValues({
          'settings_whisper_model_consent': 'refused',
          'settings_stt_engine_mode': engine,
        });
        await pump(
          tester,
          mode: QuizMode.handsFree,
          words: [('chat', '고양이')],
          voice: voice,
          onlineSpeech: 'granted',
          machineFactory: () =>
              VoiceTurnMachine(clock: tester.binding.clock.now),
        );
        for (
          var i = 0;
          i < 20 && voice.systemListens + voice.capture.opens == 0;
          i++
        ) {
          await tick(tester);
        }
        if (engine == 'system') {
          expect(voice.systemOnDevice, [false]);
          await voice.systemEvent('error', {'message': 'error_2'});
        } else {
          voice.capture.session!.answer();
        }
        for (var i = 0; i < 80 && kbInput.evaluate().isEmpty; i++) {
          await tick(tester);
        }
        expect(find.text('quiz.stt_failed'.tr()), findsOneWidget);
        expect(kbInput, findsOneWidget);
        // Not after a second try: nothing asked the learner to repeat.
        expect(voice.capture.opens, engine == 'system' ? 0 : 1);
        expect(progressRepo.saved, isEmpty);
        await close(tester);
      });
    }

    testWidgets('a consent withdrawn between two cards stops the sending', (
      tester,
    ) async {
      final voice = phoneWithoutKorean()
        ..phoneReply = () => {
          'texts': ['고양이'],
          'isFinal': true,
        };
      await start(tester, voice, onlineSpeech: 'granted');
      await refuseLanguage(tester, voice);
      voice.capture.session!.answer();
      await tick(tester, times: 2);
      expect(voice.phoneRequests, 1);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(QuizScreen)),
      );
      await container
          .read(onlineSpeechConsentProvider.notifier)
          .set(OnlineSpeechConsent.refused);
      for (var i = 0; i < 60 && kbInput.evaluate().isEmpty; i++) {
        await tick(tester);
      }
      expect(find.text('chien'), findsOneWidget);
      expect(find.text(unavailable()), findsOneWidget);
      expect(voice.capture.opens, 1);
      expect(voice.phoneRequests, 1);
      await close(tester);
    });

    testWidgets('a refusal after the learner has spoken gives a new cue', (
      tester,
    ) async {
      final reply = Completer<Map<String, Object>?>();
      final voice = phoneWithoutKorean()..phoneReply = () => reply.future;
      await start(tester, voice, onlineSpeech: 'granted');
      // The phone's own recognizer hears nothing until the online service has
      // its turn, then listens again when that service lacks the language.
      for (var i = 0; i < 400 && voice.capture.opens == 0; i++) {
        await tick(tester);
      }
      expect(voice.capture.opens, 1);
      final cues = voice.director.cues;
      final listens = voice.systemListens;
      final analyzing = find.text('quiz.hf_analyzing'.tr());
      // Late in the listening window: the analysis outlives it.
      await tick(tester, times: 16);
      voice.capture.session!.answer();
      for (var i = 0; i < 80 && analyzing.evaluate().isEmpty; i++) {
        await tick(tester);
      }
      expect(analyzing, findsOneWidget);
      reply.completeError(PlatformException(code: 'error_13'));
      for (var i = 0; i < 80 && voice.systemListens == listens; i++) {
        await tick(tester);
      }
      expect(voice.systemListens, listens + 1);
      expect(voice.director.cues, cues + 1);
      expect(analyzing, findsNothing);
      await close(tester);
    });

    testWidgets('hands-free with no engine at all shows the keyboard too', (
      tester,
    ) async {
      final voice = _VoiceHarness()
        ..whisper.ready = false
        ..whisper.installed = false;
      SharedPreferences.setMockInitialValues({
        'settings_whisper_model_consent': 'refused',
      });
      await pump(
        tester,
        mode: QuizMode.handsFree,
        words: [('chat', '고양이')],
        voice: voice,
        onlineSpeech: 'refused',
      );
      for (var i = 0; i < 20 && kbInput.evaluate().isEmpty; i++) {
        await tick(tester);
      }
      expect(find.text('quiz.stt_no_engine'.tr()), findsOneWidget);
      expect(kbInput, findsOneWidget);
      await close(tester);
    });

    for (final onlineSpeech in ['granted', 'refused']) {
      testWidgets('System listens on the phone first, then online only with '
          'the consent ($onlineSpeech)', (tester) async {
        final voice = phoneWithoutKorean();
        await start(
          tester,
          voice,
          engine: 'system',
          onlineSpeech: onlineSpeech,
        );
        await refuseLanguage(tester, voice);
        if (onlineSpeech == 'granted') {
          expect(voice.systemOnDevice, [true, false]);
          expect(kbInput, findsNothing);
          await refuseLanguage(tester, voice);
        }
        expect(voice.systemOnDevice, [
          true,
          if (onlineSpeech == 'granted') false,
        ]);
        expect(kbInput, findsOneWidget);
        await close(tester);
      });
    }
  });

  // Thomas's decision of 24 December: the voice leaves the phone only after
  // its engines failed, and only with the learner's consent.
  group('consent to the online speech service', () {
    for (final (answer, sent) in [('granted', 1), ('refused', 0)]) {
      testWidgets('an answer the model does not understand goes online only '
          'with the consent ($answer)', (tester) async {
        final voice = _VoiceHarness(
          checkConnectivity: () => ['wifi'],
          localSystemSupport: (_) => true,
          probePhone: () => true,
        );
        voice.whisper.pendingDecode = Completer()..complete(null);
        await pump(
          tester,
          mode: QuizMode.voice,
          words: [('chat', '고양이')],
          voice: voice,
          onlineSpeech: answer,
        );
        await tester.tap(find.byKey(const ValueKey(WidgetKeys.micButton)));
        await tick(tester, times: 2);
        voice.capture.session!.answer();
        await tick(tester, times: 80);
        expect(voice.whisper.decodes, 1);
        expect(voice.phoneRequests, sent);
        // The same recording: the learner is not asked to repeat for the
        // phone's own recognizer, which cannot read it.
        expect(voice.capture.opens, 1);
        expect(voice.systemListens, 0);
        await unmountScreen(tester);
        await tester.pump(const Duration(seconds: 8));
      });
    }

    for (final (recognizer, code) in [
      (true, 'error_2'),
      (true, 'error_13'),
      (false, 'error_2'),
      (false, 'error_13'),
    ]) {
      testWidgets('while the speech model works, a failure of the online '
          'service ($code, phone recognizer: $recognizer) lets the learner '
          'try again', (tester) async {
        final voice = _VoiceHarness(
          checkConnectivity: () => ['wifi'],
          localSystemSupport: (_) => recognizer,
          probePhone: () => true,
        )..phoneReply = () => throw PlatformException(code: code);
        voice.whisper.pendingDecode = Completer()..complete(null);
        await pump(
          tester,
          mode: QuizMode.handsFree,
          words: [('chat', '고양이')],
          voice: voice,
          onlineSpeech: 'granted',
          machineFactory: () =>
              VoiceTurnMachine(clock: tester.binding.clock.now),
        );
        for (var i = 0; i < 80 && voice.capture.opens == 0; i++) {
          await tick(tester);
        }
        voice.capture.session!.answer();
        for (var i = 0; i < 80 && voice.capture.opens == 1; i++) {
          await tick(tester);
        }
        expect(voice.whisper.decodes, 1);
        expect(voice.phoneRequests, 1);
        expect(voice.capture.opens, 2);
        expect(find.byKey(const ValueKey(WidgetKeys.voiceInput)), findsNothing);
        expect(find.text('quiz.stt_failed'.tr()), findsNothing);
        expect(progressRepo.saved, isEmpty);

        // The model understands the second try.
        voice.whisper.pendingDecode = null;
        voice.capture.session!.answer();
        await tick(tester, times: 4);
        expect(progressRepo.saved.single.timesCorrect, 1);
        expect(voice.phoneRequests, 1);
        expect(tester.takeException(), isNull);
        await unmountScreen(tester);
        await tester.pump(const Duration(seconds: 12));
      });
    }

    for (final (mode, button, saved) in [
      (QuizMode.voice, 'quiz.online_speech_accept', 'granted'),
      (QuizMode.handsFree, 'quiz.online_speech_refuse', 'refused'),
    ]) {
      testWidgets('is asked once, before the microphone (${mode.name}, '
          '$saved)', (tester) async {
        final voice = _VoiceHarness();
        await pump(
          tester,
          mode: mode,
          words: [('chat', '고양이')],
          voice: voice,
          onlineSpeech: null,
        );
        await tick(tester, times: 8);
        expect(find.text('quiz.online_speech_body'.tr()), findsOneWidget);
        expect(voice.director.cues, 0);
        expect(voice.capture.opens, 0);
        await tester.tap(find.text(button.tr()));
        await tick(tester, times: 8);
        expect(find.byType(AlertDialog), findsNothing);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('settings_online_speech_consent'), saved);
        await unmountScreen(tester);
        await tester.pump(const Duration(seconds: 8));

        // The next quiz does not ask again.
        await pump(
          tester,
          mode: mode,
          words: [('chat', '고양이')],
          voice: _VoiceHarness(),
          onlineSpeech: null,
        );
        await tick(tester, times: 4);
        expect(find.byType(AlertDialog), findsNothing);
        await unmountScreen(tester);
        await tester.pump(const Duration(seconds: 8));
      });
    }

    testWidgets('a question closed without an answer sends nothing', (
      tester,
    ) async {
      final voice =
          _VoiceHarness(
              checkConnectivity: () => ['wifi'],
              probePhone: () => true,
            )
            ..whisper.ready = false
            ..whisper.supported = false;
      await pump(
        tester,
        mode: QuizMode.voice,
        words: [('chat', '고양이')],
        voice: voice,
        onlineSpeech: null,
      );
      await tick(tester, times: 4);
      // A tap beside the question is not an answer; Android's Back closes it.
      await tester.tapAt(const Offset(5, 5));
      await tick(tester, times: 2);
      expect(find.text('quiz.online_speech_body'.tr()), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tick(tester, times: 4);
      expect(find.byType(AlertDialog), findsNothing);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.micButton)));
      await tick(tester, times: 4);
      expect(voice.capture.opens, 0);
      expect(voice.phoneRequests, 0);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('settings_online_speech_consent'), isNull);
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    });

    testWidgets(
      'is not asked on iOS, which never listens online',
      (tester) async {
        final voice = _VoiceHarness();
        await pump(
          tester,
          mode: QuizMode.voice,
          words: [('chat', '고양이')],
          voice: voice,
          onlineSpeech: null,
        );
        await tick(tester, times: 4);
        expect(find.byType(AlertDialog), findsNothing);
        await unmountScreen(tester);
        await tester.pump(const Duration(seconds: 8));
      },
      variant: TargetPlatformVariant({TargetPlatform.iOS}),
    );
  });

  group('voice tolerance setting', () {
    // 고야 for 고양이 scores about 0.67 (inside Souple 0.55, outside
    // Normale 0.75); 고양 scores 0.80 (inside Normale, outside Stricte 0.85).
    // answer_validator_test checks these scores ("near-misses sit between").
    tearDown(
      () =>
          AnswerValidator.drivingThreshold = AppConstants.fuzzyThresholdDriving,
    );
    for (final (setting, threshold, heard, accepted) in [
      ('Souple', 0.55, '고야', true),
      ('Souple', 0.55, '고양', true),
      ('Normale', 0.75, '고야', false),
      ('Normale', 0.75, '고양', true),
      ('Stricte', 0.85, '고양', false),
    ]) {
      testWidgets('a near-miss spoken answer under $setting tolerance '
          '($heard) is ${accepted ? 'accepted' : 'refused'}', (tester) async {
        final voice = _VoiceHarness();
        SharedPreferences.setMockInitialValues({
          'settings_stt_engine_mode': 'system',
          'voice_strictness': threshold,
        });
        await pump(
          tester,
          mode: QuizMode.voice,
          words: [('chat', '고양이')],
          voice: voice,
        );
        await tester.tap(find.byKey(const ValueKey(WidgetKeys.micButton)));
        await tick(tester, times: 2);
        expect(voice.systemListens, 1);
        await voice.systemFinalResult(heard);
        await voice.systemEvent('status', {'status': 'done'});
        await tick(tester, times: 2);
        expect(
          find.byKey(
            ValueKey(
              accepted ? WidgetKeys.feedbackCorrect : WidgetKeys.feedbackWrong,
            ),
          ),
          findsOneWidget,
        );
        expect(progressRepo.saved.single.timesCorrect, accepted ? 1 : 0);
        await unmountScreen(tester);
        await tester.pump(const Duration(seconds: 8));
      });
    }
  });

  group('voice escapes', () {
    // Both escapes stop the open microphone first (real listening path).
    late _NoopAudio audio;
    Future<_VoiceHarness> listening(WidgetTester tester) async {
      audio = _NoopAudio();
      final voice = _VoiceHarness(promptAudio: audio);
      SharedPreferences.setMockInitialValues({
        'settings_stt_engine_mode': 'system',
      });
      await pump(
        tester,
        mode: QuizMode.voice,
        words: [('chat', '고양이'), ('chien', '개')],
        voice: voice,
        account: signedIn,
      );
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.micButton)));
      await tick(tester, times: 2);
      expect(voice.systemListens, 1);
      return voice;
    }

    testWidgets('Voir la réponse shows the answer and stores a miss', (
      tester,
    ) async {
      final voice = await listening(tester);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.voiceReveal)));
      await tick(tester, times: 2);
      expect(voice.systemStops, 1);
      final screen = find.byKey(const ValueKey(WidgetKeys.feedbackWrong));
      expect(screen, findsOneWidget);
      expect(
        find.descendant(of: screen, matching: find.text('고양이')),
        findsOneWidget,
      );
      expect(progressRepo.saved.single.timesCorrect, 0);
      expect(await storedRating(tester), (false, 'again', 'voice'));
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    });

    for (final (heard, verdict) in [
      ('고양이', WidgetKeys.feedbackCorrect),
      ('강아지', WidgetKeys.feedbackWrong),
    ]) {
      testWidgets('a spoken verdict says what was heard and tints its card '
          '($heard)', (tester) async {
        final voice = await listening(tester);
        await voice.systemFinalResult(heard);
        await voice.systemEvent('status', {'status': 'done'});
        await tick(tester);
        final card = find.byKey(ValueKey(verdict));
        expect(
          find.descendant(
            of: card,
            matching: find.text(
              'quiz.voice_heard'.tr(namedArgs: {'text': heard}),
              findRichText: true,
            ),
          ),
          findsOneWidget,
        );
        final paper = tester
            .widgetList<DecoratedBox>(
              find.ancestor(of: card, matching: find.byType(DecoratedBox)),
            )
            .map((box) => (box.decoration as BoxDecoration).color);
        expect(
          paper,
          contains(
            PondPalette.light.verdictPaper(
              correct: verdict == WidgetKeys.feedbackCorrect,
            ),
          ),
        );
        await unmountScreen(tester);
        await tester.pump(const Duration(seconds: 8));
      });
    }

    testWidgets('a spoken verdict waits for "Continue"', (tester) async {
      final voice = await listening(tester);
      await voice.systemFinalResult('고양이');
      await voice.systemEvent('status', {'status': 'done'});
      // 5 s on the test clock: hands-free would be on the next card.
      await tick(tester, times: 20);
      expect(
        find.byKey(const ValueKey(WidgetKeys.feedbackCorrect)),
        findsOneWidget,
      );
      final before = audio.spoken.length;
      await tester.tap(
        find.byKey(const ValueKey(WidgetKeys.feedbackPlayAudio)),
      );
      await tick(tester);
      expect(audio.spoken.skip(before), ['고양이']);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.feedbackContinue)));
      await tick(tester, times: 4);
      expect(find.text('chien'), findsOneWidget);
      expect(find.byKey(const ValueKey(WidgetKeys.micButton)), findsOneWidget);
      expect(progressRepo.saved.single.timesCorrect, 1);
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    });

    testWidgets('the shown answer was not heard, and can be read aloud', (
      tester,
    ) async {
      await listening(tester);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.voiceReveal)));
      await tick(tester, times: 2);
      expect(
        tester.widget<StudyVerdict>(find.byType(StudyVerdict)).heard,
        isEmpty,
      );
      final before = audio.spoken.length;
      await tester.tap(
        find.byKey(const ValueKey(WidgetKeys.feedbackPlayAudio)),
      );
      await tick(tester);
      expect(audio.spoken.skip(before), ['고양이']);
      expect(audio.spokenLanguages.last, 'ko');
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    });

    testWidgets('Clavier switches the card to a typed answer', (tester) async {
      final voice = await listening(tester);
      expect(find.byKey(const ValueKey(WidgetKeys.voiceInput)), findsNothing);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.voiceKeyboard)));
      await tick(tester, times: 2);
      expect(voice.systemStops, 1);
      expect(find.byKey(const ValueKey(WidgetKeys.voiceInput)), findsOneWidget);
      expect(find.byKey(const ValueKey(WidgetKeys.micButton)), findsNothing);
      await tester.enterText(
        find.byKey(const ValueKey(WidgetKeys.voiceInput)),
        '고양이',
      );
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.voiceValidate)));
      await tick(tester, times: 2);
      expect(
        find.byKey(const ValueKey(WidgetKeys.feedbackCorrect)),
        findsOneWidget,
      );
      expect(progressRepo.saved.single.timesCorrect, 1);
      expect(voice.systemListens, 1);
      expect(
        tester.widget<StudyVerdict>(find.byType(StudyVerdict)).heard,
        isEmpty,
      );
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    });
  });

  // Catalogue section 11: what the Écrire screen does with a typed answer.
  // The answer rules themselves are unit-tested in answer_validator_test;
  // these prove the screen applies them and stores the rating.
  group('typing verdicts', () {
    Future<void> typeAnswer(
      WidgetTester tester,
      String typed, {
      required (String, String) word,
      QuizDirectionChoice direction = QuizDirectionChoice.frToKo,
      Map<String, String> seedIds = const {},
    }) async {
      await pump(
        tester,
        mode: QuizMode.typing,
        words: [word],
        direction: direction,
        seedIds: seedIds,
        account: signedIn,
      );
      await tester.enterText(
        find.byKey(const ValueKey(WidgetKeys.ecrireInput)),
        typed,
      );
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.ecrireValidate)));
      await tick(tester, times: 4);
    }

    Future<void> expectVerdict(WidgetTester tester, bool correct) async {
      expect(
        find.byKey(
          ValueKey(
            correct ? WidgetKeys.feedbackCorrect : WidgetKeys.feedbackWrong,
          ),
        ),
        findsOneWidget,
      );
      expect(await storedRating(tester), (
        correct,
        correct ? 'good' : 'again',
        'typing',
      ));
    }

    testWidgets('typing: a right answer shows Correct and is stored as good', (
      tester,
    ) async {
      await typeAnswer(tester, '고양이', word: ('chat', '고양이'));
      expect(find.text('quiz.typing_correct'.tr()), findsOneWidget);
      expect(find.text('Correct !'), findsOneWidget);
      await expectVerdict(tester, true);
    });

    testWidgets('typing: a wrong answer shows the right one and is stored '
        'as again', (tester) async {
      await typeAnswer(tester, '강아지', word: ('chat', '고양이'));
      expect(find.text('À revoir ! Réponse :'), findsOneWidget);
      expect(find.text('고양이'), findsWidgets);
      await expectVerdict(tester, false);
    });

    testWidgets('typing: an answer without accents is accepted', (
      tester,
    ) async {
      await typeAnswer(
        tester,
        'ete',
        word: ('été', '여름'),
        direction: QuizDirectionChoice.koToFr,
      );
      await expectVerdict(tester, true);
    });

    testWidgets('typing: capitals and extra spaces are accepted', (
      tester,
    ) async {
      await typeAnswer(
        tester,
        '  MAISON  ',
        word: ('maison', '집'),
        direction: QuizDirectionChoice.koToFr,
      );
      await expectVerdict(tester, true);
    });

    testWidgets('typing: a one-letter typo is refused', (tester) async {
      await typeAnswer(
        tester,
        'maisno',
        word: ('maison', '집'),
        direction: QuizDirectionChoice.koToFr,
      );
      await expectVerdict(tester, false);
    });

    testWidgets('typing: a negation of the answer is refused', (tester) async {
      await typeAnswer(
        tester,
        'pas beau',
        word: ('beau', '멋지다'),
        direction: QuizDirectionChoice.koToFr,
      );
      await expectVerdict(tester, false);
    });

    testWidgets('typing: Hangul typed as separate letters is compared as '
        'syllables', (tester) async {
      await typeAnswer(tester, '고양이', word: ('chat', '고양이'));
      await expectVerdict(tester, true);
    });

    testWidgets('typing: an extra Korean particle is refused', (tester) async {
      await typeAnswer(tester, '고양이가', word: ('chat', '고양이'));
      await expectVerdict(tester, false);
    });

    testWidgets('typing: a declared variant is stored as a right answer', (
      tester,
    ) async {
      // Starter word "oui" → 네 declares 예 (V1-09).
      await typeAnswer(
        tester,
        '예',
        word: ('oui', '네'),
        seedIds: {'oui': 'oui'},
      );
      await expectVerdict(tester, true);
    });

    testWidgets('typing: an empty answer does nothing', (tester) async {
      await typeAnswer(tester, '   ', word: ('chat', '고양이'));
      expect(
        find.byKey(const ValueKey(WidgetKeys.ecrireInput)),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey(WidgetKeys.feedbackWrong)),
        findsNothing,
      );
      expect(progressRepo.saved, isEmpty);
      final events = await tester.runAsync(
        () => db.reviewEventDao.getByUser('u'),
      );
      expect(events, isEmpty);
    });
  });

  testWidgets('saying the answer with a Korean particle is accepted', (
    tester,
  ) async {
    final voice = _VoiceHarness();
    SharedPreferences.setMockInitialValues({
      'settings_stt_engine_mode': 'system',
    });
    await pump(
      tester,
      mode: QuizMode.voice,
      words: [('chat', '고양이')],
      voice: voice,
    );
    await tester.tap(find.byKey(const ValueKey(WidgetKeys.micButton)));
    await tick(tester, times: 2);
    await voice.systemFinalResult('고양이가');
    await voice.systemEvent('status', {'status': 'done'});
    await tick(tester, times: 2);
    expect(
      find.byKey(const ValueKey(WidgetKeys.feedbackCorrect)),
      findsOneWidget,
    );
    await unmountScreen(tester);
    await tester.pump(const Duration(seconds: 8));
  });

  // Catalogue section 10: grading a card in Cartes, and the rating stored.
  group('flashcard grades', () {
    Future<void> openCards(WidgetTester tester) => pump(
      tester,
      mode: QuizMode.flashcard,
      words: [('chat', '고양이'), ('chien', '개')],
      account: signedIn,
    );

    testWidgets('a grade given while the session closes is ignored', (
      tester,
    ) async {
      final voice = _VoiceHarness();
      final stop = voice.director.pendingStop = Completer<void>();
      await pump(
        tester,
        mode: QuizMode.flashcard,
        words: [('chat', '고양이')],
        voice: voice,
      );
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.cartesCard)));
      await tick(tester, times: 4);
      await tester.tap(find.byTooltip('v3.quit'.tr()));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.gradeKnew)));
      await tick(tester, times: 4);
      expect(progressRepo.saved, isEmpty);
      stop.complete();
      await tick(tester, times: 4);
      expect(find.byType(QuizScreen), findsNothing);
    });

    testWidgets('flashcard: a hidden card cannot be graded', (tester) async {
      await openCards(tester);
      expect(find.byKey(const ValueKey(WidgetKeys.gradeKnew)), findsNothing);
      expect(find.byKey(const ValueKey(WidgetKeys.gradeAgain)), findsNothing);
      await tester.fling(
        find.byKey(const ValueKey(WidgetKeys.cartesCard)),
        const Offset(300, 0),
        1000,
      );
      await tick(tester, times: 4);
      expect(find.text('chat'), findsOneWidget);
      expect(progressRepo.saved, isEmpty);
    });

    testWidgets('flashcard: Je savais is stored as good, not easy', (
      tester,
    ) async {
      await openCards(tester);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.cartesCard)));
      await tick(tester, times: 4);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.gradeKnew)));
      await tick(tester, times: 4);
      expect(await storedRating(tester), (true, 'good', 'flashcard'));
    });

    testWidgets('flashcard: Écouter reads the visible word in its language', (
      tester,
    ) async {
      final audio = _NoopAudio();
      await pump(
        tester,
        mode: QuizMode.flashcard,
        words: [('chat', '고양이')],
        voice: _VoiceHarness(promptAudio: audio),
      );
      // The card reads itself when it shows and when it turns; each tap on
      // Écouter reads the visible face once more.
      Future<(String, String)> listen() async {
        final before = audio.spoken.length;
        await tester.tap(find.byKey(const ValueKey(WidgetKeys.cartesListen)));
        await tick(tester, times: 2);
        expect(audio.spoken, hasLength(before + 1));
        return (audio.spoken.last, audio.spokenLanguages.last);
      }

      expect(find.text('quiz.play_audio'.tr()), findsOneWidget);
      expect(await listen(), ('chat', 'fr'));
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.cartesCard)));
      await tick(tester, times: 4);
      expect(await listen(), ('고양이', 'ko'));
      expect(progressRepo.saved, isEmpty);
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    });

    testWidgets('flashcard: swiping left is stored as again', (tester) async {
      await openCards(tester);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.cartesCard)));
      await tick(tester, times: 4);
      await tester.fling(
        find.byKey(const ValueKey(WidgetKeys.cartesCard)),
        const Offset(-300, 0),
        1000,
      );
      await tick(tester, times: 4);
      expect(find.text('chien'), findsOneWidget);
      expect(await storedRating(tester), (false, 'again', 'flashcard'));
      expect(progressRepo.saved.single.timesCorrect, 0);
    });

    for (final (key, word, stored) in [
      (LogicalKeyboardKey.arrowRight, 'v3.card_knew', (true, 'good')),
      (LogicalKeyboardKey.arrowLeft, 'v3.card_again', (false, 'again')),
    ]) {
      testWidgets('flashcard: the keyboard turns the card, then grades it '
          'with an arrow (${stored.$2})', (tester) async {
        await openCards(tester);
        // The answer is hidden: an arrow grades nothing.
        await tester.sendKeyEvent(key);
        await tick(tester, times: 4);
        expect(find.text('chat'), findsOneWidget);
        expect(progressRepo.saved, isEmpty);

        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tick(tester, times: 4);
        expect(find.text('고양이'), findsOneWidget);
        await tester.sendKeyEvent(key);
        await tick(tester, times: 4);
        expect(await storedRating(tester), (stored.$1, stored.$2, 'flashcard'));

        // The keyboard is already on the next card.
        expect(find.text('chien'), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tick(tester, times: 4);
        expect(find.text('개'), findsOneWidget);
      });

      testWidgets('flashcard: a screen reader grades the answer with a named '
          'action (${stored.$2})', (tester) async {
        final semantics = tester.ensureSemantics();
        await openCards(tester);
        final action = CustomSemanticsAction(label: word.tr());
        final id = CustomSemanticsAction.getIdentifier(action);
        bool offered(SemanticsNode node) =>
            node.getSemanticsData().customSemanticsActionIds?.contains(id) ??
            false;
        expect(
          find.semantics.byPredicate(offered).evaluate(),
          isEmpty,
          reason: 'the answer is hidden',
        );
        await tester.tap(find.byKey(const ValueKey(WidgetKeys.cartesCard)));
        await tick(tester, times: 4);
        final answer = find.semantics.byPredicate(offered).evaluate().single;
        expect(answer.getSemanticsData().label, contains('고양이'));
        tester.binding.performSemanticsAction(
          SemanticsActionEvent(
            type: SemanticsAction.customAction,
            viewId: tester.view.viewId,
            nodeId: answer.id,
            arguments: id,
          ),
        );
        await tick(tester, times: 4);
        expect(await storedRating(tester), (stored.$1, stored.$2, 'flashcard'));
        semantics.dispose();
      });

      testWidgets('flashcard: the card being swiped shows its grade in words '
          '(${stored.$2})', (tester) async {
        await openCards(tester);
        final card = find.byKey(const ValueKey(WidgetKeys.cartesCard));
        await tester.tap(card);
        await tick(tester, times: 4);
        final onCard = find.descendant(
          of: card,
          matching: find.text(word.tr()),
        );
        expect(onCard, findsNothing);
        final gesture = await tester.startGesture(tester.getCenter(card));
        final side = stored.$1 ? 1.0 : -1.0;
        for (var i = 0; i < 6; i++) {
          await gesture.moveBy(Offset(side * 20, 0));
          await tester.pump();
        }
        expect(onCard, findsOneWidget);
        // Back to the middle: nothing is graded.
        for (var i = 0; i < 6; i++) {
          await gesture.moveBy(Offset(side * -20, 0));
          await tester.pump(const Duration(milliseconds: 100));
        }
        await gesture.up();
        await tick(tester, times: 4);
        expect(progressRepo.saved, isEmpty);
      });
    }

    testWidgets('flashcard: in landscape with doubled text the card can be '
        'read, turned and graded', (tester) async {
      await openCards(tester);
      tester.view.physicalSize = const Size(568, 320) * 3;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.cartesCard)));
      await tick(tester, times: 4);
      expect(find.text('고양이'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.gradeKnew)));
      await tick(tester, times: 4);
      expect(await storedRating(tester), (true, 'good', 'flashcard'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('flashcard: on a wide screen an arrow never leaves the card '
        'for the way out', (tester) async {
      await openCards(tester);
      tester.view.physicalSize = const Size(1000, 800) * 3;
      await tester.pump();
      for (final key in [
        LogicalKeyboardKey.arrowRight,
        LogicalKeyboardKey.arrowLeft,
      ]) {
        await tester.sendKeyEvent(key);
        await tester.pump();
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tick(tester, times: 4);
      expect(find.text('고양이'), findsOneWidget);
      // While the graded card leaves, a second press does nothing either.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tick(tester, times: 4);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tick(tester, times: 4);
      expect(find.text('개'), findsOneWidget);
      expect(await storedRating(tester), (false, 'again', 'flashcard'));
    });

    testWidgets('flashcard: the answer stays for a moment under the stack', (
      tester,
    ) async {
      await openCards(tester);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.cartesCard)));
      await tick(tester, times: 4);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.gradeAgain)));
      await tick(tester, times: 4);
      expect(find.text('chien'), findsOneWidget);
      expect(find.text('고양이 · chat'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.text('고양이 · chat'), findsNothing);
      expect(find.text('chien'), findsOneWidget);
    });

    testWidgets('flashcard: under reduced motion the card leaves without '
        'moving', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await openCards(tester);
      final card = find.byKey(const ValueKey(WidgetKeys.cartesCard));
      await tester.tap(card);
      await tick(tester, times: 4);
      final place = tester.getCenter(card);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.gradeKnew)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.getCenter(card), place);
      await tick(tester, times: 4);
      expect(find.text('chien'), findsOneWidget);
    });
  });

  group('session course', () {
    Future<void> knowCard(WidgetTester tester, {bool known = true}) async {
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.cartesCard)));
      await tick(tester, times: 4);
      await tester.tap(
        find.byKey(
          ValueKey(known ? WidgetKeys.gradeKnew : WidgetKeys.gradeAgain),
        ),
      );
      await tick(tester, times: 4);
    }

    Future<List<QuizSessionsTableData>> sessions(WidgetTester tester) async =>
        (await tester.runAsync(
          () => db.quizSessionDao.getSessionsByUser('u'),
        ))!;

    Future<int> grades(WidgetTester tester) async =>
        (await tester.runAsync(() => db.reviewEventDao.getByUser('u')))!.length;

    testWidgets('a card passed without an answer comes back after the last '
        'card', (tester) async {
      final voice = _VoiceHarness();
      await pump(
        tester,
        mode: QuizMode.handsFree,
        words: [('chat', '고양이'), ('chien', '개')],
        voice: voice,
      );
      await tick(tester, times: 8);
      String shown() => tester.widget<StudyWord>(find.byType(StudyWord)).text;
      expect(shown(), 'chat');
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfSkip)));
      await tick(tester, times: 8);
      expect(shown(), 'chien');
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.hfSkip)));
      await tick(tester, times: 8);
      expect(shown(), 'chat');
      expect(
        find.text('quiz.review_tail'.tr(namedArgs: {'n': '1', 'm': '2'})),
        findsOneWidget,
      );
      expect(progressRepo.saved, isEmpty);
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 8));
    });

    testWidgets('Quitter in the middle of a session records no finished '
        'session', (tester) async {
      await pump(
        tester,
        mode: QuizMode.flashcard,
        words: [('chat', '고양이'), ('chien', '개')],
        account: signedIn,
      );
      await knowCard(tester);
      expect(find.text('chien'), findsOneWidget);
      await tester.tap(find.byTooltip('v3.quit'.tr()));
      await tick(tester, times: 4);
      expect(find.byType(QuizScreen), findsNothing);
      expect(await grades(tester), 1);
      expect(await sessions(tester), isEmpty);
    });

    testWidgets('the summary score counts the cards shown', (tester) async {
      final previousLocale = Intl.defaultLocale;
      Intl.defaultLocale = 'fr';
      addTearDown(() => Intl.defaultLocale = previousLocale);
      await pump(
        tester,
        mode: QuizMode.flashcard,
        words: [('chat', '고양이'), ('chien', '개'), ('pomme', '사과')],
        account: signedIn,
      );
      final shown = <String>[];
      for (final known in [true, false, true]) {
        shown.add(
          [
            'chat',
            'chien',
            'pomme',
          ].singleWhere((word) => find.text(word).evaluate().isNotEmpty),
        );
        await knowCard(tester, known: known);
      }
      expect(shown, ['chat', 'chien', 'pomme']);
      expect(find.byKey(const ValueKey(WidgetKeys.summary)), findsOneWidget);
      expect(find.text('67\u00a0%'), findsOneWidget);
      expect(
        find.text(
          'quiz.summary_correct_count'.tr(
            namedArgs: {'correct': '2', 'total': '3'},
          ),
        ),
        findsOneWidget,
      );
      final session = (await sessions(tester)).single;
      expect((session.correctCount, session.cardCount), (2, 3));
    });

    testWidgets('the summary lists the words to study, then the known ones', (
      tester,
    ) async {
      await pump(
        tester,
        mode: QuizMode.flashcard,
        words: [('chat', '고양이'), ('chien', '개'), ('pomme', '사과')],
        account: signedIn,
      );
      for (final known in [true, false, true]) {
        await knowCard(tester, known: known);
      }
      final toStudy = find.byKey(const ValueKey(WidgetKeys.summaryToStudy));
      final known = find.byKey(const ValueKey(WidgetKeys.summaryKnown));
      Finder inside(Finder part, String text) =>
          find.descendant(of: part, matching: find.text(text));
      expect(inside(toStudy, '개'), findsOneWidget);
      expect(inside(toStudy, 'chien'), findsOneWidget);
      expect(inside(known, '고양이 · 사과'), findsOneWidget);
      expect(
        tester.getTopLeft(toStudy).dy,
        lessThan(tester.getTopLeft(known).dy),
      );
    });

    testWidgets('the missed words open a dive on them, each once, and the '
        'summary waits', (tester) async {
      await pump(
        tester,
        mode: QuizMode.flashcard,
        entry: '/lists',
        words: [('chat', '고양이'), ('chien', '개'), ('pomme', '사과')],
        account: signedIn,
      );
      for (final known in [false, true, false]) {
        await knowCard(tester, known: known);
      }
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.summaryDive)));
      await tick(tester, times: 4);
      final missed = (await tester.runAsync(
        () => db.conceptDao.getConceptsByIds(dive!.conceptIds!),
      ))!;
      expect(dive!.pair, ('fr', 'ko'));
      final shown = <String>[];
      for (final id in dive!.conceptIds!) {
        final variants = (await tester.runAsync(
          () => db.conceptDao.getVariantsByConceptIds([id], 'fr'),
        ))!;
        shown.add(variants.single.word);
      }
      expect(missed, hasLength(2));
      expect(shown, ['chat', 'pomme']);

      expect(await tester.binding.handlePopRoute(), isTrue);
      await tick(tester, times: 4);
      expect(find.byKey(const ValueKey(WidgetKeys.summary)), findsOneWidget);
      expect(await grades(tester), 3);
      expect(await sessions(tester), hasLength(1));
    });

    testWidgets('nothing missed, no dive on the summary', (tester) async {
      await pump(
        tester,
        mode: QuizMode.flashcard,
        words: [('chat', '고양이')],
        account: signedIn,
      );
      await knowCard(tester);
      expect(find.byKey(const ValueKey(WidgetKeys.summary)), findsOneWidget);
      expect(find.byKey(const ValueKey(WidgetKeys.summaryDive)), findsNothing);
    });

    testWidgets('the exercises of a lesson offer no dive into the missed '
        'ones', (tester) async {
      await pump(
        tester,
        mode: QuizMode.typing,
        words: [],
        grammar: true,
        cardLimit: 1,
      );
      await tester.enterText(
        find.byKey(const ValueKey(WidgetKeys.ecrireInput)),
        '틀림',
      );
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.ecrireValidate)));
      await tick(tester, times: 4);
      await tester.tap(find.byKey(const ValueKey(WidgetKeys.feedbackContinue)));
      await tick(tester, times: 4);
      expect(
        find.byKey(const ValueKey(WidgetKeys.summaryToStudy)),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey(WidgetKeys.summaryDive)), findsNothing);
      expect(
        find.byKey(const ValueKey(WidgetKeys.summaryDone)),
        findsOneWidget,
      );
    });

    testWidgets('a finished session is recorded with its mode and direction', (
      tester,
    ) async {
      await pump(
        tester,
        mode: QuizMode.flashcard,
        words: [('chat', '고양이')],
        account: signedIn,
        direction: QuizDirectionChoice.koToFr,
      );
      expect(find.text('고양이'), findsOneWidget);
      await knowCard(tester);
      final session = (await sessions(tester)).single;
      expect(session.mode, QuizMode.flashcard.name);
      expect(session.direction, QuizDirectionChoice.koToFr.name);
      expect((session.correctCount, session.cardCount), (1, 1));
      // My sessions reads the same row back.
      final providers = ProviderScope.containerOf(
        tester.element(find.byType(QuizScreen)),
      );
      final history = providers.listen(quizHistoryProvider, (_, _) {});
      final shown = (await tester.runAsync(
        () => providers.read(quizHistoryProvider.future),
      ))!.single;
      history.close();
      expect(shown.mode, QuizMode.flashcard);
      expect(shown.direction, QuizDirectionChoice.koToFr);
      expect((shown.correctCount, shown.cardCount), (1, 1));
    });

    testWidgets('the Android back button in a session leaves without losing '
        'the grades', (tester) async {
      await pump(
        tester,
        mode: QuizMode.flashcard,
        entry: '/lists',
        words: [('chat', '고양이'), ('chien', '개')],
        account: signedIn,
      );
      await knowCard(tester);
      expect(find.text('chien'), findsOneWidget);
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tick(tester, times: 4);
      expect(find.byType(QuizScreen), findsNothing);
      expect(find.byKey(const ValueKey('open-quiz')), findsOneWidget);
      expect(await grades(tester), 1);
      expect(progressRepo.saved, hasLength(1));
      expect(await sessions(tester), isEmpty);
    });

    testWidgets('a session started before midnight and finished after counts '
        'for the day it ends', (tester) async {
      final day = DateTime(2026, 12, 6);
      var now = day.add(const Duration(hours: 23, minutes: 58));
      final learner = StateProvider<AppUser?>(
        (_) => AppUser(
          id: 'u',
          email: 'u@example.com',
          username: 'u',
          createdAt: _now,
        ),
      );
      await pump(
        tester,
        mode: QuizMode.flashcard,
        words: [('chat', '고양이'), ('chien', '개')],
        account: learner,
        clock: () => now,
        // V1: three local study days up to [day] (no server chain).
        studyDays: [
          day.subtract(const Duration(days: 2)),
          day.subtract(const Duration(days: 1)),
          day,
        ],
      );
      final providers = ProviderScope.containerOf(
        tester.element(find.byType(QuizScreen)),
      );
      final streak = providers.listen(displayedStreakProvider, (_, _) {});
      await knowCard(tester);
      expect(streak.read(), 3);

      now = day.add(const Duration(days: 1, minutes: 2));
      providers.invalidate(currentStudyDayProvider);
      await knowCard(tester);
      expect(find.byKey(const ValueKey(WidgetKeys.summary)), findsOneWidget);
      final next = day.add(const Duration(days: 1));
      expect(
        await tester.runAsync(() => db.quizSessionDao.hasStudyDay('u', next)),
        isTrue,
      );
      for (var i = 0; i < 10 && streak.read() != 4; i++) {
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tick(tester);
      }
      expect(streak.read(), 4);
      streak.close();
      await unmountScreen(tester);
      await tester.pump(const Duration(seconds: 1));
    });
  });
}

/// Fixed pumps — the screen animates forever, so pumpAndSettle can't be used.
Future<void> tick(WidgetTester tester, {int times = 1}) async {
  for (var i = 0; i < times; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

Future<void> tapIfPresent(WidgetTester tester, String key) async {
  final f = find.byKey(ValueKey(key));
  if (f.evaluate().isNotEmpty) {
    await tester.tap(f);
    await tick(tester, times: 4);
  }
}
