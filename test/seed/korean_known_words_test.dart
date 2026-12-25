import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/utils/answer_validator.dart';
import 'package:ponderin/data/seed/seed_catalog.dart';

/// VOICE-21 on the whole starter catalogue: saying one Korean word for
/// another is refused, and each word still answers its own card.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Every Korean concept of the catalogue: the forms its card accepts.
  late List<List<String>> cards;
  late Set<String> known;

  setUpAll(() async {
    final layer = await SeedLanguageLayer.load(rootBundle, 'ko');
    cards = [
      for (final entry in layer.entries.values)
        [
          for (final word in entry.words) ...[word.word, ...word.accept],
        ],
    ];
    known = AnswerValidator.spokenKeys(cards.expand((forms) => forms), 'ko');
  });
  final tolerance = AnswerValidator.drivingThreshold;
  tearDown(() => AnswerValidator.drivingThreshold = tolerance);

  bool said(String heard, List<String> accepted, {bool rule = true}) =>
      AnswerValidator.validate(
        userAnswer: heard,
        acceptedAnswers: accepted,
        langCode: 'ko',
        isDrivingMode: true,
        knownWords: rule ? known : const {},
      ).isCorrect;

  /// « heard for answer » of every other word of the catalogue that passes.
  List<String> confused({required bool rule}) => [
    for (final accepted in cards)
      for (final other in cards)
        if (!identical(accepted, other))
          for (final heard in other.expand(AnswerValidator.spokenVariants))
            if (!accepted
                    .expand(AnswerValidator.spokenVariants)
                    .contains(heard) &&
                said(heard, accepted, rule: rule))
              '$heard for $accepted',
  ];

  test('no word of the catalogue passes for another, at any tolerance', () {
    for (final threshold in [0.55, 0.75, 0.85]) {
      AnswerValidator.drivingThreshold = threshold;
      expect(confused(rule: false), isNotEmpty, reason: '$threshold');
      expect(confused(rule: true), isEmpty, reason: '$threshold');
    }
  });

  test('each word of the catalogue still answers its own card', () {
    for (final accepted in cards) {
      for (final form in accepted.expand(AnswerValidator.spokenVariants)) {
        for (final heard in [form, '음 $form', '$form 주세요', '$form를']) {
          expect(said(heard, accepted), isTrue, reason: '$heard for $accepted');
        }
      }
    }
  });
}
