import 'package:flutter_test/flutter_test.dart';

import 'helpers/steps.dart';
import 'helpers/test_helpers.dart';

// The V0 supports three first-class learning routes. These tests exercise the
// actual pair selection and answer direction, not merely a reverse card inside
// the default French → Korean route.
const _englishKorean = 'E2E English Korean';
const _koreanFrench = 'E2E Korean French';

void main() {
  isolatedPatrolTest(
    'Language pairs — English to Korean list studies forward',
    scenarioId:
        'language_pairs.language_pairs_english_to_korean_list_studies_forward',
    timeout: const Timeout(Duration(minutes: 3)),
    config: kFastSettle,
    ($) async {
      final app = Steps($);
      addTearDown(() => cleanupAfterTest($));

      await app.given.signedIn();
      await app.given.aCleanSlate();
      await app.given.aListWithOneWord(
        name: _englishKorean,
        french: 'hello',
        korean: '안녕하세요',
        langA: 'en',
        langB: 'ko',
      );

      await app.when.opensStartASession();
      await app.when.choosesLanguagePair('en', 'ko');
      await app.when.choosesList(_englishKorean);
      await app.when.choosesQuizType(Quiz.typing);
      await app.when.startsTheSession();
      await app.when.typesCorrectAnswerForEachCard('안녕하세요');

      await app.then.sessionScoreIs(percent: 100);
    },
  );

  isolatedPatrolTest(
    'Language pairs — Korean to French list studies forward',
    scenarioId:
        'language_pairs.language_pairs_korean_to_french_list_studies_forward',
    timeout: const Timeout(Duration(minutes: 3)),
    config: kFastSettle,
    ($) async {
      final app = Steps($);
      addTearDown(() => cleanupAfterTest($));

      await app.given.signedIn();
      await app.given.aCleanSlate();
      await app.given.aListWithOneWord(
        name: _koreanFrench,
        french: '안녕하세요',
        korean: 'bonjour',
        langA: 'ko',
        langB: 'fr',
      );

      await app.when.opensStartASession();
      await app.when.choosesLanguagePair('ko', 'fr');
      await app.when.choosesList(_koreanFrench);
      await app.when.choosesQuizType(Quiz.typing);
      await app.when.startsTheSession();
      await app.when.typesCorrectAnswerForEachCard('bonjour');

      await app.then.sessionScoreIs(percent: 100);
    },
  );

  isolatedPatrolTest(
    'Language pairs — Korean to English list studies forward',
    scenarioId:
        'language_pairs.language_pairs_korean_to_english_list_studies_forward',
    timeout: const Timeout(Duration(minutes: 3)),
    config: kFastSettle,
    ($) async {
      final app = Steps($);
      addTearDown(() => cleanupAfterTest($));

      await app.given.signedIn();
      await app.given.aCleanSlate();
      await app.given.aListWithOneWord(
        name: 'E2E Korean English',
        french: '안녕하세요',
        korean: 'hello',
        langA: 'ko',
        langB: 'en',
      );

      await app.when.opensStartASession();
      await app.when.choosesLanguagePair('ko', 'en');
      await app.when.choosesList('E2E Korean English');
      await app.when.choosesQuizType(Quiz.typing);
      await app.when.startsTheSession();
      await app.when.typesCorrectAnswerForEachCard('hello');

      await app.then.sessionScoreIs(percent: 100);
    },
  );

  isolatedPatrolTest(
    'Language pairs — French to English list studies forward',
    scenarioId:
        'language_pairs.language_pairs_french_to_english_list_studies_forward',
    timeout: const Timeout(Duration(minutes: 3)),
    config: kFastSettle,
    ($) async {
      final app = Steps($);
      addTearDown(() => cleanupAfterTest($));

      await app.given.signedIn();
      await app.given.aCleanSlate();
      await app.given.aListWithOneWord(
        name: 'E2E French English',
        french: 'bonjour',
        korean: 'hello',
        langA: 'fr',
        langB: 'en',
      );

      await app.when.opensStartASession();
      await app.when.choosesLanguagePair('fr', 'en');
      await app.when.choosesList('E2E French English');
      await app.when.choosesQuizType(Quiz.typing);
      await app.when.startsTheSession();
      await app.when.typesCorrectAnswerForEachCard('hello');

      await app.then.sessionScoreIs(percent: 100);
    },
  );

  isolatedPatrolTest(
    'Language pairs — English to French list studies forward',
    scenarioId:
        'language_pairs.language_pairs_english_to_french_list_studies_forward',
    timeout: const Timeout(Duration(minutes: 3)),
    config: kFastSettle,
    ($) async {
      final app = Steps($);
      addTearDown(() => cleanupAfterTest($));

      await app.given.signedIn();
      await app.given.aCleanSlate();
      await app.given.aListWithOneWord(
        name: 'E2E English French',
        french: 'hello',
        korean: 'bonjour',
        langA: 'en',
        langB: 'fr',
      );

      await app.when.opensStartASession();
      await app.when.choosesLanguagePair('en', 'fr');
      await app.when.choosesList('E2E English French');
      await app.when.choosesQuizType(Quiz.typing);
      await app.when.startsTheSession();
      await app.when.typesCorrectAnswerForEachCard('bonjour');

      await app.then.sessionScoreIs(percent: 100);
    },
  );
}
