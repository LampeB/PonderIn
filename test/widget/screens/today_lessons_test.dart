import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ponderin/core/widget_keys.dart';
import 'package:ponderin/data/datasources/local/app_database.dart';
import 'package:ponderin/data/datasources/local/daos/progress_dao.dart';
import 'package:ponderin/domain/entities/app_user.dart';
import 'package:ponderin/domain/entities/grammar_rule.dart';
import 'package:ponderin/presentation/providers/grammar/grammar_provider.dart';
import 'package:ponderin/presentation/providers/lists/vocabulary_provider.dart';
import 'package:ponderin/presentation/screens/home/today_screen.dart';

import '../../helpers/pump_screen.dart';
import '../../helpers/local_owner.dart';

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
  child: TodayScreen(),
);

/// The lesson card shows the lesson [n] of [total], with its title
/// in the locale of the test's app, English.
void _expectLesson(GrammarRule rule, int n, int total) {
  final card = find.byKey(const ValueKey(WidgetKeys.todayLesson));
  for (final text in ['LEÇON $n SUR $total', rule.title('en')]) {
    expect(
      find.descendant(of: card, matching: find.text(text)),
      findsOneWidget,
    );
  }
}

void main() {
  late List<GrammarRule> koreanRules;
  late List<GrammarRule> frenchRules;

  setUpAll(() async {
    await initTestLocalization();
    final container = ProviderContainer();
    try {
      koreanRules = await container.read(grammarRulesProvider('ko').future);
      frenchRules = await container.read(grammarRulesProvider('fr').future);
    } finally {
      container.dispose();
    }
  });

  testWidgets(
    'Today watches live SQLite mastery for the active account and curriculum',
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
          ...signedInFrom(account),
          appDatabaseProvider.overrideWithValue(db),
          progressDaoProvider.overrideWithValue(eligibility),
          myListsProvider.overrideWith((_) => Stream.value([])),
          dueCountForPairProvider.overrideWith((_, _) => Stream.value(13)),
        ],
      );
      final providers = ProviderScope.containerOf(
        tester.element(find.byType(TodayScreen)),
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
        fail('Today did not receive its expected $language lesson snapshot');
      }

      await waitForLessonReads(
        'ko',
        (progress) => progress[first]?.mastered == true,
      );
      _expectLesson(koreanRules[1], 2, koreanRules.length);
      await tester.runAsync(() => record('u', second, threshold: 2));
      await waitForLessonReads(
        'ko',
        (progress) => progress[second]?.mastered == true,
      );
      _expectLesson(koreanRules[2], 3, koreanRules.length);

      providers.read(account.notifier).state = _learner('other');
      await tester.pump();
      await waitForLessonReads('ko', (progress) => progress.containsKey(third));
      _expectLesson(koreanRules[0], 1, koreanRules.length);

      await tester.tap(find.byKey(const ValueKey(WidgetKeys.homePairPicker)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey(WidgetKeys.homePair('ko', 'fr'))));
      await tester.pumpAndSettle();
      await waitForLessonReads('fr', (progress) => progress.containsKey(third));
      _expectLesson(frenchRules[0], 1, frenchRules.length);

      providers.read(account.notifier).state = _learner('u');
      await tester.pump();
      await waitForLessonReads(
        'fr',
        (progress) => progress.containsKey(french),
      );
      _expectLesson(frenchRules[1], 2, frenchRules.length);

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
