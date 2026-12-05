import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_kr/presentation/widgets/grammar_prerequisite_label.dart';

void main() {
  const catalog = {'food': 'seed.list.food'};

  test('shows the learner name of a list studied from the current source', () {
    expect(
      grammarPrerequisiteLabel(
        'food',
        const {'food': 'Ma nourriture'},
        catalog,
        sources: const {'food': 'en'},
        source: 'en',
      ),
      'Ma nourriture',
    );
  });

  test('a list named in another source language falls back to the catalog', () {
    // Korean → French list seen from the English → French pair (recette A5).
    expect(
      grammarPrerequisiteLabel(
        'food',
        const {'food': '음식'},
        catalog,
        sources: const {'food': 'ko'},
        source: 'en',
      ),
      'seed.list.food',
    );
  });

  test('keeps the learner name when the catalog has no entry', () {
    expect(
      grammarPrerequisiteLabel(
        'legacy',
        const {'legacy': '음식'},
        catalog,
        sources: const {'legacy': 'ko'},
        source: 'en',
      ),
      '음식',
    );
  });
}
