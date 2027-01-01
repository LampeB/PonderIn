/// Stable widget-key strings shared between the app and the E2E (Patrol) tests.
///
/// Selecting by key (not localized text) keeps the test steps robust against
/// copy/translation changes. Both sides reference these constants, so a rename
/// is caught by the compiler instead of silently breaking a test.
///
/// Plain strings only (no layer imports) so this stays usable from anywhere.
abstract final class WidgetKeys {
  // ── Bottom nav ─────────────────────────────────────────────────────────────
  /// Bottom-nav tab by destination name: `home` | `lists` | `path` |
  /// `pond` | `profile`.
  static String navTab(String name) => 'nav.tab.$name';

  // ── Screen roots ───────────────────────────────────────────────────────────
  // One per destination, on the screen's top-level Scaffold, so a test can
  // assert *which* screen is showing without matching localized text.
  static const screenHome = 'screen.home';
  static const screenLists = 'screen.lists';
  static const screenListDetail = 'screen.list_detail';
  static const screenStartSession = 'screen.start_session';
  static const screenSocial = 'screen.social';
  static const screenProfile = 'screen.profile';
  static const screenPond = 'screen.pond';
  static const screenSessions = 'screen.sessions';
  static const screenPastSession = 'screen.past_session';
  static const screenVoice = 'screen.voice';
  static const settingsLanguageClose = 'settings.language.close';
  static const screenNotifications = 'screen.notifications';
  // Retained for the legacy Home screen, which remains covered by widget tests.
  // The active Parcours home does not render this control; notifications are
  // reached from Profile and exercised there by Patrol.
  static const homeBell = 'home.bell';
  static const screenPaywall = 'screen.paywall';
  static const screenImport = 'screen.import';
  static const screenNotFound = 'screen.not_found';
  static const notFoundHome = 'not_found.home';

  // ── Home ───────────────────────────────────────────────────────────────────
  static const homePairPicker = 'home.pair_picker';
  static const todayStart = 'today.start';
  static const todayChange = 'today.change';
  static const todayDive = 'today.dive';
  static const todayOther = 'today.other';
  static const todayLesson = 'today.lesson';
  static const reviewDueRetry = 'review.due.retry';
  static const splashRetry = 'splash.retry';
  static const screenSplash = 'screen.splash';
  static const screenFirstLaunch = 'screen.first_launch';
  static const firstLaunchPair = 'first_launch.pair';
  static const firstLaunchStart = 'first_launch.start';
  static const homeListsRetry = 'home.lists.retry';
  static const homeLessonsRetry = 'home.lessons.retry';
  static String homePair(String langA, String langB) =>
      'home.pair.$langA-$langB';

  // ── Pond ───────────────────────────────────────────────────────────────────
  static const pondWords = 'pond.words';
  static const pondRules = 'pond.rules';
  static const pondInfo = 'pond.info'; // what the leaf touched last is
  static const pondRetry = 'pond.retry';
  static const pondLists = 'pond.lists';

  /// The leaf of a word (concept id) or of a grammar rule.
  static String pondPad(String id) => 'pond.pad.$id';

  // ── Me ─────────────────────────────────────────────────────────────────────
  static String profileFigure(String name) => 'profile.figure.$name';
  static const profileBestStreak = 'profile.best_streak';
  static const profilePair = 'profile.pair';
  static const profileStackSize = 'profile.stack_size';
  static String stackSize(int count) => 'profile.stack_size.$count';
  static const profileRipples = 'profile.ripples';
  static const profileLanguage = 'profile.language';
  static const profileTileSessions = 'profile.tile.sessions';
  static const profileTileVoice = 'profile.tile.voice';
  static const profileTileNotifications = 'profile.tile.notifications';
  static const profileSignOut = 'profile.tile.sign_out';

  // ── My sessions, Reminders ─────────────────────────────────────────────────
  static const sessionsRetry = 'sessions.retry';
  static const sessionsTotals = 'sessions.totals';
  static const sessionsMastered = 'sessions.mastered';
  static String sessionRow(String id) => 'sessions.row.$id';
  static const reminderDaily = 'reminders.daily';
  static const reminderStreak = 'reminders.streak';
  static const reminderPreview = 'reminders.preview';

  // ── Session set-up ─────────────────────────────────────────────────────────
  static const startSessionStart = 'ss.start';
  static const startSource = 'ss.source';
  static const startCountRetry = 'ss.count.retry';
  static String startList(String listId) => 'ss.list.$listId';
  static const startStudiedRetry = 'ss.studied.retry';
  static String startStudyGroup(bool studied) => 'ss.study_group.$studied';
  static String startQuizType(String modeName) => 'ss.quiz.$modeName';
  static String startDirection(String dirName) => 'ss.dir.$dirName';
  static String startCount(int n) => 'ss.count.$n';

  // ── Study modes ────────────────────────────────────────────────────────────
  static const micButton = 'mic_button'; // pre-existing; kept for compatibility
  static const voiceReveal = 'study.voice.reveal';
  static const voiceKeyboard = 'study.voice.keyboard';
  static const voiceInput = 'study.voice.input';
  static const voiceValidate = 'study.voice.validate';
  static const voiceListening = 'study.voice.listening';
  static const voiceAnalyzing = 'study.voice.analyzing';
  static const cartesCard = 'study.cartes.card';
  static const cartesListen = 'study.cartes.listen';
  static const cartesBanner = 'study.cartes.banner';
  static const gradeAgain = 'study.grade.again';
  static const gradeKnew = 'study.grade.knew';
  static const ecrireInput = 'study.ecrire.input';
  static const ecrireValidate = 'study.ecrire.validate';
  static const quizPrompt = 'study.prompt';

  // ── Verdict: on a card, which fills the page in Hands-free ───────
  static const feedbackCorrect = 'study.feedback.correct';
  static const feedbackWrong = 'study.feedback.wrong';
  static const feedbackPlayAudio = 'feedback.play_audio';
  static const feedbackContinue = 'study.feedback.continue';

  // ── Hands-free controls ────────────────────────────────────────────────────
  static const hfRepeat = 'study.hf.repeat';
  static const hfSkip = 'study.hf.skip';
  static const hfPause = 'study.hf.pause';
  static const hfResume = 'study.hf.resume';
  static const hfQuit = 'study.hf.quit';
  static const hfCue = 'study.hf.cue';

  // ── Whisper model consent (V1-23) ──────────────────────────────────────────
  static const whisperConsentDownload = 'study.whisper_consent.download';
  static const whisperConsentRefuse = 'study.whisper_consent.refuse';

  // ── Online speech service consent (VOICE-19) ──────────────────────────────
  static const onlineSpeechAccept = 'study.online_speech.accept';
  static const onlineSpeechRefuse = 'study.online_speech.refuse';
  static const speechUnavailable = 'study.speech_unavailable';
  static const speechModelStatus = 'speech_model.status';
  static const speechModelRetry = 'speech_model.retry';
  static const speechModelStart = 'speech_model.start';

  // ── Summary ────────────────────────────────────────────────────────────────
  static const summary = 'summary';
  static const summaryRestart = 'summary.restart';
  static const summaryDone = 'summary.done';
  static const summaryDive = 'summary.dive';
  static const summaryToStudy = 'summary.to_study';
  static const summaryKnown = 'summary.known';

  // ── Dive ───────────────────────────────────────────────────────────────────
  static const screenDive = 'screen.dive';
  static const diveSurface = 'dive.surface'; // leaves, at any word
  static const diveListen = 'dive.listen';
  static const diveListenExample = 'dive.listen_example';
  static const diveInput = 'dive.input';
  static const diveCheck = 'dive.check';
  static const diveVerdict = 'dive.verdict';
  static const diveNext = 'dive.next'; // the next word, or back after the last
  static const diveRetry = 'dive.retry';

  // ── Lists screen + create/rename dialog ────────────────────────────────────
  static const listsFab = 'lists.fab'; // "Nouvelle liste"
  static const listNameField = 'lists.name_field'; // create/rename text field
  static const listNameConfirm = 'lists.name_confirm'; // create/rename confirm
  static const listDeleteConfirm = 'lists.delete_confirm';
  static const listsImport = 'lists.import';
  static const listsCurrent = 'lists.current'; // the large card
  static const listsViewCurrent = 'lists.current.view';
  static const listsRetry = 'lists.retry';

  /// The one button that studies a list, on its card and in its detail.
  static const listStudy = 'list.study';

  // ── List detail: word management ───────────────────────────────────────────
  static const listDetailBack = 'list_detail.back';
  static const listDetailAddWord = 'list_detail.add_word';
  static const listDetailHandsFree = 'list_detail.menu.hands_free';
  static const listDetailMenu = 'list_detail.menu'; // ⋮ menu
  static const listDetailConfigure = 'list_detail.configure';
  static const listDetailEdit = 'list_detail.edit'; // edit mode, on and off
  static const listDetailRename = 'list_detail.rename';
  static const listDetailDelete = 'list_detail.delete';
  static const listDetailExport = 'list_detail.menu.export';
  static const listDetailShareLink = 'list_detail.menu.share_link';
  static const listDetailAiSuggestItem = 'list_detail.menu.ai_suggest';
  static const listDetailAiAddSelected = 'list_detail.ai.add_selected';
  static const addWordFr = 'word.add.fr';
  static const addWordKo = 'word.add.ko';
  static const addWordConfirm = 'word.add.confirm';
  static const addWordAiSuggest = 'word.add.ai_suggest';
  static const editWordFr = 'word.edit.fr';
  static const editWordKo = 'word.edit.ko';
  static const editWordConfirm = 'word.edit.confirm';
  static const deleteWordConfirm = 'word.delete.confirm';

  /// Per-tile edit / delete icons (visible only in edit mode), keyed by the
  /// tile's current French word so a step can target a specific word.
  static String conceptEditIcon(String frWord) => 'word.tile.edit.$frWord';
  static String conceptDeleteIcon(String frWord) => 'word.tile.delete.$frWord';
  static String conceptMenu(String frWord) => 'word.tile.menu.$frWord';

  // ── Session setup: lesson, vocabulary sources ────────────────────────────
  static String startSmart(String name) =>
      'ss.smart.$name'; // 'due' | 'inprogress'
  // The Path: a lily pad per lesson and per group of Level 0.
  static const screenPath = 'screen.path';
  static const pathTestLevel = 'path.test_level';
  static const pathHangulTable = 'path.hangul_table';
  static const pathLessonsRetry = 'path.lessons.retry';
  static const pathScriptRetry = 'path.script.retry';
  static String pathPad(String id) => 'path.pad.$id';
  static const screenGrammarLesson = 'screen.grammar_lesson';
  static String grammarRuleCard(String id) => 'grammar.rule.$id';
  static String grammarRuleStart(String id) => 'grammar.rule.start.$id';
  static String grammarRuleOpenLesson(String id) => 'grammar.rule.lesson.$id';

  /// The greyed button of a locked lesson.
  static String grammarRuleClosedLesson(String id) => 'grammar.rule.closed.$id';

  /// Tappable prerequisite row on a locked grammar lesson. [token] is the
  /// stable curriculum-list id, not its localized display name.
  static String grammarPrerequisiteList(String token) =>
      'grammar.prerequisite.$token';
  static String startRule(String ruleId) => 'ss.rule.$ruleId';
  static String startRuleSummary(String ruleId) => 'ss.rule.summary.$ruleId';
  static const startGrammarBlocked = 'ss.grammar.blocked';
  static const startGrammarPrerequisite = 'ss.grammar.prerequisite';
  static const grammarLessonPrevious = 'grammar.lesson.previous';
  static const grammarLessonNext = 'grammar.lesson.next';
  static const grammarLessonPractice = 'grammar.lesson.practice';
  static const lessonSummaryOpen = 'lesson.summary.open';
  static const lessonSummary = 'lesson.summary';
  static String lessonCheckChoice(int index) => 'lesson.check.choice.$index';
  static const lessonCheckVerdict = 'lesson.check.verdict';

  // Niveau 0 writing course.
  static const screenScriptPractice = 'screen.script_practice';
  static String scriptCluster(String id) => 'script.cluster.$id';
  static String scriptLetters(String id) => 'script.letters.$id';
  static const scriptLettersSheet = 'script.letters';
  static String scriptPractice(String id) => 'script.practice.$id';
  static String scriptChoice(int index) => 'script.choice.$index';
  static String scriptChip(int index) => 'script.chip.$index';
  static const scriptClear = 'script.clear';
  static const scriptCheck = 'script.check';
  static const scriptVerdict = 'script.verdict';
  static const scriptNext = 'script.next';
  static const scriptResult = 'script.result';
  static const scriptDone = 'script.done';

  // ── Auth flows (sign-out, password reset) ──────────────────────────────────
  static const screenWelcome = 'screen.welcome';
  static const signOutConfirm = 'profile.signout.confirm';
  static const authForgotPassword = 'auth.forgot_password';
  static const authResetEmail = 'auth.reset.email';
  static const authResetSend = 'auth.reset.send';
  static const authResetSuccess = 'auth.reset.success';
  static const authResetError = 'auth.reset.error';
  static const authSignupConfirmation = 'auth.signup.confirmation';
}
