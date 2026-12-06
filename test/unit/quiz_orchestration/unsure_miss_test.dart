import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_kr/services/quiz_orchestration/unsure_miss.dart';

void main() {
  bool unsure(List<String> heard, {bool grammar = false}) => isUnsureMiss(
    heard: heard,
    acceptedAnswers: const ['고양이'],
    langCode: 'ko',
    grammar: grammar,
  );

  group('isUnsureMiss (HF-11)', () {
    test('a wrong answer close to the right one is not sure', () {
      expect(unsure(['고향이']), isTrue); // scores 0.67
    });

    test('a clearly different word is a sure miss', () {
      expect(unsure(['강아지']), isFalse); // scores 0.2
      expect(unsure(['개']), isFalse);
    });

    test('any close alternative makes the miss unsure', () {
      expect(unsure(['강아지', '고향이']), isTrue);
    });

    test('nothing heard is not a miss to repeat', () {
      expect(unsure(['', '  ']), isFalse);
      expect(unsure([]), isFalse);
    });

    test('grammar is graded on the exact form, never close', () {
      expect(unsure(['고향이'], grammar: true), isFalse);
    });
  });
}
