// Layer W — Today (docs/design/charte-etang.md): one large card that starts a
// session in one tap, the current lesson, and the way to another activity.
import 'dart:async';
import 'dart:convert';

// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ponderin/core/theme/app_theme.dart';
import 'package:ponderin/core/theme/pond_palette.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/data/datasources/local/daos/progress_dao.dart';
import 'package:ponderin/domain/entities/app_user.dart';
import 'package:ponderin/domain/entities/grammar_rule.dart';
import 'package:ponderin/domain/entities/vocabulary_list.dart';
import 'package:ponderin/domain/usecases/quiz/get_due_cards_usecase.dart'
    show QuizSource;
import 'package:ponderin/presentation/navigation/shell_route_visibility.dart';
import 'package:ponderin/presentation/providers/grammar/grammar_provider.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import 'package:ponderin/presentation/providers/quiz/dive_provider.dart';
import 'package:ponderin/presentation/providers/quiz/quiz_availability_provider.dart';
import 'package:ponderin/presentation/providers/quiz/quiz_history_provider.dart';
import 'package:ponderin/presentation/providers/quiz/quiz_provider.dart';
import 'package:ponderin/presentation/providers/quiz/session_choices_provider.dart';
import 'package:ponderin/presentation/providers/quiz/streak_provider.dart';
import 'package:ponderin/presentation/providers/settings/default_pair_provider.dart';
import 'package:ponderin/presentation/screens/home/today_screen.dart';
import 'package:ponderin/presentation/widgets/pond_water.dart';
import 'package:ponderin/presentation/widgets/session_bootstrap.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/local_owner.dart';
import '../../helpers/pump_screen.dart';

final _user = AppUser(
  id: 'u',
  email: '',
  username: 'u',
  createdAt: DateTime(2026),
);

VocabularyList _list(
  String id,
  String name, {
  int words = 3,
  (String, String) pair = ('fr', 'ko'),
}) => VocabularyList(
  id: id,
  ownerId: 'u',
  name: name,
  wordCount: words,
  langA: pair.$1,
  langB: pair.$2,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

GrammarRule _rule(String id) => GrammarRule.fromJson({
  'rule': {
    'id': id,
    'title': {'fr': 'Leçon $id'},
    'prerequisite_lists': const <String>[],
    'applies_to_categories': const <String>[],
    'mechanics': const <String, dynamic>{'type': 'none'},
  },
});

/// Every destination of Today, and what it was opened with.
class _Opened {
  final quizzes = <QuizArgs>[];
  final dives = <DiveArgs>[];
  final uris = <Uri>[];
}

typedef _Progress = Map<String, ({int shown, int correct, bool mastered})>;

Future<_Opened> _pump(
  WidgetTester tester, {
  int? due,
  Stream<List<VocabularyList>>? lists,
  List<String> recent = const [],
  Stream<int> Function(QuizAvailabilityQuery query)? available,
  List<GrammarRule> rules = const [],
  _Progress progress = const {},
  ({int known, int total}) known = (known: 33, total: 48),
  int streak = 3,
  Map<String, Object> saved = const {},
  ThemeMode theme = ThemeMode.light,
  double textScale = 1,
  bool settle = true,
  List<Override> overrides = const [],
  Widget Function(Widget screen)? wrap,
}) async {
  SharedPreferences.setMockInitialValues(saved);
  final opened = _Opened();
  Widget stub(GoRouterState state) {
    opened.uris.add(state.uri);
    if (state.extra case final QuizArgs args) opened.quizzes.add(args);
    if (state.extra case final DiveArgs args) opened.dives.add(args);
    return Scaffold(key: ValueKey(state.uri.path), appBar: AppBar());
  }

  final screen = Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(textScale)),
      child: const TodayScreen(),
    ),
  );
  await pumpScreen(
    tester,
    settle: settle,
    themeMode: theme,
    screen: wrap?.call(screen) ?? screen,
    overrides: [
      ...signedInAs(_user),
      myListsProvider.overrideWith((_) => lists ?? Stream.value(const [])),
      recentlyStudiedListIdsProvider.overrideWith((_) => Stream.value(recent)),
      if (due != null)
        dueCountForPairProvider.overrideWith((_, _) => Stream.value(due)),
      quizAvailabilityProvider.overrideWith(
        (_, query) => available?.call(query) ?? Stream.value(6),
      ),
      knownWordsProvider.overrideWith((_, _) => Stream.value(known)),
      displayedStreakProvider.overrideWithValue(streak),
      grammarRulesProvider.overrideWith((_, _) async => rules),
      grammarProgressProvider.overrideWith((_) => Stream.value(progress)),
      ...overrides,
    ],
    routes: [
      for (final path in [
        '/quiz',
        '/dive',
        '/start-session',
        '/lists',
        '/lists/:id',
        '/path',
      ])
        GoRoute(path: path, builder: (_, state) => stub(state)),
    ],
  );
  return opened;
}

Finder _key(String key) => find.byKey(ValueKey(key));

final _start = _key(WidgetKeys.todayStart);
final _dive = _key(WidgetKeys.todayDive);

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pump();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<Map<String, dynamic>> _useLanguage(
  WidgetTester tester,
  String code,
) async {
  final copy =
      jsonDecode(
            (await tester.runAsync(
              () => rootBundle.loadString('assets/translations/$code.json'),
            ))!,
          )
          as Map<String, dynamic>;
  final translations = Translations(copy);
  Localization.load(
    Locale(code),
    translations: translations,
    fallbackTranslations: translations,
  );
  addTearDown(initTestLocalization);
  return copy;
}

/// The due count, stream by stream, and how many are listened to.
class _DueQueries implements ProgressDao {
  final streams = <StreamController<int>>[];
  int active = 0;

  @override
  Stream<int> watchDueCountForPair(
    String userId,
    String langA,
    String langB, {
    Duration refreshEvery = const Duration(minutes: 1),
  }) {
    final stream = StreamController<int>(
      onListen: () => active++,
      onCancel: () => active--,
    );
    streams.add(stream);
    addTearDown(stream.close);
    return stream.stream;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(initTestLocalization);

  group('cards to review', () {
    testWidgets('one tap starts the review of every list, with the last mode '
        'used', (tester) async {
      final opened = await _pump(
        tester,
        due: 12,
        saved: {'session_choices': '{"mode":"typing","direction":"frToKo"}'},
      );
      expect(find.text('12 cartes à revoir'), findsOneWidget);
      // 12 cards of 25 s.
      expect(
        find.text('Dans toutes tes listes. Environ 5 min.'),
        findsOneWidget,
      );
      expect(find.text('Écrire la réponse'), findsOneWidget);
      await _tap(tester, _start);
      final args = opened.quizzes.single;
      expect(args.source, QuizSource.allDue);
      expect(args.listId, isNull);
      expect(args.mode, QuizMode.typing);
      // The count covers both directions: so does the session.
      expect(args.direction, QuizDirectionChoice.both);
      expect((args.langA, args.langB), ('fr', 'ko'));
      expect(args.cardLimit, 12);
      expect(args.distinctCardsOnly, isTrue);
      await unmountScreen(tester);
    });

    testWidgets('the first session is with cards to turn', (tester) async {
      final opened = await _pump(tester, due: 1);
      expect(find.text('1 carte à revoir'), findsOneWidget);
      expect(
        find.text('Dans toutes tes listes. Environ 1 min.'),
        findsOneWidget,
      );
      await _tap(tester, _start);
      expect(opened.quizzes.single.mode, QuizMode.flashcard);
      await unmountScreen(tester);
    });

    testWidgets('the time is that of one session, not of every due card', (
      tester,
    ) async {
      final opened = await _pump(tester, due: 300);
      expect(find.text('300 cartes à revoir'), findsOneWidget);
      expect(
        find.text('Dans toutes tes listes. Environ 9 min.'),
        findsOneWidget,
      );
      await _tap(tester, _start);
      expect(opened.quizzes.single.cardLimit, 20);
      await unmountScreen(tester);
    });

    testWidgets('the size of a stack set in Me is that of the session', (
      tester,
    ) async {
      final opened = await _pump(
        tester,
        due: 300,
        saved: const {'settings_stack_size': 50},
      );
      expect(
        find.text('Dans toutes tes listes. Environ 21 min.'),
        findsOneWidget,
      );
      await _tap(tester, _start);
      expect(opened.quizzes.single.cardLimit, 50);
      await unmountScreen(tester);
    });

    testWidgets('they can be reviewed while the lists cannot be read', (
      tester,
    ) async {
      final opened = await _pump(
        tester,
        due: 3,
        lists: Stream.error(StateError('lists')),
      );
      expect(find.text('Impossible de lire tes listes.'), findsNothing);
      await _tap(tester, _start);
      expect(opened.quizzes, hasLength(1));
      await unmountScreen(tester);
    });

    testWidgets('two quick taps start one session', (tester) async {
      final opened = await _pump(tester, due: 3);
      await tester.tap(_start);
      await tester.tap(_start);
      await tester.pumpAndSettle();
      expect(opened.quizzes, hasLength(1));
      // And the button works again on the way back.
      await tester.pageBack();
      await tester.pumpAndSettle();
      await _tap(tester, _start);
      expect(opened.quizzes, hasLength(2));
      await unmountScreen(tester);
    });
  });

  group('Dive', () {
    testWidgets('it opens on the words that Start would ask', (tester) async {
      final opened = await _pump(tester, due: 300);
      expect(
        find.descendant(
          of: _dive,
          matching: find.text('Plonger dans ces mots'),
        ),
        findsOneWidget,
      );
      await _tap(tester, _dive);
      expect(opened.quizzes, isEmpty);
      final args = opened.dives.single;
      expect(
        (args.source, args.cards, args.pair),
        (dueSource, 20, ('fr', 'ko')),
      );
      await unmountScreen(tester);
    });

    testWidgets('with nothing due, on the list studied last', (tester) async {
      final opened = await _pump(
        tester,
        due: 0,
        lists: Stream.value([_list('b', 'Cuisine')]),
        recent: ['b'],
      );
      await _tap(tester, _dive);
      final args = opened.dives.single;
      expect(args.source, (source: QuizSource.list, listId: 'b'));
      expect((args.cards, args.pair), (6, ('fr', 'ko')));
      await unmountScreen(tester);
    });

    testWidgets('it is not offered when there is no session to start', (
      tester,
    ) async {
      await _pump(tester, due: 0);
      expect(_start, findsOneWidget);
      expect(_dive, findsNothing);
      await unmountScreen(tester);
    });

    testWidgets('two quick taps, on Dive then on Start, open one screen', (
      tester,
    ) async {
      final opened = await _pump(tester, due: 3);
      await tester.ensureVisible(_dive);
      await tester.pumpAndSettle();
      await tester.tap(_dive);
      await tester.tap(_dive);
      await tester.tap(_start);
      await tester.pumpAndSettle();
      expect((opened.dives.length, opened.quizzes.length), (1, 0));
      await tester.pageBack();
      await tester.pumpAndSettle();
      await _tap(tester, _dive);
      expect(opened.dives, hasLength(2));
      await unmountScreen(tester);
    });
  });

  group('nothing to review', () {
    testWidgets('one tap studies the list studied last', (tester) async {
      final queries = <QuizAvailabilityQuery>[];
      final opened = await _pump(
        tester,
        due: 0,
        // Edited last first; Cuisine was studied last.
        lists: Stream.value([_list('a', 'Animaux'), _list('b', 'Cuisine')]),
        recent: ['b', 'a'],
        available: (query) {
          queries.add(query);
          return Stream.value(6);
        },
      );
      expect(find.text('Cuisine'), findsOneWidget);
      expect(find.text('Animaux'), findsNothing);
      expect(
        find.text('Rien à revoir aujourd’hui. Environ 3 min.'),
        findsOneWidget,
      );
      expect(queries.last, (
        pair: ('fr', 'ko'),
        source: QuizSource.list,
        direction: QuizDirectionChoice.both,
        listId: 'b',
      ));
      await _tap(tester, _start);
      final args = opened.quizzes.single;
      expect(args.source, QuizSource.list);
      expect(args.listId, 'b');
      expect(args.direction, QuizDirectionChoice.both);
      expect(args.cardLimit, 6);
      expect(args.distinctCardsOnly, isTrue);
      await unmountScreen(tester);
    });

    testWidgets('no list is offered before the last one studied is known', (
      tester,
    ) async {
      final recent = StreamController<List<String>>();
      addTearDown(recent.close);
      await _pump(
        tester,
        due: 0,
        lists: Stream.value([_list('a', 'Animaux'), _list('b', 'Cuisine')]),
        overrides: [
          recentlyStudiedListIdsProvider.overrideWith((_) => recent.stream),
        ],
      );
      expect(find.text(tr('v3.lists_loading')), findsOneWidget);
      expect(_start, findsNothing);
      recent.add(['b']);
      await tester.pumpAndSettle();
      expect(find.text('Cuisine'), findsOneWidget);
      expect(_start, findsOneWidget);
      await unmountScreen(tester);
    });

    testWidgets('a list of another pair is not offered', (tester) async {
      await _pump(
        tester,
        due: 0,
        lists: Stream.value([_list('a', 'Verbes', pair: ('en', 'ko'))]),
      );
      expect(find.text('Verbes'), findsNothing);
      expect(find.text('Préparer une première liste'), findsOneWidget);
      await unmountScreen(tester);
    });

    testWidgets('without a list, the button opens the lists', (tester) async {
      final opened = await _pump(tester, due: 0);
      expect(find.text('Préparer une première liste'), findsOneWidget);
      expect(find.text('Créer une première liste'), findsOneWidget);
      await _tap(tester, _start);
      expect(opened.uris.single.path, '/lists');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(TodayScreen), findsOneWidget);
      await unmountScreen(tester);
    });

    testWidgets('a list with no card to play asks for words', (tester) async {
      final opened = await _pump(
        tester,
        due: 0,
        lists: Stream.value([_list('a', 'Animaux', words: 0)]),
        available: (_) => Stream.value(0),
      );
      expect(find.text('Animaux'), findsOneWidget);
      expect(find.text('Ajouter des mots'), findsOneWidget);
      await _tap(tester, _start);
      expect(opened.uris.single.path, '/lists/a');
      await unmountScreen(tester);
    });

    testWidgets('lists that cannot be read say so, and are read again', (
      tester,
    ) async {
      var reads = 0;
      final loading = StreamController<List<VocabularyList>>();
      addTearDown(loading.close);
      await _pump(
        tester,
        due: 0,
        overrides: [
          myListsProvider.overrideWith(
            (_) => switch (++reads) {
              1 => loading.stream,
              _ => Stream.value([_list('a', 'Animaux')]),
            },
          ),
        ],
      );
      expect(find.text('Chargement de tes listes…'), findsOneWidget);
      expect(find.text('Préparer une première liste'), findsNothing);
      expect(_start, findsNothing);
      loading.addError(StateError('lists'));
      await tester.pumpAndSettle();
      expect(find.text('Impossible de lire tes listes.'), findsOneWidget);
      expect(find.text('Préparer une première liste'), findsNothing);
      expect(_start, findsNothing);
      await _tap(tester, _key(WidgetKeys.homeListsRetry));
      expect(find.text('Animaux'), findsOneWidget);
      expect(_start, findsOneWidget);
      await unmountScreen(tester);
    });

    testWidgets('cards of the list that cannot be counted say so, and are '
        'counted again', (tester) async {
      var reads = 0;
      await _pump(
        tester,
        due: 0,
        lists: Stream.value([_list('a', 'Animaux')]),
        available: (_) =>
            ++reads == 1 ? Stream.error(StateError('cards')) : Stream.value(4),
      );
      expect(find.text('Impossible de lire tes listes.'), findsOneWidget);
      expect(_start, findsNothing);
      await _tap(tester, _key(WidgetKeys.homeListsRetry));
      expect(find.text('Animaux'), findsOneWidget);
      expect(_start, findsOneWidget);
      await unmountScreen(tester);
    });
  });

  for (final locale in ['fr', 'en', 'ko']) {
    testWidgets('a due count that fails is never shown as "nothing to '
        'review", and is read again, in $locale', (tester) async {
      final copy = await _useLanguage(tester, locale);
      final dao = _DueQueries();
      await _pump(
        tester,
        overrides: [progressDaoProvider.overrideWithValue(dao)],
      );
      final loading = find.text(copy['v3.review_due_loading'] as String);
      final error = find.text(copy['v3.review_due_error'] as String);
      final nothing = find.textContaining(copy['today.nothing_due'] as String);
      final firstList = find.text(copy['v3.prepare_list'] as String);
      final retry = _key(WidgetKeys.reviewDueRetry);

      expect(loading, findsOneWidget);
      expect(retry, findsNothing);
      expect(_start, findsNothing);
      dao.streams.single.addError(StateError('read'));
      await tester.pumpAndSettle();
      expect(error, findsOneWidget);
      expect(_start, findsNothing);
      expect(nothing, findsNothing);
      expect(firstList, findsNothing);
      // The rest of the screen still works.
      await _tap(tester, _key(WidgetKeys.todayOther));
      expect(_key('/start-session'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      dao.streams.last.addError(StateError('read'));
      await tester.pumpAndSettle();
      await _tap(tester, retry);
      expect(loading, findsOneWidget);
      dao.streams.last.add(0);
      await tester.pumpAndSettle();
      expect(firstList, findsOneWidget);
      // A stream can fail after a good value.
      dao.streams.last.addError(StateError('read'));
      await tester.pumpAndSettle();
      expect(error, findsOneWidget);
      expect(firstList, findsNothing);
      await _tap(tester, retry);
      dao.streams.last.add(3);
      await tester.pumpAndSettle();
      expect(
        find.text(
          (copy['v3.words_due'] as String).replaceFirst('{count}', '3'),
        ),
        findsOneWidget,
      );
      expect(retry, findsNothing);
      await unmountScreen(tester);
    });
  }

  group('another activity', () {
    testWidgets('Change prepares the session shown', (tester) async {
      final due = StreamController<int>.broadcast();
      addTearDown(due.close);
      final opened = await _pump(
        tester,
        lists: Stream.value([_list('a', 'Animaux')]),
        overrides: [dueCountForPairProvider.overrideWith((_, _) => due.stream)],
      );
      due.add(3);
      await tester.pumpAndSettle();
      await _tap(tester, _key(WidgetKeys.todayChange));
      expect(opened.uris.last.path, '/start-session');
      expect(opened.uris.last.queryParameters, {
        'langA': 'fr',
        'langB': 'ko',
        'source': 'due',
      });
      await tester.pageBack();
      await tester.pumpAndSettle();
      due.add(0);
      await tester.pumpAndSettle();
      await _tap(tester, _key(WidgetKeys.todayChange));
      expect(opened.uris.last.queryParameters, {
        'langA': 'fr',
        'langB': 'ko',
        'list': 'a',
      });
      await unmountScreen(tester);
    });

    testWidgets('Other activity opens the last choices', (tester) async {
      final opened = await _pump(tester, due: 3);
      await _tap(tester, _key(WidgetKeys.todayOther));
      expect(opened.uris.single.path, '/start-session');
      expect(opened.uris.single.queryParameters, {
        'langA': 'fr',
        'langB': 'ko',
      });
      await unmountScreen(tester);
    });
  });

  group('current lesson', () {
    final rules = [_rule('un'), _rule('deux'), _rule('trois')];
    const mastered = (shown: 10, correct: 10, mastered: true);
    const started = (shown: 2, correct: 1, mastered: false);

    testWidgets('it is the first one not learned yet', (tester) async {
      final opened = await _pump(
        tester,
        due: 0,
        rules: rules,
        progress: {'un': mastered, 'deux': started},
      );
      expect(find.text('LEÇON 2 SUR 3'), findsOneWidget);
      expect(find.text('Leçon deux'), findsOneWidget);
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.descendant(
                of: _key(WidgetKeys.todayLesson),
                matching: find.byType(LinearProgressIndicator),
              ),
            )
            .value,
        closeTo(1 / 3, .001),
      );
      await _tap(tester, _key(WidgetKeys.todayLesson));
      expect(opened.uris.single.path, '/path');
      await unmountScreen(tester);
    });

    testWidgets('every lesson learned says so', (tester) async {
      await _pump(
        tester,
        due: 0,
        rules: rules,
        progress: {for (final rule in rules) rule.id: mastered},
      );
      expect(find.text('Toutes les leçons sont apprises'), findsOneWidget);
      await unmountScreen(tester);
    });

    testWidgets('a language without lessons still opens them', (tester) async {
      await _pump(tester, due: 0);
      expect(find.text('Leçons'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      await unmountScreen(tester);
    });

    for (final brokenRules in [true, false]) {
      testWidgets(
        'lessons that cannot be read (${brokenRules ? 'lessons' : 'progress'}) '
        'say so, and are read again',
        (tester) async {
          var broken = true;
          final opened = await _pump(
            tester,
            due: 3,
            overrides: [
              grammarRulesProvider.overrideWith((_, _) async {
                if (broken && brokenRules) throw StateError('rules');
                return rules;
              }),
              grammarProgressProvider.overrideWith(
                (_) => broken && !brokenRules
                    ? Stream.error(StateError('progress'))
                    : Stream.value(const {}),
              ),
            ],
          );
          expect(
            find.text('Impossible de lire tes progrès de leçons.'),
            findsOneWidget,
          );
          expect(find.textContaining('LEÇON'), findsNothing);
          broken = false;
          await _tap(tester, _key(WidgetKeys.homeLessonsRetry));
          expect(find.text('LEÇON 1 SUR 3'), findsOneWidget);
          expect(opened.uris, isEmpty);
          await unmountScreen(tester);
        },
      );
    }
  });

  testWidgets('the header shows the pair and the streak, the last line the '
      'words known', (tester) async {
    await _pump(tester, due: 0);
    expect(find.text('FR → KO'), findsOneWidget);
    expect(find.text('3 JOURS'), findsOneWidget);
    expect(find.text('Tu connais 33 mots sur 48.'), findsOneWidget);
    await unmountScreen(tester);

    await _pump(tester, due: 0, known: (known: 1, total: 48));
    expect(find.text('Tu connais 1 mot sur 48.'), findsOneWidget);
    await unmountScreen(tester);

    await _pump(tester, due: 0, streak: 1, known: (known: 0, total: 0));
    expect(find.text('1 JOUR'), findsOneWidget);
    // Nothing to count yet: no line.
    expect(find.textContaining('Tu connais'), findsNothing);
    await unmountScreen(tester);
  });

  group('pair picker', () {
    Future<void> open(WidgetTester tester) =>
        _tap(tester, _key(WidgetKeys.homePairPicker));

    testWidgets('it announces the selected pair', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester, due: 0);
      void check(String a, String b, bool selected) {
        final data = tester
            .getSemantics(_key(WidgetKeys.homePair(a, b)))
            .getSemanticsData();
        expect(data.flagsCollection.isButton, isTrue);
        expect(data.flagsCollection.isSelected.toBoolOrNull(), selected);
        expect(data.hasAction(SemanticsAction.tap), isTrue);
        expect(data.label, contains('→'));
        expect(data.label, isNot(contains('🇫🇷')));
      }

      await open(tester);
      check('fr', 'ko', true);
      check('ko', 'fr', false);
      await _tap(tester, _key(WidgetKeys.homePair('ko', 'fr')));
      await open(tester);
      check('fr', 'ko', false);
      check('ko', 'fr', true);
      semantics.dispose();
      await unmountScreen(tester);
    });

    testWidgets('the large card stays as it was behind the sheet', (
      tester,
    ) async {
      await _pump(tester, due: 0, lists: Stream.value([_list('a', 'Animaux')]));
      final card = tester.getSize(_key(WidgetKeys.todayStart));
      await open(tester);
      expect(find.text(tr('v3.lists_loading')), findsNothing);
      expect(tester.getSize(_key(WidgetKeys.todayStart)), card);
      await unmountScreen(tester);
    });

    testWidgets('it offers the six V1 directions, each selectable', (
      tester,
    ) async {
      await _pump(tester, due: 0);
      expect(guidedLearningPairs, const [
        ('fr', 'ko'),
        ('en', 'ko'),
        ('ko', 'fr'),
        ('ko', 'en'),
        ('fr', 'en'),
        ('en', 'fr'),
      ]);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(TodayScreen)),
      );
      for (final (a, b) in guidedLearningPairs.reversed) {
        await open(tester);
        await _tap(tester, _key(WidgetKeys.homePair(a, b)));
        expect(container.read(defaultPairProvider), (a, b));
        expect(
          find.text('${a.toUpperCase()} → ${b.toUpperCase()}'),
          findsOneWidget,
        );
      }
      await unmountScreen(tester);
    });

    testWidgets('a new pair gets its starter lists', (tester) async {
      final seeded = <(String, String)>[];
      await _pump(
        tester,
        due: 0,
        wrap: (screen) => SessionBootstrap(child: screen),
        overrides: [
          seedStarterListsProvider.overrideWith((ref) async {
            seeded.add(ref.watch(defaultPairProvider));
          }),
        ],
      );
      expect(seeded, [('fr', 'ko')]);
      await open(tester);
      await _tap(tester, _key(WidgetKeys.homePair('ko', 'fr')));
      expect(seeded, [('fr', 'ko'), ('ko', 'fr')]);
      await unmountScreen(tester);
    });
  });

  testWidgets('Today counts the due cards only while it is on screen', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final dao = _DueQueries();
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        ShellRoute(
          builder: (_, _, child) => ShellRouteVisibility(child: child),
          routes: [
            GoRoute(path: '/home', builder: (_, _) => const TodayScreen()),
            GoRoute(path: '/inside', builder: (_, _) => const Scaffold()),
          ],
        ),
        GoRoute(path: '/over', builder: (_, _) => const Scaffold()),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...signedInAs(_user),
          progressDaoProvider.overrideWithValue(dao),
          myListsProvider.overrideWith((_) => Stream.value(const [])),
          recentlyStudiedListIdsProvider.overrideWith(
            (_) => Stream.value(const []),
          ),
          knownWordsProvider.overrideWith(
            (_, _) => Stream.value((known: 0, total: 0)),
          ),
          displayedStreakProvider.overrideWithValue(0),
          grammarRulesProvider.overrideWith((_, _) async => const []),
          grammarProgressProvider.overrideWith((_) => Stream.value(const {})),
        ],
        child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    expect(dao.active, 1);
    dao.streams.last.add(3);
    await tester.pumpAndSettle();
    for (final cover in ['/inside', '/over']) {
      unawaited(router.push(cover));
      await tester.pumpAndSettle();
      expect(dao.active, 0, reason: cover);
      await tester.pump(const Duration(minutes: 2));
      expect(dao.active, 0, reason: cover);
      router.pop();
      await tester.pumpAndSettle();
      expect(dao.active, 1, reason: cover);
      dao.streams.last.add(2);
      await tester.pumpAndSettle();
      expect(find.text('2 cartes à revoir'), findsOneWidget);
    }
    await unmountScreen(tester);
    expect(dao.active, 0);
  });

  testWidgets('a touch on a card sends the rings of the pond from its centre, '
      'and a third touch sends none until the first ones end', (tester) async {
    await _pump(tester, due: 3);
    final rings = find
        .descendant(
          of: find.byType(PondWater),
          matching: find.byType(CustomPaint),
        )
        .at(1);
    final change = _key(WidgetKeys.todayChange);
    // Cancelled touches: the rings start at the touch, nothing opens.
    Future<void> touch(Finder target) async {
      final gesture = await tester.startGesture(tester.getCenter(target));
      await gesture.cancel();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    await touch(_start);
    expect(rings, paintsExactlyCountTimes(#drawCircle, 1));
    expect(
      rings,
      paints..something(
        (method, arguments) =>
            method == #drawCircle &&
            ((arguments[0] as Offset) - tester.getCenter(_start)).distance < .1,
      ),
    );
    await touch(change);
    await touch(_start);
    await tester.pump(const Duration(seconds: 1));
    expect(rings, paintsExactlyCountTimes(#drawCircle, 4));
    await tester.pumpAndSettle();
    expect(rings, paintsExactlyCountTimes(#drawCircle, 0));
    await touch(_start);
    expect(rings, paintsExactlyCountTimes(#drawCircle, 1));
    await tester.pumpAndSettle();
    await unmountScreen(tester);
  });

  for (final locale in ['fr', 'en', 'ko']) {
    testWidgets('everything can be reached on a small phone with text twice '
        'as large in $locale', (tester) async {
      await _useLanguage(tester, locale);
      final opened = await _pump(
        tester,
        due: 12,
        rules: [_rule('un')],
        textScale: 2,
      );
      tester.view.physicalSize = const Size(960, 1704);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final key in [
        WidgetKeys.homePairPicker,
        WidgetKeys.todayStart,
        WidgetKeys.todayChange,
        WidgetKeys.todayLesson,
        WidgetKeys.todayOther,
      ]) {
        await tester.ensureVisible(_key(key));
        await tester.pumpAndSettle();
        final size = tester.getSize(_key(key));
        expect(size.height, greaterThanOrEqualTo(48), reason: key);
        expect(size.width, greaterThanOrEqualTo(48), reason: key);
      }
      await _tap(tester, _key(WidgetKeys.todayOther));
      expect(opened.uris, hasLength(1));
      expect(tester.takeException(), isNull);
      await unmountScreen(tester);
    });
  }

  for (final theme in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('each text has the colour of its surface in $theme', (
      tester,
    ) async {
      await _pump(tester, due: 12, rules: [_rule('un')], theme: theme);
      final palette = theme == ThemeMode.dark
          ? PondPalette.dark
          : PondPalette.light;
      Color color(String text) => tester
          .renderObject<RenderParagraph>(find.text(text))
          .text
          .style!
          .color!;
      // The palette test measures each of these pairs at 4.5 to 1.
      expect(color('12 cartes à revoir'), PondPalette.ink);
      expect(color('AUJOURD’HUI'), PondPalette.action);
      expect(color('Cartes à retourner'), PondPalette.inkSecondary);
      expect(color('Changer'), PondPalette.link);
      expect(color('Commencer'), PondPalette.onAction);
      for (final onWater in [
        'bonjour.',
        'Leçon un',
        'Autre activité',
        'Tu connais 33 mots sur 48.',
      ]) {
        expect(color(onWater), palette.onWater, reason: onWater);
      }
      expect(color('LEÇON 1 SUR 1'), palette.label);
      await unmountScreen(tester);
    });
  }
}
