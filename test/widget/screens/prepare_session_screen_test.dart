// Layer W — Prepare a session (docs/design/charte-etang.md): one screen,
// filled with the last choices, that starts /quiz with exactly what it shows.
import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/domain/entities/concept.dart';
import 'package:ponderin/domain/entities/vocabulary_list.dart';
import 'package:ponderin/domain/entities/word_variant.dart';
import 'package:ponderin/domain/usecases/quiz/get_due_cards_usecase.dart'
    show QuizSource;
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import 'package:ponderin/presentation/providers/quiz/quiz_availability_provider.dart';
import 'package:ponderin/presentation/providers/quiz/quiz_history_provider.dart';
import 'package:ponderin/presentation/providers/quiz/quiz_provider.dart';
import 'package:ponderin/presentation/providers/quiz/session_choices_provider.dart';
import 'package:ponderin/presentation/screens/quiz/prepare_session_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/pump_screen.dart';

VocabularyList _list(
  String id,
  String name, {
  (String, String) pair = ('fr', 'ko'),
}) => VocabularyList(
  id: id,
  ownerId: 'u',
  name: name,
  wordCount: 3,
  langA: pair.$1,
  langB: pair.$2,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

final _animals = _list('a', 'Animaux');
final _kitchen = _list('b', 'Cuisine');

typedef _Counts = Stream<int> Function(QuizAvailabilityQuery query);

/// Opens [location] from a first screen, as the app does, and returns the
/// sessions started from there.
Future<List<QuizArgs>> _open(
  WidgetTester tester, {
  String location = '/start-session',
  Map<String, Object>? choices,
  List<VocabularyList>? lists,
  List<String> recent = const [],
  Set<String> studied = const {},
  int due = 0,
  _Counts? available,
  double textScale = 1,
  ThemeMode theme = ThemeMode.light,
  List<Override> overrides = const [],
}) async {
  SharedPreferences.setMockInitialValues({
    if (choices != null) 'session_choices': jsonEncode(choices),
  });
  final started = <QuizArgs>[];
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await pumpScreen(
    tester,
    themeMode: theme,
    screen: const Scaffold(key: ValueKey('first')),
    overrides: [
      myListsProvider.overrideWith(
        (_) => Stream.value(lists ?? [_animals, _kitchen]),
      ),
      recentlyStudiedListIdsProvider.overrideWith((_) => Stream.value(recent)),
      studiedListIdsProvider.overrideWith((_) => Stream.value(studied)),
      dueCountForPairProvider.overrideWith((_, _) => Stream.value(due)),
      quizAvailabilityProvider.overrideWith(
        (_, query) =>
            available?.call(query) ??
            Stream.value(query.source == QuizSource.allDue ? due : 100),
      ),
      ...overrides,
    ],
    routes: [
      vocabularySessionRoute(),
      GoRoute(
        path: '/quiz',
        builder: (_, state) {
          started.add(state.extra! as QuizArgs);
          return Scaffold(appBar: AppBar());
        },
      ),
    ],
  );
  GoRouter.of(tester.element(_key('first'))).push(location);
  await tester.pumpAndSettle();
  return started;
}

Finder _key(String key) => find.byKey(ValueKey(key));

final _start = _key(WidgetKeys.startSessionStart);
final _source = _key(WidgetKeys.startSource);

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pump();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Finder _sourceNamed(String name) =>
    find.descendant(of: _source, matching: find.text(name));

/// Whether the choice [key] is announced as the selected one.
bool _selected(WidgetTester tester, String key) =>
    tester
        .getSemantics(_key(key))
        .getSemanticsData()
        .flagsCollection
        .isSelected
        .toBoolOrNull() ??
    false;

bool _canStart(WidgetTester tester) => tester
    .widget<FilledButton>(
      find.descendant(of: _start, matching: find.byType(FilledButton)),
    )
    .enabled;

void main() {
  setUpAll(initTestLocalization);

  group('what is shown is what starts', () {
    testWidgets('full journey: list, mode, number of cards, direction', (
      tester,
    ) async {
      final started = await _open(tester, due: 5);
      await _tap(tester, _source);
      await _tap(tester, _key(WidgetKeys.startList('b')));
      expect(_sourceNamed('Cuisine'), findsOneWidget);
      await _tap(tester, _key(WidgetKeys.startQuizType('voice')));
      await _tap(tester, _key(WidgetKeys.startCount(50)));
      await _tap(tester, _key(WidgetKeys.startDirection('koToFr')));
      expect(find.text('Commencer · 50 cartes'), findsOneWidget);
      await _tap(tester, _start);
      final args = started.single;
      expect(args.source, QuizSource.list);
      expect(args.listId, 'b');
      expect(args.mode, QuizMode.voice);
      expect(args.cardLimit, 50);
      expect(args.direction, QuizDirectionChoice.koToFr);
      expect((args.langA, args.langB), ('fr', 'ko'));
      expect(args.distinctCardsOnly, isTrue);
      await unmountScreen(tester);
    });

    testWidgets('each mode starts the session in that mode', (tester) async {
      final started = await _open(tester, due: 5);
      for (final mode in QuizMode.values) {
        await _tap(tester, _key(WidgetKeys.startQuizType(mode.name)));
        await _tap(tester, _start);
        expect(started.last.mode, mode);
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
      expect(started, hasLength(QuizMode.values.length));
      await unmountScreen(tester);
    });

    testWidgets('each direction starts the session in that direction', (
      tester,
    ) async {
      final started = await _open(tester, due: 5);
      expect(find.text('français → coréen'), findsOneWidget);
      expect(find.text('coréen → français'), findsOneWidget);
      expect(find.text('Les deux sens'), findsOneWidget);
      for (final direction in QuizDirectionChoice.values) {
        await _tap(tester, _key(WidgetKeys.startDirection(direction.name)));
        await _tap(tester, _start);
        expect(started.last.direction, direction);
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
      await unmountScreen(tester);
    });

    testWidgets('the due cards of every list', (tester) async {
      final started = await _open(
        tester,
        due: 5,
        choices: {
          'sources': {'fr>ko': 'list:a'},
        },
      );
      await _tap(tester, _source);
      await _tap(tester, _key(WidgetKeys.startSmart('due')));
      expect(_sourceNamed('À réviser maintenant'), findsOneWidget);
      // Five cards wait: the session is not announced with twenty.
      expect(find.text('Commencer · 5 cartes'), findsOneWidget);
      await _tap(tester, _start);
      expect(started.single.source, QuizSource.allDue);
      expect(started.single.listId, isNull);
      expect(started.single.cardLimit, 5);
      await unmountScreen(tester);
    });

    testWidgets('the words already started', (tester) async {
      final started = await _open(tester, due: 5);
      await _tap(tester, _source);
      await _tap(tester, _key(WidgetKeys.startSmart('inprogress')));
      expect(_sourceNamed('En cours d\'apprentissage'), findsOneWidget);
      await _tap(tester, _start);
      expect(started.single.source, QuizSource.inProgress);
      expect(started.single.listId, isNull);
      await unmountScreen(tester);
    });

    testWidgets('two quick taps start one session', (tester) async {
      final started = await _open(tester, due: 1);
      expect(find.text('Commencer · 1 carte'), findsOneWidget);
      await tester.tap(_start);
      await tester.tap(_start);
      await tester.pumpAndSettle();
      expect(started, hasLength(1));
      await unmountScreen(tester);
    });

    testWidgets('the number of cards follows the direction', (tester) async {
      await _open(
        tester,
        due: 9,
        available: (query) =>
            Stream.value(query.direction == QuizDirectionChoice.frToKo ? 0 : 9),
      );
      expect(find.text('Commencer · 9 cartes'), findsOneWidget);
      expect(_canStart(tester), isTrue);
      await _tap(tester, _key(WidgetKeys.startDirection('frToKo')));
      expect(_canStart(tester), isFalse);
      expect(
        find.text('Aucune carte n’est disponible pour cette sélection.'),
        findsOneWidget,
      );
      await unmountScreen(tester);
    });

    testWidgets('the keyboard chooses a mode and starts', (tester) async {
      final started = await _open(tester, due: 5);
      Future<void> enter(Finder target) async {
        await tester.ensureVisible(target);
        Focus.of(
          tester.element(
            find.descendant(of: target, matching: find.byType(Text)).first,
          ),
        ).requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
      }

      await enter(_key(WidgetKeys.startQuizType('typing')));
      await enter(_key(WidgetKeys.startCount(10)));
      await enter(_start);
      expect(started.single.mode, QuizMode.typing);
      await unmountScreen(tester);
    });
  });

  group('what it opens with', () {
    testWidgets('the last choices, and it keeps the new ones', (tester) async {
      final started = await _open(
        tester,
        due: 5,
        choices: {
          'mode': 'typing',
          'direction': 'koToFr',
          'count': 10,
          'sources': {'fr>ko': 'list:b', 'en>ko': 'due'},
        },
      );
      expect(_sourceNamed('Cuisine'), findsOneWidget);
      expect(_selected(tester, WidgetKeys.startQuizType('typing')), isTrue);
      expect(_selected(tester, WidgetKeys.startQuizType('voice')), isFalse);
      expect(_selected(tester, WidgetKeys.startDirection('koToFr')), isTrue);
      expect(_selected(tester, WidgetKeys.startCount(10)), isTrue);
      await _tap(tester, _key(WidgetKeys.startQuizType('handsFree')));
      await _tap(tester, _key(WidgetKeys.startCount(50)));
      await _tap(tester, _source);
      await _tap(tester, _key(WidgetKeys.startList('a')));
      await _tap(tester, _start);
      expect(started, hasLength(1));
      final prefs = await SharedPreferences.getInstance();
      final kept = SessionChoices.decode(prefs.getString('session_choices')!);
      expect(kept.mode, QuizMode.handsFree);
      expect(kept.direction, QuizDirectionChoice.koToFr);
      expect(kept.count, 50);
      expect(kept.sourceFor(('fr', 'ko')), (
        source: QuizSource.list,
        listId: 'a',
      ));
      expect(kept.sourceFor(('en', 'ko')), dueSource);
      await unmountScreen(tester);
    });

    testWidgets('the number chosen is kept, not the few cards there were', (
      tester,
    ) async {
      final started = await _open(tester, due: 3);
      await _tap(tester, _key(WidgetKeys.startCount(50)));
      await _tap(tester, _start);
      expect(started.single.cardLimit, 3);
      final prefs = await SharedPreferences.getInstance();
      expect(
        SessionChoices.decode(prefs.getString('session_choices')!).count,
        50,
      );
      await unmountScreen(tester);
    });

    testWidgets('leaving without starting keeps nothing', (tester) async {
      await _open(tester, due: 3);
      await _tap(tester, _key(WidgetKeys.startQuizType('typing')));
      await _tap(tester, find.byTooltip('Fermer'));
      expect(_key('first'), findsOneWidget);
      expect(_key(WidgetKeys.screenStartSession), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('session_choices'), isNull);
      await unmountScreen(tester);
    });

    for (final (name, due, recent, expected) in [
      ('the due cards when there are some', 5, ['b'], 'À réviser maintenant'),
      ('else the list studied last', 0, ['b'], 'Cuisine'),
      ('else the first list', 0, <String>[], 'Animaux'),
    ]) {
      testWidgets('without a last source, $name', (tester) async {
        await _open(tester, due: due, recent: recent);
        expect(_sourceNamed(expected), findsOneWidget);
        await unmountScreen(tester);
      });
    }

    testWidgets('a last list that was deleted is replaced', (tester) async {
      await _open(
        tester,
        recent: ['b'],
        choices: {
          'sources': {'fr>ko': 'list:gone'},
        },
      );
      expect(_sourceNamed('Cuisine'), findsOneWidget);
      await unmountScreen(tester);
    });

    testWidgets('the list or the due cards it was opened for, whatever the '
        'last source', (tester) async {
      final choices = {
        'sources': {'en>ko': 'due', 'fr>ko': 'list:a'},
      };
      final english = _list('c', 'Travel', pair: ('en', 'ko'));
      final started = await _open(
        tester,
        location: prepareSessionLocation(
          ('en', 'ko'),
          source: (source: QuizSource.list, listId: 'c'),
        ),
        due: 5,
        lists: [_animals, english],
        choices: choices,
      );
      expect(_sourceNamed('Travel'), findsOneWidget);
      expect(find.text('EN → KO'), findsOneWidget);
      expect(find.text('anglais → coréen'), findsOneWidget);
      await _tap(tester, _start);
      expect(started.single.listId, 'c');
      expect((started.single.langA, started.single.langB), ('en', 'ko'));
      await unmountScreen(tester);

      await _open(
        tester,
        location: prepareSessionLocation(('fr', 'ko'), source: dueSource),
        due: 5,
        choices: choices,
      );
      expect(_sourceNamed('À réviser maintenant'), findsOneWidget);
      await unmountScreen(tester);
    });

    testWidgets('no list yet: it says to create one, and starts nothing', (
      tester,
    ) async {
      for (final lists in [
        const <VocabularyList>[],
        // A list of another pair is of no use here.
        [_list('z', 'Travel', pair: ('en', 'ko'))],
      ]) {
        await _open(tester, lists: lists);
        expect(find.text('Crée d\'abord une liste'), findsOneWidget);
        expect(_canStart(tester), isFalse);
        await unmountScreen(tester);
      }
    });
  });

  group('choosing what to study', () {
    testWidgets('lists split into studied and not studied, by name, with '
        'those of the pair only', (tester) async {
      await _open(
        tester,
        due: 5,
        lists: [
          _kitchen,
          _list('z', 'Travel', pair: ('en', 'ko')),
          _list('c', 'bureau'),
          _animals,
        ],
        studied: {'b'},
      );
      await _tap(tester, _source);
      double top(Finder finder) => tester.getTopLeft(finder).dy;
      final studying = _key(WidgetKeys.startStudyGroup(true));
      final fresh = _key(WidgetKeys.startStudyGroup(false));
      expect(find.text('Travel'), findsNothing);
      expect(top(studying), lessThan(top(find.text('Cuisine'))));
      expect(top(find.text('Cuisine')), lessThan(top(fresh)));
      expect(top(fresh), lessThan(top(find.text('Animaux'))));
      expect(top(find.text('Animaux')), lessThan(top(find.text('bureau'))));
      expect(find.text('5 cartes à revoir'), findsOneWidget);
      await unmountScreen(tester);
    });

    testWidgets('the words of a list can be seen before choosing it', (
      tester,
    ) async {
      WordVariant word(String id, String text, String lang) => WordVariant(
        id: id,
        conceptId: 'c',
        word: text,
        langCode: lang,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );
      await _open(
        tester,
        due: 5,
        overrides: [
          listWordsProvider.overrideWith(
            (_, id) => Stream.value([
              (
                concept: Concept(
                  id: 'c',
                  listId: id,
                  createdAt: DateTime(2026),
                  updatedAt: DateTime(2026),
                ),
                variants: [word('1', 'chat', 'fr'), word('2', '고양이', 'ko')],
              ),
            ]),
          ),
        ],
      );
      await _tap(tester, _source);
      await _tap(tester, find.byTooltip('Aperçu de Animaux'));
      expect(find.text('chat'), findsOneWidget);
      expect(find.text('고양이'), findsOneWidget);
      // Nothing was chosen by looking.
      Navigator.of(tester.element(find.text('chat'))).pop();
      await tester.pumpAndSettle();
      await _tap(tester, find.byTooltip('Fermer').last);
      expect(_sourceNamed('À réviser maintenant'), findsOneWidget);
      await unmountScreen(tester);
    });

    testWidgets('an unknown study history keeps every list, and is read '
        'again', (tester) async {
      var reads = 0;
      final started = await _open(
        tester,
        due: 5,
        overrides: [
          studiedListIdsProvider.overrideWith(
            (_) => ++reads == 1
                ? Stream.error(StateError('history'))
                : Stream.value({'a'}),
          ),
        ],
      );
      // Read only when it is shown.
      expect(reads, 0);
      await _tap(tester, _source);
      expect(
        find.text('Impossible de vérifier les listes déjà étudiées.'),
        findsOneWidget,
      );
      expect(_key(WidgetKeys.startStudyGroup(true)), findsNothing);
      expect(_key(WidgetKeys.startList('b')), findsOneWidget);
      await _tap(tester, _key(WidgetKeys.startStudiedRetry));
      expect(_key(WidgetKeys.startStudyGroup(true)), findsOneWidget);
      await _tap(tester, _key(WidgetKeys.startList('b')));
      await _tap(tester, _start);
      expect(started.single.listId, 'b');
      await unmountScreen(tester);
    });

    testWidgets('a due count that fails is said, read again, and never stops '
        'the choice of a list', (tester) async {
      var broken = true;
      final started = await _open(
        tester,
        overrides: [
          dueCountForPairProvider.overrideWith(
            (_, _) =>
                broken ? Stream.error(StateError('due')) : Stream.value(4),
          ),
        ],
      );
      final error = find.text('Impossible de vérifier les cartes à revoir.');
      expect(error, findsOneWidget);
      expect(_canStart(tester), isFalse);
      await _tap(tester, _source);
      expect(find.textContaining('0 carte'), findsNothing);
      await _tap(tester, _key(WidgetKeys.startList('a')));
      expect(error, findsNothing);
      await _tap(tester, _start);
      expect(started.single.listId, 'a');
      await unmountScreen(tester);

      await _open(
        tester,
        overrides: [
          dueCountForPairProvider.overrideWith(
            (_, _) =>
                broken ? Stream.error(StateError('due')) : Stream.value(4),
          ),
        ],
      );
      broken = false;
      await _tap(tester, _key(WidgetKeys.reviewDueRetry));
      expect(_sourceNamed('À réviser maintenant'), findsOneWidget);
      await unmountScreen(tester);
    });

    testWidgets('lists that cannot be read are said, and read again', (
      tester,
    ) async {
      var broken = true;
      await _open(
        tester,
        overrides: [
          myListsProvider.overrideWith(
            (_) => broken
                ? Stream.error(StateError('lists'))
                : Stream.value([_animals]),
          ),
        ],
      );
      expect(find.text('Impossible de lire tes listes.'), findsOneWidget);
      expect(find.text('Crée d\'abord une liste'), findsNothing);
      expect(_canStart(tester), isFalse);
      broken = false;
      await _tap(tester, _key(WidgetKeys.homeListsRetry));
      expect(_sourceNamed('Animaux'), findsOneWidget);
      await unmountScreen(tester);
    });

    testWidgets('cards that cannot be counted are said, and counted again', (
      tester,
    ) async {
      var broken = true;
      await _open(
        tester,
        due: 5,
        available: (_) =>
            broken ? Stream.error(StateError('cards')) : Stream.value(5),
      );
      expect(find.text('common.error'.tr()), findsOneWidget);
      expect(_canStart(tester), isFalse);
      broken = false;
      await _tap(tester, _key(WidgetKeys.startCountRetry));
      expect(_canStart(tester), isTrue);
      await unmountScreen(tester);
    });
  });

  for (final locale in ['fr', 'en', 'ko']) {
    testWidgets('everything can be reached on a small phone with text twice '
        'as large in $locale', (tester) async {
      final translations = Translations(
        jsonDecode(
              (await tester.runAsync(
                () => rootBundle.loadString('assets/translations/$locale.json'),
              ))!,
            )
            as Map<String, dynamic>,
      );
      Localization.load(
        Locale(locale),
        translations: translations,
        fallbackTranslations: translations,
      );
      addTearDown(initTestLocalization);
      final long = _list('l', List.filled(6, 'Salutations utiles').join(' '));
      final started = await _open(
        tester,
        lists: [long],
        due: 200,
        textScale: 2,
      );
      tester.view.physicalSize = const Size(960, 1704);
      await tester.pumpAndSettle();
      await _tap(tester, _source);
      await _tap(tester, _key(WidgetKeys.startList('l')));
      for (final key in [
        WidgetKeys.startSource,
        for (final mode in QuizMode.values) WidgetKeys.startQuizType(mode.name),
        for (final count in [10, 20, 50, 100]) WidgetKeys.startCount(count),
        for (final direction in QuizDirectionChoice.values)
          WidgetKeys.startDirection(direction.name),
      ]) {
        await tester.ensureVisible(_key(key));
        await tester.pumpAndSettle();
        final size = tester.getSize(_key(key));
        expect(size.height, greaterThanOrEqualTo(48), reason: key);
        expect(size.width, greaterThanOrEqualTo(48), reason: key);
        await tester.tap(_key(key));
        await tester.pumpAndSettle();
        if (key == WidgetKeys.startSource) {
          await _tap(tester, _key(WidgetKeys.startList('l')));
        }
      }
      expect(tester.takeException(), isNull);
      await _tap(tester, _start);
      expect(started.single.cardLimit, 100);
      expect(started.single.mode, QuizMode.values.last);
      await unmountScreen(tester);
    });
  }
}
