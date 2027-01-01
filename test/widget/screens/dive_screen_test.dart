// Layer W — Dive (docs/design/charte-etang.md): one word at a time, with what
// the device holds about it, and a written check that grades nothing.
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/domain/entities/dive_word.dart';
import 'package:ponderin/presentation/providers/audio/audio_provider.dart';
import 'package:ponderin/presentation/providers/quiz/dive_provider.dart';
import 'package:ponderin/presentation/screens/quiz/dive_screen.dart';

import '../../helpers/cut_texts.dart';
import '../../helpers/flow_app.dart' show FlowAudio;
import '../../helpers/interface_language.dart';
import '../../helpers/pump_screen.dart';

const _water = DiveWord(
  id: 'water',
  target: '물',
  base: 'eau',
  acceptedAnswers: ['물', '워터'],
  audioPath: 'water.mp3',
  note: 'mul : le ㅁ du début se ferme comme un m',
  example: '물 주세요.',
  exampleTranslation: 'De l’eau, s’il vous plaît.',
  asked: 3,
  missed: 2,
);
const _cat = DiveWord(
  id: 'cat',
  target: '고양이',
  base: 'chat',
  acceptedAnswers: ['고양이'],
  asked: 0,
  missed: 0,
);

class _Audio extends FlowAudio {
  final paths = <String?>[];
  int stops = 0;
  bool disposed = false;

  /// Whether the last voice may still go on.
  bool Function()? playing;

  @override
  Future<void> speak(
    String text,
    String langCode, {
    String? audioPath,
    bool requirePlayback = false,
    bool Function()? keepGoing,
  }) {
    paths.add(audioPath);
    playing = keepGoing;
    return super.speak(text, langCode);
  }

  @override
  Future<void> stop() async => stops++;

  @override
  void dispose() => disposed = true;
}

void main() {
  setUpAll(initTestLocalization);

  Finder byKey(String key) => find.byKey(ValueKey(key));
  final next = byKey(WidgetKeys.diveNext);
  final input = byKey(WidgetKeys.diveInput);
  final verdict = byKey(WidgetKeys.diveVerdict);

  Future<_Audio> open(
    WidgetTester tester, {
    List<DiveWord> words = const [_water, _cat],
    Future<List<DiveWord>> Function()? read,
    ThemeMode theme = ThemeMode.light,
  }) async {
    final audio = _Audio();
    const args = DiveArgs.words(['water', 'cat'], pair: ('fr', 'ko'));
    await pumpScreen(
      tester,
      themeMode: theme,
      screen: Builder(
        builder: (context) => TextButton(
          onPressed: () => context.push('/dive'),
          child: const Text('surface'),
        ),
      ),
      overrides: [
        // As in the app, where it goes away once nothing holds it.
        audioPlayerServiceProvider.overrideWith((ref) {
          ref.onDispose(audio.dispose);
          return audio;
        }),
        diveProvider.overrideWith((_, _) => read?.call() ?? words),
      ],
      routes: [
        GoRoute(
          path: '/dive',
          builder: (_, _) => const DiveScreen(args: args),
        ),
      ],
    );
    await tester.tap(find.text('surface'));
    await tester.pumpAndSettle();
    return audio;
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Finder text(String text) => find.text(text, findRichText: true);

  testWidgets('a word shows its translation, its note, its sentence and its '
      'recent mistakes', (tester) async {
    await open(tester);
    expect(find.text('Mot 1 sur 2'), findsOneWidget);
    for (final shown in [
      '물',
      'eau',
      _water.note!,
      '물 주세요.',
      'De l’eau, s’il vous plaît.',
      'Raté 2 fois ces 7 derniers jours.',
      'Écris « eau » en coréen.',
    ]) {
      expect(text(shown), findsOneWidget, reason: shown);
    }
    expect(text('고양이'), findsNothing);
  });

  testWidgets('what the device does not hold leaves no empty card', (
    tester,
  ) async {
    await open(tester, words: [_cat]);
    expect(text('고양이'), findsOneWidget);
    expect(text('dive.example'.tr()), findsNothing);
    expect(byKey(WidgetKeys.diveListenExample), findsNothing);
    expect(text('Aucune réponse ces 7 derniers jours.'), findsOneWidget);
  });

  for (final (asked, missed, trail) in [
    (4, 0, 'Aucune erreur ces 7 derniers jours.'),
    (4, 1, 'Raté 1 fois ces 7 derniers jours.'),
  ]) {
    testWidgets('the trail of a word missed $missed times in $asked', (
      tester,
    ) async {
      await open(
        tester,
        words: [
          DiveWord(
            id: 'cat',
            target: '고양이',
            base: 'chat',
            acceptedAnswers: const ['고양이'],
            asked: asked,
            missed: missed,
          ),
        ],
      );
      expect(text(trail), findsOneWidget);
    });
  }

  testWidgets('the word and its sentence are read in the studied language', (
    tester,
  ) async {
    final audio = await open(tester);
    expect(audio.spoken, isEmpty);
    await tap(tester, byKey(WidgetKeys.diveListen));
    await tap(tester, byKey(WidgetKeys.diveListenExample));
    expect(audio.spoken, [('물', 'ko'), ('물 주세요.', 'ko')]);
    expect(audio.paths, ['water.mp3', null]);

    // The next word does not start over the voice of this one, nor does the
    // app go on speaking once it is left.
    audio.stops = 0;
    await tap(tester, next);
    expect(audio.stops, 1);
    await tap(tester, byKey(WidgetKeys.diveSurface));
    expect(audio.stops, greaterThan(1));
  });

  testWidgets('the voice plays to its end, with no session open', (
    tester,
  ) async {
    final audio = await open(tester);
    await tap(tester, byKey(WidgetKeys.diveListen));
    await tester.pump(const Duration(seconds: 2));
    expect(audio.disposed, isFalse);
    expect(audio.playing!(), isTrue);
    await tap(tester, next);
    expect(audio.playing!(), isFalse);
  });

  testWidgets('the voice stops when the app goes to the background', (
    tester,
  ) async {
    final audio = await open(tester);
    await tap(tester, byKey(WidgetKeys.diveListen));
    audio.stops = 0;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(audio.stops, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  testWidgets('the check says whether the word is well written, as many times '
      'as wanted', (tester) async {
    await open(tester);
    Future<void> write(String answer) async {
      await tester.ensureVisible(input);
      await tester.enterText(input, answer);
      await tap(tester, byKey(WidgetKeys.diveCheck));
    }

    await write('  ');
    expect(verdict, findsNothing);
    await write('불');
    expect(text('Pas encore. Relis le mot, puis réessaie.'), findsOneWidget);
    // Writing again removes the verdict.
    await tester.enterText(input, '무');
    await tester.pump();
    expect(verdict, findsNothing);
    for (final right in ['물', '워터']) {
      await write(right);
      expect(text('Correct !'), findsOneWidget, reason: right);
    }
    // The keyboard checks too.
    await tester.enterText(input, '불');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(text('dive.wrong'.tr()), findsOneWidget);
  });

  testWidgets('each word starts afresh, without a check to pass, and the last '
      'one leads back', (tester) async {
    await open(tester);
    await tester.ensureVisible(input);
    await tester.enterText(input, '불');
    await tap(tester, byKey(WidgetKeys.diveCheck));
    await tap(tester, next);
    expect(find.text('Mot 2 sur 2'), findsOneWidget);
    expect(text('고양이'), findsOneWidget);
    expect(text('물'), findsNothing);
    expect(verdict, findsNothing);
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).controller.text,
      '',
    );
    expect(
      find.descendant(of: next, matching: find.text('Remonter')),
      findsOneWidget,
    );
    await tap(tester, next);
    expect(find.byType(DiveScreen), findsNothing);
    expect(find.text('surface'), findsOneWidget);
  });

  testWidgets('the way back up is there from the first word', (tester) async {
    await open(tester);
    await tap(tester, byKey(WidgetKeys.diveSurface));
    expect(find.byType(DiveScreen), findsNothing);
  });

  testWidgets('words that cannot be read say so, and are read again', (
    tester,
  ) async {
    var reads = 0;
    await open(
      tester,
      read: () async => reads++ == 0 ? throw StateError('read') : [_cat],
    );
    expect(text('Les mots n’ont pas pu être lus.'), findsOneWidget);
    expect(next, findsNothing);
    await tap(tester, byKey(WidgetKeys.diveRetry));
    expect(text('고양이'), findsOneWidget);
  });

  testWidgets('words deleted since leave a message and the way back', (
    tester,
  ) async {
    await open(tester, words: []);
    expect(text('Ces mots ne sont plus dans tes listes.'), findsOneWidget);
    await tap(tester, byKey(WidgetKeys.diveSurface));
    expect(find.text('surface'), findsOneWidget);
  });

  for (final language in ['fr', 'en', 'ko']) {
    testWidgets('on a small phone with doubled text, nothing is cut '
        '($language)', (tester) async {
      loadTestLocalization(language, interfaceTranslations(language));
      addTearDown(initTestLocalization);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester);
      tester.view.physicalSize = const Size(960, 1704); // 320 × 568
      await tester.pumpAndSettle();
      expect(cutTexts(find.byType(DiveScreen)), isEmpty);
      await tap(tester, byKey(WidgetKeys.diveCheck));
      await tap(tester, next);
      expect(text('고양이'), findsOneWidget);
      expect(cutTexts(find.byType(DiveScreen)), isEmpty);
    });
  }

  testWidgets('the field keeps its text when the keyboard opens', (
    tester,
  ) async {
    await open(tester);
    await tester.ensureVisible(input);
    await tester.showKeyboard(input);
    await tester.enterText(input, '물');
    tester.view.viewInsets = const FakeViewPadding(bottom: 1000);
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
    expect(input.hitTestable(), findsOneWidget);
    await tap(tester, byKey(WidgetKeys.diveCheck));
    expect(text('Correct !'), findsOneWidget);
  });
}
