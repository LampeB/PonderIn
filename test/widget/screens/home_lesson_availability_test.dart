import 'dart:async';
import 'dart:convert';

import 'package:drift/native.dart';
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
import 'package:vocab_kr/core/widget_keys.dart';
import 'package:vocab_kr/data/datasources/local/app_database.dart';
import 'package:vocab_kr/data/datasources/local/daos/progress_dao.dart';
import 'package:vocab_kr/domain/entities/app_user.dart';
import 'package:vocab_kr/domain/entities/grammar_rule.dart';
import 'package:vocab_kr/domain/entities/vocabulary_list.dart';
import 'package:vocab_kr/presentation/providers/auth/auth_provider.dart';
import 'package:vocab_kr/presentation/providers/grammar/grammar_provider.dart';
import 'package:vocab_kr/presentation/providers/lists/vocabulary_provider.dart';
import 'package:vocab_kr/presentation/screens/home/v3_home_screen.dart';

import '../../helpers/pump_screen.dart';

typedef _Mastery = Map<String, ({int shown, int correct, bool mastered})>;

class _EligibilityProbeDao extends ProgressDao {
  _EligibilityProbeDao(super.db);

  final prerequisiteReads = <(String, String)>[];
  final drillPoolReads = <(String, String)>[];

  @override
  Stream<List<GrammarPrerequisiteRow>> watchGrammarPrerequisites({
    required String userId,
    required String targetLang,
    required Set<String> tokens,
  }) {
    prerequisiteReads.add((userId, targetLang));
    return super.watchGrammarPrerequisites(
      userId: userId,
      targetLang: targetLang,
      tokens: tokens,
    );
  }

  @override
  Stream<List<GrammarDrillRow>> watchGrammarDrillWords(
    String userId,
    String targetLang,
  ) {
    drillPoolReads.add((userId, targetLang));
    return super.watchGrammarDrillWords(userId, targetLang);
  }
}

AppUser _learner(String id) => AppUser(
  id: id,
  email: '$id@example.test',
  username: id,
  createdAt: DateTime(2026),
);

const _home = MediaQuery(
  data: MediaQueryData(disableAnimations: true),
  child: V3HomeScreen(),
);

Future<Map<String, dynamic>> _loadCopy(String locale) async =>
    jsonDecode(await rootBundle.loadString('assets/translations/$locale.json'))
        as Map<String, dynamic>;

void _expectLessons(
  WidgetTester tester,
  Map<String, dynamic> copy, {
  int? mastered,
  int? remaining,
}) {
  final label = copy['v3.lessons_read'] as String;
  final tile = tester
      .element(find.text(label))
      .findAncestorWidgetOfExactType<Column>()!;
  expect(tile.children.whereType<Text>().map((text) => text.data), [
    mastered?.toString() ?? '—',
    label,
    if (remaining != null)
      (copy['v3.to_discover'] as String).replaceAll('{count}', '$remaining'),
  ]);
  final headline = remaining == null
      ? copy['v3.see_lessons'] as String
      : (copy['v3.lessons_remaining'] as String).replaceAll(
          '{count}',
          '$remaining',
        );
  expect(
    find.descendant(
      of: find.byKey(const ValueKey(WidgetKeys.homeGrammar)),
      matching: find.text(headline),
    ),
    findsOneWidget,
  );
}

void main() {
  late List<GrammarRule> koreanRules;
  late List<GrammarRule> frenchRules;
  late Map<String, dynamic> frenchCopy;

  setUpAll(() async {
    await initTestLocalization();
    frenchCopy = await _loadCopy('fr');
    final container = ProviderContainer();
    try {
      koreanRules = await container.read(grammarRulesProvider('ko').future);
      frenchRules = await container.read(grammarRulesProvider('fr').future);
    } finally {
      container.dispose();
    }
  });

  for (final locale in ['fr', 'en', 'ko']) {
    testWidgets('Home lesson reads fail and recover independently in $locale', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final copy = (await tester.runAsync(() => _loadCopy(locale)))!;
      final translations = Translations(copy);
      Localization.load(
        Locale(locale),
        translations: translations,
        fallbackTranslations: translations,
      );
      addTearDown(initTestLocalization);

      final ruleReads = <Completer<List<GrammarRule>>>[];
      final progressReads = <StreamController<_Mastery>>[];
      final now = DateTime(2026);
      final list = VocabularyList(
        id: 'list',
        ownerId: 'u',
        name: 'My list',
        wordCount: 7,
        createdAt: now,
        updatedAt: now,
      );
      await pumpScreen(
        tester,
        screen: _home,
        overrides: [
          currentUserProvider.overrideWithValue(_learner('u')),
          myListsProvider.overrideWith((_) => Stream.value([list])),
          dueCountForPairProvider.overrideWith((_, _) => Stream.value(13)),
          grammarRulesProvider.overrideWith((_, _) {
            final future = Completer<List<GrammarRule>>();
            ruleReads.add(future);
            return future.future;
          }),
          grammarProgressProvider.overrideWith((ref) {
            final stream = StreamController<_Mastery>();
            progressReads.add(stream);
            ref.onDispose(stream.close);
            return stream.stream;
          }),
        ],
        routes: [
          for (final path in ['/grammar', '/daily-path', '/lists'])
            GoRoute(
              path: path,
              builder: (_, _) => Scaffold(key: ValueKey(path)),
            ),
        ],
      );
      final loading = find.text(copy['v3.lessons_loading'] as String);
      final error = find.text(copy['v3.lessons_error'] as String);
      final retry = find.byKey(const ValueKey(WidgetKeys.homeLessonsRetry));
      final dueLabel = (copy['v3.words_due'] as String).replaceAll(
        '{count}',
        '13',
      );
      void expectOtherEntries() {
        expect(find.text(dueLabel), findsWidgets);
        expect(find.text('7'), findsOneWidget);
        expect(find.text(copy['v3.my_lists'] as String), findsOneWidget);
        expect(find.text(copy['v3.choose_activity'] as String), findsOneWidget);
      }

      progressReads.single.add(const {});
      await tester.pumpAndSettle();
      expect(loading, findsOneWidget);
      expect(retry, findsNothing);
      _expectLessons(tester, copy);
      expectOtherEntries();

      ruleReads.single.completeError(StateError('catalog could not load'));
      await tester.pumpAndSettle();
      expect(error, findsOneWidget);
      _expectLessons(tester, copy);
      expectOtherEntries();

      final path = find.byKey(const ValueKey(WidgetKeys.homeGrammar));
      await tester.ensureVisible(path);
      await tester.tap(path);
      await tester.pumpAndSettle();
      await tester.tap(find.text(copy['v3.see_lessons'] as String).last);
      await tester.pumpAndSettle();
      final lessonsRoute = find.byKey(const ValueKey('/grammar'));
      expect(lessonsRoute, findsOneWidget);
      GoRouter.of(tester.element(lessonsRoute)).pop();
      await tester.pumpAndSettle();

      final daily = find.byKey(const ValueKey(WidgetKeys.homeDailyPath));
      await tester.ensureVisible(daily);
      await tester.tap(daily);
      await tester.pumpAndSettle();
      final dayRoute = find.byKey(const ValueKey('/daily-path'));
      expect(dayRoute, findsOneWidget);
      GoRouter.of(tester.element(dayRoute)).pop();
      await tester.pumpAndSettle();

      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(ruleReads, hasLength(2));
      expect(progressReads, hasLength(1));
      expect(loading, findsOneWidget);
      _expectLessons(tester, copy);

      ruleReads.last.complete(koreanRules);
      await tester.pumpAndSettle();
      _expectLessons(tester, copy, mastered: 0, remaining: koreanRules.length);
      final first = koreanRules.first.id;
      progressReads.single.add({first: (shown: 5, correct: 5, mastered: true)});
      await tester.pumpAndSettle();
      _expectLessons(
        tester,
        copy,
        mastered: 1,
        remaining: koreanRules.length - 1,
      );

      progressReads.single.addError(StateError('progress failed after data'));
      await tester.pumpAndSettle();
      expect(error, findsOneWidget);
      _expectLessons(tester, copy);
      expectOtherEntries();

      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(ruleReads, hasLength(2));
      expect(progressReads, hasLength(2));
      expect(loading, findsOneWidget);
      _expectLessons(tester, copy);
      progressReads.last.add({first: (shown: 5, correct: 5, mastered: true)});
      await tester.pumpAndSettle();
      _expectLessons(
        tester,
        copy,
        mastered: 1,
        remaining: koreanRules.length - 1,
      );
      expect(retry, findsNothing);

      progressReads.last.addError(StateError('progress unavailable again'));
      await tester.pumpAndSettle();
      final myLists = find.text(copy['v3.my_lists'] as String);
      await tester.ensureVisible(myLists);
      await tester.tap(myLists);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('/lists')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await unmountScreen(tester);
    });
  }

  testWidgets(
    'Home watches live SQLite mastery for the active account and curriculum',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final eligibility = _EligibilityProbeDao(db);
      final account = StateProvider<AppUser>((_) => _learner('u'));
      final first = koreanRules[0].id;
      final second = koreanRules[1].id;
      final third = koreanRules[2].id;
      final french = frenchRules.first.id;
      Future<void> record(String user, String rule, {int threshold = 1}) async {
        await db.grammarProgressDao.recordAnswer(
          userId: user,
          ruleId: rule,
          correct: true,
          masteredWhenCorrectReaches: threshold,
        );
      }

      await tester.runAsync(() async {
        await record('u', first);
        await record('u', second, threshold: 2);
        await record('u', french);
        await record('u', 'obsolete-lesson');
        await record('other', third);
      });
      await pumpScreen(
        tester,
        screen: _home,
        settle: false,
        overrides: [
          currentUserProvider.overrideWith((ref) => ref.watch(account)),
          appDatabaseProvider.overrideWithValue(db),
          progressDaoProvider.overrideWithValue(eligibility),
          myListsProvider.overrideWith((_) => Stream.value([])),
          dueCountForPairProvider.overrideWith((_, _) => Stream.value(13)),
        ],
      );
      final providers = ProviderScope.containerOf(
        tester.element(find.byType(V3HomeScreen)),
      );
      Future<void> waitForLessonReads(
        String language,
        bool Function(_Mastery) hasExpectedProgress,
      ) async {
        final rules = grammarRulesProvider(language);
        expect(providers.exists(rules), isTrue);
        for (var i = 0; i < 30; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 2)),
          );
          await tester.pump(const Duration(milliseconds: 1));
          final progress = providers
              .read(grammarProgressProvider)
              .asData
              ?.value;
          if (providers.read(rules).asData != null &&
              progress != null &&
              hasExpectedProgress(progress)) {
            return;
          }
        }
        fail('Home did not receive its expected $language lesson snapshot');
      }

      await waitForLessonReads(
        'ko',
        (progress) => progress[first]?.mastered == true,
      );
      _expectLessons(
        tester,
        frenchCopy,
        mastered: 1,
        remaining: koreanRules.length - 1,
      );
      await tester.runAsync(() => record('u', second, threshold: 2));
      await waitForLessonReads(
        'ko',
        (progress) => progress[second]?.mastered == true,
      );
      _expectLessons(
        tester,
        frenchCopy,
        mastered: 2,
        remaining: koreanRules.length - 2,
      );

      providers.read(account.notifier).state = _learner('other');
      await tester.pump();
      await waitForLessonReads('ko', (progress) => progress.containsKey(third));
      _expectLessons(
        tester,
        frenchCopy,
        mastered: 1,
        remaining: koreanRules.length - 1,
      );

      await tester.tap(find.byKey(const ValueKey(WidgetKeys.homePairPicker)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey(WidgetKeys.homePair('ko', 'fr'))));
      await tester.pumpAndSettle();
      await waitForLessonReads('fr', (progress) => progress.containsKey(third));
      _expectLessons(
        tester,
        frenchCopy,
        mastered: 0,
        remaining: frenchRules.length,
      );

      providers.read(account.notifier).state = _learner('u');
      await tester.pump();
      await waitForLessonReads(
        'fr',
        (progress) => progress.containsKey(french),
      );
      _expectLessons(
        tester,
        frenchCopy,
        mastered: 1,
        remaining: frenchRules.length - 1,
      );

      for (final lang in ['ko', 'fr']) {
        expect(providers.exists(ruleStatusesProvider(lang)), isFalse);
        expect(providers.exists(grammarPrerequisitesProvider(lang)), isFalse);
        expect(providers.exists(grammarModuleProvider(lang)), isFalse);
        expect(providers.exists(drillWordsProvider(lang)), isFalse);
      }
      expect(eligibility.prerequisiteReads, isEmpty);
      expect(eligibility.drillPoolReads, isEmpty);
      expect(tester.takeException(), isNull);
      await unmountScreen(tester);
    },
  );
}
