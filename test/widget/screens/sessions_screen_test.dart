import 'dart:convert';
import 'dart:math' as math;

import 'package:easy_localization/easy_localization.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ponderin/core/theme/pond_palette.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/domain/entities/quiz_session.dart';
import 'package:ponderin/presentation/providers/quiz/quiz_history_provider.dart';
import 'package:ponderin/presentation/providers/quiz/quiz_provider.dart';
import 'package:ponderin/presentation/providers/quiz/session_words.dart';
import 'package:ponderin/presentation/providers/quiz/streak_provider.dart';
import 'package:ponderin/presentation/screens/sessions/past_session_screen.dart';
import 'package:ponderin/presentation/screens/sessions/sessions_screen.dart';
import 'package:ponderin/presentation/widgets/pond_words.dart';

import '../../helpers/pump_screen.dart';

/// My sessions and the summary of a past one, on canned providers.

final _now = DateTime(2026, 7, 3, 18);

QuizSession _session({
  int correct = 3,
  int total = 3,
  String id = 's1',
  String listName = 'Animaux',
  QuizMode mode = QuizMode.typing,
  QuizDirectionChoice direction = QuizDirectionChoice.frToKo,
  DateTime? on,
  SessionWords? words,
}) => QuizSession(
  id: id,
  userId: 'u',
  listName: listName,
  mode: mode,
  direction: direction,
  cardCount: total,
  correctCount: correct,
  durationSeconds: 61,
  masteredWordCount: 5,
  completedAt: on ?? _now,
  words: words,
);

Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  setUpAll(initTestLocalization);

  // The French interface the copy comes from: figures in French format
  // (narrow no-break space between thousands).
  setUp(() {
    final previousLocale = Intl.defaultLocale;
    Intl.defaultLocale = 'fr';
    addTearDown(() => Intl.defaultLocale = previousLocale);
  });

  Future<void> speak(WidgetTester tester, String locale) async {
    final copy = (await tester.runAsync(
      () => rootBundle.loadString('assets/translations/$locale.json'),
    ))!;
    loadTestLocalization(locale, jsonDecode(copy) as Map<String, dynamic>);
    addTearDown(initTestLocalization);
    Intl.defaultLocale = locale;
  }

  Future<void> pump(
    WidgetTester tester, {
    List<QuizSession> sessions = const [],
    ({int sessions, int cards, int correct})? totals,
    bool totalsFail = false,
    int? mastered = 5,
    List<(DateTime, int)>? points,
    ThemeMode themeMode = ThemeMode.light,
  }) => pumpScreen(
    tester,
    screen: const SessionsScreen(),
    themeMode: themeMode,
    overrides: [
      currentStudyDayProvider.overrideWithValue(_now),
      masteredWordsProvider.overrideWith(
        (ref) => mastered == null
            ? Stream.error(StateError('disk'))
            : Stream.value(mastered),
      ),
      quizHistoryProvider.overrideWith((ref) async => sessions),
      statsTotalsProvider.overrideWith(
        (ref) async => totalsFail
            ? throw StateError('disk')
            : totals ??
                  (
                    sessions: sessions.length,
                    cards: sessions.fold(0, (sum, s) => sum + s.cardCount),
                    correct: sessions.fold(0, (sum, s) => sum + s.correctCount),
                  ),
      ),
      masteredOverTimeProvider.overrideWith(
        (ref) async =>
            points ?? [(DateTime(2026, 7, 14), 3), (DateTime(2026, 7, 15), 5)],
      ),
    ],
    routes: [
      GoRoute(
        path: '/sessions/:id',
        builder: (_, state) =>
            PastSessionScreen(sessionId: state.pathParameters['id']!),
      ),
    ],
  );

  testWidgets('the sessions stand under the day they ended on, the last '
      'first', (tester) async {
    await pump(
      tester,
      sessions: [
        _session(id: 'a', listName: 'Soir'),
        _session(id: 'b', listName: 'Matin', on: DateTime(2026, 7, 3, 1)),
        _session(id: 'c', listName: 'Hier', on: DateTime(2026, 7, 2, 23, 59)),
        _session(id: 'd', listName: 'Vieux', on: DateTime(2026, 6, 28)),
      ],
    );
    final order = [
      'sessions.today'.tr(),
      'Soir',
      'Matin',
      'sessions.yesterday'.tr(),
      '28 juin',
      'Vieux',
    ];
    final tops = [
      for (final text in order) tester.getTopLeft(find.text(text).first).dy,
    ];
    expect(tops, [...tops]..sort());
    expect(find.text('sessions.today'.tr()), findsOneWidget);
  });

  testWidgets('a session shows its list, its mode and its score', (
    tester,
  ) async {
    await pump(
      tester,
      sessions: [
        _session(correct: 2),
        _session(
          id: 's2',
          listName: 'Fruits',
          mode: QuizMode.voice,
          correct: 1,
          total: 4,
        ),
      ],
    );
    Finder inRow(String id, Finder finder) =>
        find.descendant(of: _key(WidgetKeys.sessionRow(id)), matching: finder);
    expect(inRow('s1', find.text('Animaux')), findsOne);
    expect(inRow('s1', find.text('Écrire la réponse, 2 sur 3')), findsOne);
    expect(inRow('s2', find.text('Fruits')), findsOne);
    expect(inRow('s2', find.text('Répondre à voix haute, 1 sur 4')), findsOne);
    final bar = tester.widget<PondShareBar>(
      inRow('s2', find.byType(PondShareBar)),
    );
    expect((bar.known, bar.total), (1, 4));
  });

  testWidgets('the total counts every session, card and right answer, and '
      'the row the words mastered now', (tester) async {
    await pump(
      tester,
      sessions: [
        _session(),
        _session(id: 's2'),
      ],
      // The whole history, beyond the sessions listed (V1-13).
      totals: (sessions: 120, cards: 1500, correct: 1200),
      mastered: 7,
    );
    expect(
      find.text('120 séances, réponses justes : 1\u202f200 sur 1\u202f500'),
      findsOneWidget,
    );
    // Not the latest session's own count (5 in _session).
    expect(
      find.descendant(
        of: _key(WidgetKeys.sessionsMastered),
        matching: find.text('7'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('one session is counted in the singular', (tester) async {
    await pump(tester, sessions: [_session(correct: 2)]);
    expect(find.text('1 séance, réponses justes : 2 sur 3'), findsOneWidget);
  });

  testWidgets('unreadable totals fall back to the listed sessions, and an '
      'unreadable mastered count to a dash', (tester) async {
    await pump(
      tester,
      sessions: [
        _session(total: 4),
        _session(id: 's2', total: 6),
      ],
      totalsFail: true,
      mastered: null,
    );
    expect(find.text('2 séances, réponses justes : 6 sur 10'), findsOneWidget);
    expect(
      find.descendant(
        of: _key(WidgetKeys.sessionsMastered),
        matching: find.text('—'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('an unreadable history shows a translated error, never the raw '
      'one, and is read again', (tester) async {
    var readable = false;
    await pumpScreen(
      tester,
      screen: const SessionsScreen(),
      overrides: [
        currentStudyDayProvider.overrideWithValue(_now),
        masteredWordsProvider.overrideWith((ref) => Stream.value(0)),
        quizHistoryProvider.overrideWith(
          (ref) async => readable ? [_session()] : throw StateError('disk'),
        ),
        statsTotalsProvider.overrideWith(
          (ref) async => (sessions: 1, cards: 3, correct: 3),
        ),
      ],
    );
    expect(find.text('sessions.error'.tr()), findsOneWidget);
    expect(find.textContaining('disk'), findsNothing);
    readable = true;
    await tester.tap(_key(WidgetKeys.sessionsRetry));
    await tester.pumpAndSettle();
    expect(find.text('Animaux'), findsOneWidget);
  });

  testWidgets('an empty history says there is no session yet', (tester) async {
    await pump(tester);
    expect(find.text('sessions.empty'.tr()), findsOneWidget);
    expect(_key(WidgetKeys.sessionsTotals), findsNothing);
  });

  group('mastered words', () {
    Future<void> open(WidgetTester tester) async {
      await tester.tap(_key(WidgetKeys.sessionsMastered));
      await tester.pumpAndSettle();
    }

    testWidgets('the mastered chart draws one point per session, in order', (
      tester,
    ) async {
      await pump(tester, sessions: [_session()]);
      expect(find.byType(LineChart), findsNothing);
      await open(tester);
      final chart = tester.widget<LineChart>(find.byType(LineChart));
      expect(
        chart.data.lineBarsData.single.spots.map((spot) => (spot.x, spot.y)),
        [(0.0, 3.0), (1.0, 5.0)],
      );
      // Its dates read day/month in French (STAT-08).
      expect(find.text('14/7'), findsOneWidget);
      expect(find.text('15/7'), findsOneWidget);
    });

    testWidgets('without a session, it says when the chart comes', (
      tester,
    ) async {
      await pump(tester, points: const []);
      await open(tester);
      expect(find.text('sessions.chart_empty'.tr()), findsOneWidget);
    });
  });

  // STAT-08 (V1-13): dates and numbers follow the interface language.
  for (final (locale, day, total) in [
    ('en', '3 Jun', '1 session, right answers: 1,200 out of 1,500'),
    ('ko', '6월 3일', '학습 1회, 답 1,500개 중 1,200개 정답'),
  ]) {
    testWidgets('dates and numbers follow the $locale interface', (
      tester,
    ) async {
      await speak(tester, locale);
      await pump(
        tester,
        sessions: [_session(on: DateTime(2026, 6, 3))],
        totals: (sessions: 1, cards: 1500, correct: 1200),
      );
      expect(find.text(day), findsOneWidget);
      expect(find.text(total), findsOneWidget);
      // The chart's dates read month/day in both languages.
      await tester.tap(_key(WidgetKeys.sessionsMastered));
      await tester.pumpAndSettle();
      expect(find.text('7/14'), findsOneWidget);
    });
  }

  group('a past session', () {
    Future<void> open(WidgetTester tester, QuizSession session) async {
      await pump(tester, sessions: [session]);
      await tester.tap(_key(WidgetKeys.sessionRow(session.id)));
      await tester.pumpAndSettle();
    }

    testWidgets('opens on its summary: what it was, its score, its words, and '
        'only the way back', (tester) async {
      await open(
        tester,
        _session(
          correct: 1,
          total: 4,
          mode: QuizMode.flashcard,
          direction: QuizDirectionChoice.both,
          words: (
            toStudy: [(target: '사과', base: 'pomme')],
            known: [(target: '배', base: 'poire')],
          ),
        ),
      );
      expect(find.text('Animaux'), findsOneWidget);
      expect(
        find.text('Cartes à retourner · Les deux sens · 3 juil.'),
        findsOneWidget,
      );
      expect(find.text('25\u00a0%'), findsOneWidget);
      expect(
        find.descendant(
          of: _key(WidgetKeys.summaryToStudy),
          matching: find.text('사과'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: _key(WidgetKeys.summaryKnown),
          matching: find.text('배'),
        ),
        findsOneWidget,
      );
      expect(_key(WidgetKeys.summaryRestart), findsNothing);
      expect(_key(WidgetKeys.summaryStudyMissed), findsNothing);
      expect(find.text('sessions.words_not_kept'.tr()), findsNothing);
      await tester.tap(_key(WidgetKeys.summaryDone));
      await tester.pumpAndSettle();
      expect(_key(WidgetKeys.screenSessions), findsOneWidget);
    });

    testWidgets('from before its words were kept says so', (tester) async {
      await open(tester, _session());
      expect(find.text('sessions.words_not_kept'.tr()), findsOneWidget);
      expect(_key(WidgetKeys.summaryToStudy), findsNothing);
    });

    for (final (what, read, shown) in [
      ('no longer in the history', true, 'sessions.gone'),
      ('that cannot be read', false, 'sessions.error'),
    ]) {
      testWidgets('$what says so', (tester) async {
        await pumpScreen(
          tester,
          screen: const PastSessionScreen(sessionId: 'gone'),
          overrides: [
            quizHistoryProvider.overrideWith(
              (ref) async => read ? [_session()] : throw StateError('disk'),
            ),
          ],
        );
        expect(find.text(shown.tr()), findsOneWidget);
      });
    }
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('every text on the water reads at 4.5:1 (${mode.name} theme)', (
      tester,
    ) async {
      await pump(
        tester,
        themeMode: mode,
        sessions: [_session(correct: 1, total: 4)],
      );
      final context = tester.element(_key(WidgetKeys.sessionsTotals));
      final water = PondPalette.of(context).water;
      for (final text in tester.widgetList<Text>(
        find.descendant(
          of: _key(WidgetKeys.sessionRow('s1')),
          matching: find.byType(Text),
        ),
      )) {
        for (final ground in water) {
          final a = text.style!.color!.computeLuminance();
          final b = ground.computeLuminance();
          expect(
            (math.max(a, b) + .05) / (math.min(a, b) + .05),
            greaterThanOrEqualTo(4.5),
            reason: '${text.data} on $ground',
          );
        }
      }
    });
  }
}
