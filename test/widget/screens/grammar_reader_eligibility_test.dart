import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart' show Intl;
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vocab_kr/core/theme/app_theme.dart';
import 'package:vocab_kr/core/widget_keys.dart';
import 'package:vocab_kr/data/datasources/local/app_database.dart';
import 'package:vocab_kr/domain/entities/app_user.dart';
import 'package:vocab_kr/presentation/providers/auth/auth_provider.dart';
import 'package:vocab_kr/presentation/providers/grammar/grammar_provider.dart';
import 'package:vocab_kr/presentation/providers/lists/vocabulary_provider.dart';
import 'package:vocab_kr/presentation/screens/grammar/grammar_lesson_screen.dart';
import 'package:vocab_kr/presentation/screens/grammar/grammar_screen.dart';
import 'package:vocab_kr/presentation/screens/lists/list_detail_screen.dart';
import 'package:vocab_kr/presentation/screens/quiz/start_session_screen.dart';

import '../../helpers/fake_remote.dart';
import '../../helpers/pump_screen.dart' show unmountScreen;

const _topic = 'particule-theme-eun-neun';
const _prerequisite = 'starter-greetings';

Finder _key(String key) => find.byKey(ValueKey(key));

Future<String> _graduateGreetings(
  AppDatabase db,
  ProviderContainer providers,
  AppUser learner,
) async {
  await providers.read(starterSeederProvider).ensureSeededForPair('fr', 'ko');
  final greetings = (await db.vocabularyListDao.getStarterLists(
    learner.id,
  )).singleWhere((list) => list.seedId == '$_prerequisite:fr>ko');
  final concepts = await db.conceptDao.getConceptsByList(greetings.id);
  expect(concepts, hasLength(18));
  final nouns = concepts.where((concept) => concept.category == 'nom');
  expect(nouns, hasLength(5));
  final graduated = [
    ...concepts.where((concept) => concept.category != 'nom'),
    ...nouns.take(2),
  ];
  final words = await db.conceptDao.getVariantsByConceptIds(
    [for (final concept in graduated) concept.id],
    'ko',
    firstPerConcept: true,
  );
  expect(words, hasLength(15));
  for (final word in words) {
    await db.progressDao.upsert(
      VariantProgressTableCompanion.insert(
        id: 'progress-${word.id}',
        userId: learner.id,
        variantId: word.id,
        direction: 'fr>ko',
        state: const Value('review'),
        createdAt: learner.createdAt,
        updatedAt: learner.createdAt,
      ),
    );
  }
  return greetings.id;
}

void main() {
  const viewport = Size(320, 568);
  for (final locale in ['fr', 'en', 'ko']) {
    testWidgets('the topic lesson opens but its drill explains the missing '
        'vocabulary at double text size in $locale', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = viewport;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final previousLocale = Intl.defaultLocale;
      addTearDown(() => Intl.defaultLocale = previousLocale);
      Intl.defaultLocale = locale;

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final learner = AppUser(
        id: 'learner',
        email: '',
        username: 'Learner',
        createdAt: DateTime.utc(2026),
      );
      final providers = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          vocabularyRemoteProvider.overrideWithValue(FakeRemote()),
          currentUserProvider.overrideWithValue(learner),
        ],
      );
      addTearDown(providers.dispose);
      final (greetings, copy, status) = (await tester.runAsync(() async {
        final copy =
            jsonDecode(
                  await rootBundle.loadString(
                    'assets/translations/$locale.json',
                  ),
                )
                as Map<String, dynamic>;
        final translations = Translations(copy);
        Localization.load(
          Locale(locale),
          translations: translations,
          fallbackTranslations: translations,
        );
        final greetings = await _graduateGreetings(db, providers, learner);
        final statuses = ruleStatusesProvider('ko');
        addTearDown(providers.listen(statuses, (_, _) {}).close);
        final topic = (await providers.read(
          statuses.future,
        )).singleWhere((status) => status.rule.id == _topic);
        return (greetings, copy, topic);
      }))!;
      expect(status.availability, RuleAvailability.unlocked);
      expect(status.unlockFraction, closeTo(15 / 18, 0.0001));
      expect(status.enoughWords, isFalse);

      final router = GoRouter(
        initialLocation: '/grammar',
        routes: [
          GoRoute(path: '/grammar', builder: (_, _) => const GrammarScreen()),
          GoRoute(
            path: '/grammar/:ruleId',
            builder: (_, state) =>
                GrammarLessonScreen(ruleId: state.pathParameters['ruleId']!),
          ),
          GoRoute(
            path: '/start-session-grammar',
            builder: (_, state) => StartSessionScreen(
              grammar: true,
              initialRuleId: state.uri.queryParameters['rule'],
              initialLangA: state.uri.queryParameters['langA'],
              initialLangB: state.uri.queryParameters['langB'],
            ),
          ),
          GoRoute(
            path: '/lists/:listId',
            builder: (_, state) =>
                ListDetailScreen(listId: state.pathParameters['listId']!),
          ),
        ],
      );
      addTearDown(router.dispose);

      Future<void> tap(Finder finder) async {
        await tester.tap(finder.hitTestable());
        await tester.pumpAndSettle();
      }

      Future<void> scrollTo(Finder target, Finder screen) async {
        await tester.scrollUntilVisible(
          target,
          80,
          scrollable: find.descendant(
            of: screen,
            matching: find.byType(Scrollable),
          ),
        );
        await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
        await tester.pumpAndSettle();
      }

      try {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: providers,
            child: MaterialApp.router(
              theme: AppTheme.light,
              routerConfig: router,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(2)),
                child: child!,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final openLesson = _key(WidgetKeys.grammarRuleOpenLesson(_topic));
        await scrollTo(openLesson, _key(WidgetKeys.screenGrammar));
        await tap(openLesson);
        expect(_key(WidgetKeys.screenGrammarLesson), findsOneWidget);
        final practice = _key(WidgetKeys.grammarLessonPractice);
        // The topic rule ships authored lesson pages: page through them.
        for (var i = 0; i < 12 && practice.evaluate().isEmpty; i++) {
          final next = find.byIcon(Icons.arrow_forward_rounded).first;
          await tester.ensureVisible(next);
          await tester.pumpAndSettle();
          await tester.tap(next);
          await tester.pumpAndSettle();
        }
        await tester.ensureVisible(practice);
        await tester.pumpAndSettle();
        await tap(practice);

        final configurator = _key(WidgetKeys.screenStartSession);
        final reason = find.descendant(
          of: _key(WidgetKeys.startGrammarBlocked),
          matching: find.text(
            copy['start_session.rule_not_enough_words'] as String,
          ),
        );
        final prerequisite = _key(WidgetKeys.startGrammarPrerequisite);
        final start = _key(WidgetKeys.startSessionStart);
        expect(_key(WidgetKeys.startRule(_topic)), findsNothing);
        expect(reason.hitTestable(), findsOneWidget);
        expect(prerequisite.hitTestable(), findsOneWidget);

        for (final choice in [
          _key(WidgetKeys.startQuizType('typing')),
          _key(WidgetKeys.startCount(10)),
        ]) {
          await scrollTo(choice, configurator);
          await tap(choice);
        }
        expect(tester.widget<ElevatedButton>(start).onPressed, isNull);
        expect(reason.hitTestable(), findsOneWidget);
        expect(
          tester.getRect(reason).bottom,
          lessThanOrEqualTo(viewport.height),
        );

        await tap(prerequisite);
        expect(_key(WidgetKeys.screenListDetail), findsOneWidget);
        expect(
          tester.widget<ListDetailScreen>(find.byType(ListDetailScreen)).listId,
          greetings,
        );
        await tap(_key(WidgetKeys.listDetailBack));
        expect(configurator, findsOneWidget);
        expect(reason.hitTestable(), findsOneWidget);
        await tap(
          find.descendant(
            of: configurator,
            matching: find.byIcon(Icons.arrow_back_ios_new_rounded),
          ),
        );
        expect(_key(WidgetKeys.screenGrammarLesson), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        await unmountScreen(tester);
      }
    });
  }
}
