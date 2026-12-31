import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:patrol/patrol.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ponderin/core/errors/failure.dart';
import 'package:ponderin/core/stt_simulator.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/data/seed/starter_seeder.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import 'package:ponderin/presentation/providers/profile/local_profile_provider.dart';
import 'package:ponderin/presentation/providers/test_tools/test_tools_providers.dart';
import 'test_helpers.dart';

/// Shared Patrol config for the whole E2E suite.
///
/// Uses the default `trySettle` policy. This is correct *now that the app
/// freezes its study/social animations under TEST_MODE* — with no perpetual
/// ticker, `pumpAndSettle` completes in ~one frame, so actions stay fast AND we
/// keep proper settling between steps. (We briefly used `noSettle` to dodge the
/// never-settling animations; that introduced races — e.g. `enterText` +
/// validate firing before the text registered — so it's reverted.)
const kFastSettle = PatrolTesterConfig(printLogs: true);

/// Quiz input modes. Names match the app's `QuizMode` enum, so they line up with
/// the widget keys (`WidgetKeys.startQuizType(quiz.name)`).
enum Quiz { voice, flashcard, typing, handsFree }

/// Study directions. Names match the app's `QuizDirectionChoice` enum.
enum Dir { frToKo, koToFr, both }

/// App screens, each identified by the stable key on its root Scaffold
/// (`WidgetKeys.screen*`). Used by `then.onScreen(...)` to assert arrival.
enum Screen {
  welcome,
  home,
  lists,
  listDetail,
  startSession,
  path,
  pond,
  grammarLesson,
  profile,
  sessions,
  voice,
  notifications,
  paywall,
  importLink,
}

/// Bottom-nav destinations. Names match `WidgetKeys.navTab(name)`.
enum NavTab { home, path, pond, lists, profile }

/// Tappable navigation tiles on the Profile screen.
enum ProfileTile { sessions, voice, notifications, signOut }

/// Maps a [Screen] to the widget-key on its root Scaffold.
String _screenRootKey(Screen s) => switch (s) {
  Screen.welcome => WidgetKeys.screenWelcome,
  Screen.home => WidgetKeys.screenHome,
  Screen.lists => WidgetKeys.screenLists,
  Screen.listDetail => WidgetKeys.screenListDetail,
  Screen.startSession => WidgetKeys.screenStartSession,
  Screen.path => WidgetKeys.screenPath,
  Screen.pond => WidgetKeys.screenPond,
  Screen.grammarLesson => WidgetKeys.screenGrammarLesson,
  Screen.profile => WidgetKeys.screenProfile,
  Screen.sessions => WidgetKeys.screenSessions,
  Screen.voice => WidgetKeys.screenVoice,
  Screen.notifications => WidgetKeys.screenNotifications,
  Screen.paywall => WidgetKeys.screenPaywall,
  Screen.importLink => WidgetKeys.screenImport,
};

/// Maps a [ProfileTile] to its widget-key.
String _profileTileKey(ProfileTile t) => switch (t) {
  ProfileTile.sessions => WidgetKeys.profileTileSessions,
  ProfileTile.voice => WidgetKeys.profileTileVoice,
  ProfileTile.notifications => WidgetKeys.profileTileNotifications,
  ProfileTile.signOut => WidgetKeys.profileSignOut,
};

/// Readable E2E steps grouped Given / When / Then. Each step does ONE thing and
/// is named for it, so a scenario reads top-to-bottom like a description of the
/// user's actions. Usage:
///
/// ```dart
/// final app = Steps($);
/// await app.given.appOpen();
/// await app.when.opensStartASession();
/// await app.then.sessionScoreIs(percent: 100);
/// ```
class Steps {
  Steps(this.$)
    : given = GivenSteps($),
      when = WhenSteps($),
      then = ThenSteps($);

  final PatrolIntegrationTester $;
  final GivenSteps given;
  final WhenSteps when;
  final ThenSteps then;
}

ProviderContainer _container(PatrolIntegrationTester $) =>
    ProviderScope.containerOf($.tester.element(find.byType(MaterialApp)));

Future<void> _grantMicIfAsked(PatrolIntegrationTester $) async {
  if (SttSimulator.isOn) return; // simulated runs never request the mic
  if (await $.platform.mobile.isPermissionDialogVisible()) {
    await $.platform.mobile.grantPermissionWhenInUse();
    await $.pump(const Duration(milliseconds: 500));
  }
}

// ── GIVEN — preconditions ─────────────────────────────────────────────────────

class GivenSteps {
  GivenSteps(this.$);
  final PatrolIntegrationTester $;

  /// The app, as just installed, is open on its home screen: V1 has no account.
  Future<void> appOpen() => launchApp($);

  /// A fresh list [name] exists with exactly one word. [french]/[korean] are
  /// legacy parameter names for its first/second language; [langA]/[langB]
  /// carry the real pair, so this fixture also supports EN→KO and KO→FR.
  /// Seeded via the provider layer (fast, and avoids the add-word dialog) after
  /// removing any stale list of the same name.
  Future<void> aListWithOneWord({
    required String name,
    required String french,
    required String korean,
    String langA = 'fr',
    String langB = 'ko',
  }) async {
    await deleteListsByName($, name);
    final actions = _container($).read(listActionsProvider.notifier);
    final listId = (await actions.createList(
      name,
      null,
      langA: langA,
      langB: langB,
    )).valueOrNull?.id;
    if (listId == null) {
      throw StateError('Could not create list "$name".');
    }
    final added = await actions.addConcept(
      listId: listId,
      wordA: french,
      wordB: korean,
    );
    if (!added.isSuccess) throw StateError('Could not seed word in "$name".');
    final concepts = await _container($)
        .read(vocabularyRepositoryProvider)
        .watchConcepts(listId)
        .first
        .timeout(const Duration(seconds: 15));
    if (concepts.length != 1) {
      throw StateError('Expected exactly one fixture concept.');
    }
    final variants = await _container(
      $,
    ).read(vocabularyRepositoryProvider).getVariants(concepts.single.id);
    final words = variants.valueOrNull;
    if (words == null ||
        !words.any((v) => v.word == french && v.langCode == langA) ||
        !words.any((v) => v.word == korean && v.langCode == langB)) {
      throw StateError(
        'Fixture word variants do not match the requested pair.',
      );
    }
    await $.pump(const Duration(milliseconds: 800)); // let the streams settle
  }

  /// Speech recognition will return the card's correct word for every answer.
  Future<void> theLearnerWillAnswerCorrectly() async =>
      SttSimulator.mode = SttSimulator.correct;

  /// Speech recognition will return a wrong word for every answer.
  Future<void> theLearnerWillAnswerIncorrectly() async =>
      SttSimulator.mode = SttSimulator.wrong;

  /// No list named [name] exists.
  Future<void> noListNamed(String name) => deleteListsByName($, name);

  /// A clean slate: deletes EVERY existing list via the data layer (no UI).
  Future<void> aCleanSlate() => deleteAllLists($);

  /// Seeds the real production French → Korean starter curriculum. TEST_MODE
  /// intentionally skips automatic seed data, so a prerequisite E2E invokes
  /// the same [StarterSeeder] the app uses in production, with its per-pair
  /// idempotency flag reset after the isolated test cleanup.
  Future<void> theFrenchKoreanStarterCurriculum() async {
    await deleteAllLists($);
    final container = _container($);
    final profileId = container.read(localOwnerIdProvider);
    if (profileId == null) {
      throw StateError('Starter curriculum E2E needs the local profile.');
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(StarterSeeder.flagKeyFor(profileId, 'fr', 'ko'));
    await container.read(starterSeederProvider).ensureSeededForPair('fr', 'ko');

    container.invalidate(myListsProvider);
    final lists = await container.read(myListsProvider.future);
    for (final token in _requiredFrenchKoreanStarterTokens) {
      final found = lists.any(
        (list) =>
            list.seedId?.startsWith('$token:fr>ko') == true &&
            list.langB == 'ko',
      );
      if (!found) {
        throw StateError('Starter fixture did not create $token.');
      }
    }
    await $.pump(const Duration(milliseconds: 700));
  }

  /// Persists graduated FSRS progress for every concept in one production
  /// starter list, through the same service as the hidden test tools screen
  /// (docs/test-tools.md). Grammar availability still reads the resulting data
  /// through `getListStats` → `ruleStatusesProvider`; no RuleStatus is
  /// overridden.
  Future<void> theStarterListIsKnown(String token) async {
    final container = _container($);
    container.invalidate(myListsProvider);
    final lists = await container.read(myListsProvider.future);
    final list = lists.firstWhere(
      (list) =>
          list.seedId?.startsWith('$token:fr>ko') == true && list.langB == 'ko',
    );
    await container.read(markListKnownProvider)(list);
  }
}

const _requiredFrenchKoreanStarterTokens = [
  'starter-greetings',
  'starter-food',
  'starter-daily-life',
];

// ── WHEN — actions ────────────────────────────────────────────────────────────

class WhenSteps {
  WhenSteps(this.$);
  final PatrolIntegrationTester $;

  /// Opens the retained setup route. The V0 footer deliberately has no raised
  /// study button; the visible Parcours entry is built in the next step.
  Future<void> opensStartASession() async {
    // MaterialApp is above GoRouter's inherited scope. Resolve the context from
    // whichever route is currently mounted, rather than assuming the
    // learner is on Home: the UI-driven flows arrive here from Lists too.
    final routeRoot = <Finder>[
      find.byKey(const ValueKey(WidgetKeys.screenHome)),
      find.byKey(const ValueKey(WidgetKeys.screenLists)),
      find.byKey(const ValueKey(WidgetKeys.screenListDetail)),
      find.byKey(const ValueKey(WidgetKeys.screenPath)),
      find.byKey(const ValueKey(WidgetKeys.screenSessions)),
      find.byKey(const ValueKey(WidgetKeys.screenProfile)),
    ].firstWhere((finder) => finder.evaluate().isNotEmpty);
    final context = $.tester.element(routeRoot);
    GoRouter.of(context).go('/start-session');
    await $.pump(const Duration(milliseconds: 300));
    await $(
      find.byKey(const ValueKey(WidgetKeys.startSessionStart)),
    ).waitUntilVisible(timeout: const Duration(seconds: 30));
  }

  /// Starts the session of Today's large card, with the last mode used.
  Future<void> startsTodaysSession() => _tapInView(WidgetKeys.todayStart);

  /// Opens the Path from the current lesson of Today.
  Future<void> opensTodaysLesson() => _tapInView(WidgetKeys.todayLesson);

  /// Waits for the widget with this [key], brings it into view and taps it.
  Future<void> _tapInView(String key) => _tapFound(find.byKey(ValueKey(key)));

  Future<void> _tapFound(Finder target) async {
    await $(target).waitUntilExists(timeout: const Duration(seconds: 30));
    await $.tester.ensureVisible(target);
    await $.pump(const Duration(milliseconds: 300));
    await $(target).tap();
  }

  /// Taps a V0 bottom-nav tab. The nav bar stays visible on these screens.
  Future<void> tapsNavTab(NavTab tab) async {
    await $(find.byKey(ValueKey(WidgetKeys.navTab(tab.name)))).tap();
    await $.pump(const Duration(milliseconds: 600));
  }

  /// Opens a list's detail screen by tapping its card (from the Lists screen).
  Future<void> opensList(String name) async {
    await $(find.text(name)).tap();
    await $.pump(const Duration(milliseconds: 600));
  }

  /// Opens a Profile navigation tile (Stats / Settings / Notifications / Sign out).
  /// Scrolls it into view first — the lower tiles sit below the fold.
  Future<void> opensProfileTile(ProfileTile tile) async {
    final f = find.byKey(ValueKey(_profileTileKey(tile)));
    await $(f).scrollTo();
    await $(f).tap();
    await $.pump(const Duration(milliseconds: 600));
  }

  /// On a locked grammar card, opens its exact prerequisite vocabulary list.
  Future<void> opensGrammarPrerequisite({
    required String ruleId,
    required String token,
  }) async {
    await _opensPad(ruleId);
    final card = find.byKey(ValueKey(WidgetKeys.grammarRuleCard(ruleId)));
    await $(card).scrollTo();
    await $(card).waitUntilVisible(timeout: const Duration(seconds: 30));
    final prerequisite = find.byKey(
      ValueKey(WidgetKeys.grammarPrerequisiteList(token)),
    );
    await $(prerequisite).scrollTo();
    await $(prerequisite).tap();
  }

  /// Touches the lily pad of a lesson on the Path: its card opens beside it.
  Future<void> _opensPad(String ruleId) async {
    final pad = find.byKey(ValueKey(WidgetKeys.pathPad(ruleId)));
    await $(pad).scrollTo();
    await $(pad).tap();
  }

  /// Opens an unlocked lesson reader from its card on the Path.
  Future<void> opensGrammarLesson(String ruleId) async {
    await _opensPad(ruleId);
    final open = find.byKey(ValueKey(WidgetKeys.grammarRuleOpenLesson(ruleId)));
    await $(open).scrollTo();
    await $(open).tap();
  }

  // ── List & word management (UI-driven, not provider-seeded) ─────────────────

  /// Pumps until [finder] disappears — e.g. a dialog's keyed confirm button
  /// after a submit. A bounded poll (no pumpAndSettle, which can hang on
  /// the streams emitting after each write).
  Future<void> _waitUntilGone(
    Finder finder, {
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (finder.evaluate().isNotEmpty) {
      if (DateTime.now().isAfter(deadline)) {
        fail('still on screen after ${timeout.inSeconds} s: $finder');
      }
      await $.pump(const Duration(milliseconds: 150));
    }
    await $.pump(const Duration(milliseconds: 300));
  }

  /// Types [text] in the field under [key], and checks that it stays there: a
  /// field that has just taken the focus can be given its old text back by the
  /// keyboard of the phone, and the form would then save it.
  Future<void> _fills(String key, String text) async {
    final field = find.byKey(ValueKey(key));
    await $(field).waitUntilVisible(timeout: const Duration(seconds: 15));
    final typed = find.descendant(
      of: field,
      matching: find.byWidgetPredicate(
        (widget) => widget is EditableText && widget.controller.text == text,
      ),
    );
    for (var attempt = 0; attempt < 5; attempt++) {
      await $(field).enterText(text);
      await $.pump(const Duration(milliseconds: 500));
      if (typed.evaluate().isNotEmpty) return;
    }
    fail('"$text" does not stay in the field $key');
  }

  /// Creates a vocabulary list via the button and its name dialog (must be on Lists).
  Future<void> createsList(String name) async {
    await $(find.byKey(const ValueKey(WidgetKeys.listsFab))).tap();
    await _fills(WidgetKeys.listNameField, name);
    await $(find.byKey(const ValueKey(WidgetKeys.listNameConfirm))).tap();
    await _waitUntilGone(
      find.byKey(const ValueKey(WidgetKeys.listNameConfirm)),
    );
    await $(
      find.text(name),
    ).waitUntilVisible(timeout: const Duration(seconds: 30));
  }

  /// Adds a word ([fr]/[ko]) via the add-word dialog (must be in List Detail).
  Future<void> addsWord(String fr, String ko) async {
    await $(find.byKey(const ValueKey(WidgetKeys.listDetailAddWord))).tap();
    await _fills(WidgetKeys.addWordFr, fr);
    await _fills(WidgetKeys.addWordKo, ko);
    await $(find.byKey(const ValueKey(WidgetKeys.addWordConfirm))).tap();
    await _waitUntilGone(find.byKey(const ValueKey(WidgetKeys.addWordConfirm)));
  }

  /// Switches List Detail into edit mode (reveals per-word edit/delete icons).
  Future<void> entersEditMode() async {
    await $(find.byKey(const ValueKey(WidgetKeys.listDetailEdit))).tap();
    await $.pump(const Duration(milliseconds: 400));
  }

  /// Edits the word whose French side is [fromFr], replacing it with
  /// [toFr]/[toKo]. Requires edit mode (see [entersEditMode]).
  Future<void> editsWord({
    required String fromFr,
    required String toFr,
    required String toKo,
  }) async {
    await $(find.byKey(ValueKey(WidgetKeys.conceptMenu(fromFr)))).tap();
    await $(find.byKey(ValueKey(WidgetKeys.conceptEditIcon(fromFr)))).tap();
    await _fills(WidgetKeys.editWordFr, toFr);
    await _fills(WidgetKeys.editWordKo, toKo);
    await $(find.byKey(const ValueKey(WidgetKeys.editWordConfirm))).tap();
    await _waitUntilGone(
      find.byKey(const ValueKey(WidgetKeys.editWordConfirm)),
    );
  }

  /// Deletes the word whose French side is [fr] (the menu of the word, then confirm).
  /// Requires edit mode (see [entersEditMode]).
  Future<void> deletesWord(String fr) async {
    await $(find.byKey(ValueKey(WidgetKeys.conceptMenu(fr)))).tap();
    await $(find.byKey(ValueKey(WidgetKeys.conceptDeleteIcon(fr)))).tap();
    final confirm = find.byKey(const ValueKey(WidgetKeys.deleteWordConfirm));
    await $(confirm).waitUntilVisible(timeout: const Duration(seconds: 15));
    await $(confirm).tap();
    await _waitUntilGone(confirm);
  }

  /// Leaves List Detail via its back button (returns to Lists).
  Future<void> leavesListDetail() async {
    await $(find.byKey(const ValueKey(WidgetKeys.listDetailBack))).tap();
    await $.pump(const Duration(milliseconds: 600));
  }

  /// Prepares a session of French → [targetLanguage].
  Future<void> choosesLanguage(String targetLanguage) async {
    await choosesLanguagePair('fr', targetLanguage);
  }

  /// Prepares a session of an exact source → target pair, as Today opens it,
  /// asked from the source to the target. A scenario that needs another
  /// direction calls [choosesDirection] after it.
  Future<void> choosesLanguagePair(
    String sourceLanguage,
    String targetLanguage,
  ) async {
    final screen = find.byKey(const ValueKey(WidgetKeys.screenStartSession));
    GoRouter.of(
      $.tester.element(screen),
    ).go('/start-session?langA=$sourceLanguage&langB=$targetLanguage');
    await $(
      '${sourceLanguage.toUpperCase()} → ${targetLanguage.toUpperCase()}',
    ).waitUntilVisible(timeout: const Duration(seconds: 30));
    await choosesDirection(Dir.frToKo);
  }

  /// Picks the list to study in the sheet that [choosesLanguagePair]'s pair
  /// offers. The list's name can also be the one already chosen, behind.
  Future<void> choosesList(String name) async {
    await _tapInView(WidgetKeys.startSource);
    await _tapFound(
      find.descendant(of: find.byType(BottomSheet), matching: find.text(name)),
    );
    await _waitUntilGone(find.byType(BottomSheet));
  }

  /// Picks the quiz input mode (voice / flashcard / typing / hands-free).
  Future<void> choosesQuizType(Quiz quiz) =>
      _tapInView(WidgetKeys.startQuizType(quiz.name));

  /// Picks the study direction (FR→KO / KO→FR / both).
  Future<void> choosesDirection(Dir dir) =>
      _tapInView(WidgetKeys.startDirection(dir.name));

  /// Picks how many cards the session has at most, in place of
  /// `TEST_CARD_LIMIT`. A session never repeats a card to reach it.
  Future<void> choosesCardCount(int n) => _tapInView(WidgetKeys.startCount(n));

  /// Taps Commencer to start the session (grants the mic on real-STT runs).
  Future<void> startsTheSession() async {
    await $(find.byKey(const ValueKey(WidgetKeys.startSessionStart))).tap();
    await _grantMicIfAsked($);
  }

  /// Answers every card by voice until the session ends: taps the mic once per
  /// card, then Continue on its verdict. The answer's correctness comes from the
  /// `given.theLearnerWillAnswer…` step set earlier.
  Future<void> answersEachCardByVoice() async {
    final summary = find.byKey(const ValueKey(WidgetKeys.summary));
    final mic = find.byKey(const ValueKey(WidgetKeys.micButton));
    final next = find.byKey(const ValueKey(WidgetKeys.feedbackContinue));
    await $(mic).waitUntilVisible(timeout: const Duration(seconds: 30));
    for (var i = 0; i < 120; i++) {
      if (summary.evaluate().isNotEmpty) return; // reached the summary
      if (mic.evaluate().isNotEmpty) {
        await $(mic).tap();
        await _grantMicIfAsked($);
      } else if (next.evaluate().isNotEmpty) {
        await $(next).tap();
      }
      await $.pump(const Duration(milliseconds: 1200));
    }
  }

  /// Flashcards: flip and swipe every card right for "Je savais" until the
  /// session ends. This mirrors the V3 flashcard interaction; it has no grade
  /// buttons or intermediate verdict screen.
  Future<void> answersEachCardAsKnown() => _swipeEachFlashcard(knew: true);

  /// Flashcards: flip and swipe every card left for "Pas encore".
  Future<void> answersEachCardAsForgotten() => _swipeEachFlashcard(knew: false);

  Future<void> _swipeEachFlashcard({required bool knew}) async {
    final summary = find.byKey(const ValueKey(WidgetKeys.summary));
    final card = find.byKey(const ValueKey(WidgetKeys.cartesCard));
    await $(card).waitUntilVisible(timeout: const Duration(seconds: 30));
    for (var i = 0; i < 120; i++) {
      if (summary.evaluate().isNotEmpty) return;
      await $(card).tap(); // front → flip and reveal the answer
      // The V3 card turn takes ~1 s. Swiping before its reverse side is active
      // intentionally does nothing, so wait for the same fixed duration as the
      // widget-level interaction test.
      await $.pump(const Duration(seconds: 1));
      // Use Patrol's device gesture instead of a widget-test fling. The latter
      // can finish before LiveTestWidgetsFlutterBinding forwards its final drag
      // update to the V3 GestureDetector on a physical emulator.
      await $.platform.mobile.swipe(
        from: const Offset(.5, .55),
        to: Offset(knew ? .94 : .06, .55),
        steps: 24,
      );
      // The peel animation waits 460 ms before the provider advances. Keep a
      // margin so we always interact with the next physical card in the stack.
      await $.pump(const Duration(seconds: 1));
    }
  }

  /// Typing: enter [word] and validate on every card until the session ends.
  Future<void> typesCorrectAnswerForEachCard(String word) =>
      _typeEachCard(word);

  /// Typing: enter a deliberately wrong answer on every card.
  Future<void> typesWrongAnswerForEachCard() => _typeEachCard('___nope___');

  /// Typing: enter [text] and validate exactly ONE card, then stop on the
  /// verdict (does NOT tap Continue). Pair with `then.verdictIs…` to
  /// assert the per-card feedback. Typing's verdict waits for Continue, so it persists.
  Future<void> typesAnswerForOneCard(String text) async {
    final input = find.byKey(const ValueKey(WidgetKeys.ecrireInput));
    await $(input).waitUntilVisible(timeout: const Duration(seconds: 30));
    await $(input).enterText(text);
    await $(find.byKey(const ValueKey(WidgetKeys.ecrireValidate))).tap();
    await $.pump(const Duration(milliseconds: 600));
  }

  Future<void> _typeEachCard(String text) async {
    final summary = find.byKey(const ValueKey(WidgetKeys.summary));
    final input = find.byKey(const ValueKey(WidgetKeys.ecrireInput));
    final validate = find.byKey(const ValueKey(WidgetKeys.ecrireValidate));
    final cont = find.byKey(const ValueKey(WidgetKeys.feedbackContinue));
    await $(input).waitUntilVisible(timeout: const Duration(seconds: 30));
    for (var i = 0; i < 240; i++) {
      if (summary.evaluate().isNotEmpty) return;
      if (input.evaluate().isNotEmpty) {
        await $(input).enterText(text);
        await $(validate).tap();
      } else if (cont.evaluate().isNotEmpty) {
        await $(cont).tap(); // verdict → next card
      }
      await $.pump(const Duration(milliseconds: 400));
    }
  }
}

// ── THEN — assertions ─────────────────────────────────────────────────────────

class ThenSteps {
  ThenSteps(this.$);
  final PatrolIntegrationTester $;

  /// The given [screen] is showing (its root Scaffold is visible).
  Future<void> onScreen(Screen screen) => $(
    find.byKey(ValueKey(_screenRootKey(screen))),
  ).waitUntilVisible(timeout: const Duration(seconds: 30));

  /// The rule remains locked: its lesson-reader CTA is absent from its card.
  Future<void> grammarRuleIsLocked(String ruleId) async {
    final pad = find.byKey(ValueKey(WidgetKeys.pathPad(ruleId)));
    await $(pad).scrollTo();
    await $(pad).tap();
    final card = find.byKey(ValueKey(WidgetKeys.grammarRuleCard(ruleId)));
    await $(card).scrollTo();
    await $(card).waitUntilVisible(timeout: const Duration(seconds: 30));
    expect(
      find.byKey(ValueKey(WidgetKeys.grammarRuleOpenLesson(ruleId))),
      findsNothing,
    );
  }

  /// The given user-data [text] (a word or list name — not localized UI copy)
  /// is visible on screen.
  Future<void> seesText(String text) =>
      $(find.text(text)).waitUntilVisible(timeout: const Duration(seconds: 15));

  /// The given [text] is not present on screen.
  Future<void> doesNotSeeText(String text) async {
    expect(find.text(text), findsNothing);
  }

  /// The verdict says "correct".
  Future<void> verdictIsCorrect() => $(
    find.byKey(const ValueKey(WidgetKeys.feedbackCorrect)),
  ).waitUntilVisible(timeout: const Duration(seconds: 30));

  /// The verdict says "wrong".
  Future<void> verdictIsWrong() => $(
    find.byKey(const ValueKey(WidgetKeys.feedbackWrong)),
  ).waitUntilVisible(timeout: const Duration(seconds: 30));

  /// The session has finished and the summary shows [percent] accuracy.
  /// Generous timeout: hands-free auto-advances through every padded card.
  Future<void> sessionScoreIs({required int percent}) async {
    await $(
      find.byKey(const ValueKey(WidgetKeys.summary)),
    ).waitUntilVisible(timeout: const Duration(minutes: 4));
    // French interface (TEST_LOCALE=fr): no-break space before "%".
    expect(find.text('$percent\u00a0%'), findsOneWidget);
  }
}
