import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_kr/domain/entities/grammar_rule.dart';

void main() {
  test('parses authored lesson pages and their contextual example copy', () {
    final rule = GrammarRule.fromJson({
      'rule': {
        'id': 'fr-example',
        'title': {'en': 'Example'},
        'description': {'en': 'Example description'},
        'explanation': {'en': 'Example explanation'},
        'worked_examples': const [],
        'lesson_pages': [
          {
            'type': 'explain',
            'text': {'en': 'Notice the ending.', 'ko': '어미를 살펴보세요.'},
          },
          {
            'type': 'example',
            'text': {'en': 'Here is an example.'},
            'example': {
              'target': 'Je parle français.',
              'translations': {'en': 'I speak French.', 'ko': '저는 프랑스어를 해요.'},
              'detail': {'en': 'parle is the je form.'},
            },
          },
        ],
        'prerequisite_lists': const [],
        'applies_to_categories': const [],
        'min_known_words': <String, dynamic>{},
        'mechanics': <String, dynamic>{
          'type': 'plural',
          'plural': <String, dynamic>{'irregulars': <String, dynamic>{}},
        },
        'test_vectors': const [],
      },
    });

    expect(rule.lessonPages, hasLength(2));
    expect(rule.lessonPages.first.text('ko'), '어미를 살펴보세요.');
    expect(rule.lessonPages.last.example!.translation('ko'), '저는 프랑스어를 해요.');
    expect(
      rule.lessonPages.last.example!.detail('fr'),
      'parle is the je form.',
    );
  });

  test('parses a fixed quick check and rejects a malformed one', () {
    LessonPage page(Map<String, dynamic> extra) => LessonPage.fromJson({
      'type': 'check',
      'text': {'fr': 'Quelle forme ?', 'en': 'Which form?'},
      ...extra,
    });

    final check = page({
      'choices': ['친구은', '친구는'],
      'answer': 1,
      'feedback': {'fr': '친구 finit par une voyelle.'},
    });
    expect(check.isCheck, isTrue);
    expect(check.choices, ['친구은', '친구는']);
    expect(check.answer, 1);
    expect(check.feedback('fr'), '친구 finit par une voyelle.');
    expect(check.text('en'), 'Which form?');

    expect(
      page({
        'choices': ['a', 'b'],
        'answer': 2,
      }).isCheck,
      isFalse,
    );
    expect(
      page({
        'choices': ['a'],
        'answer': 0,
      }).isCheck,
      isFalse,
    );
    expect(
      page({
        'choices': ['a', 'b'],
      }).isCheck,
      isFalse,
    );
    expect(
      LessonPage.fromJson({
        'type': 'explain',
        'text': {'en': 'x'},
        'choices': ['a', 'b'],
        'answer': 0,
      }).isCheck,
      isFalse,
    );
  });

  test('keeps legacy rules lesson-free', () {
    final rule = GrammarRule.fromJson({
      'rule': {
        'id': 'fr-legacy',
        'title': {'en': 'Legacy'},
        'description': {'en': 'Legacy'},
        'explanation': {'en': 'Legacy'},
        'worked_examples': const [],
        'prerequisite_lists': const [],
        'applies_to_categories': const [],
        'min_known_words': <String, dynamic>{},
        'mechanics': <String, dynamic>{
          'type': 'plural',
          'plural': <String, dynamic>{'irregulars': <String, dynamic>{}},
        },
        'test_vectors': const [],
      },
    });

    expect(rule.lessonPages, isEmpty);
  });

  test('reads the legacy French to Korean payload of the exercise cache', () {
    final rule = GrammarRule.fromJson({
      'rule': {
        'id': 'ko-legacy',
        'title_fr': 'Particule sujet',
        'description_fr': 'Marque le sujet',
        'explanation_fr': 'Après consonne : 이',
        'worked_examples': [
          {'ko': '책이 있어요', 'fr': 'Il y a un livre'},
        ],
        'prerequisite_lists': const [],
        'applies_to_categories': const [],
        'mechanics': <String, dynamic>{'type': 'from-a-newer-app'},
      },
    });

    // Every locale falls back to the only text there is.
    expect(rule.title('en'), 'Particule sujet');
    expect(rule.description('ko'), 'Marque le sujet');
    expect(rule.explanation('en'), 'Après consonne : 이');
    final example = rule.workedExamples.single;
    expect(example.target, '책이 있어요');
    expect(example.translation('en'), 'Il y a un livre');
    // An unknown mechanics type is kept as unsupported, not a crash.
    expect(rule.mechanics, isA<UnsupportedMechanics>());
    expect(rule.minKnownWords, isEmpty);
  });

  test('a worked example prefers the locale, then English, then nothing', () {
    const example = WorkedExample(
      target: '안녕하세요',
      translations: {'en': 'Hello', 'fr': 'Bonjour'},
    );
    expect(example.translation('fr'), 'Bonjour');
    expect(example.translation('ko'), 'Hello');
    expect(
      const WorkedExample(target: '네', translations: {}).translation('fr'),
      isEmpty,
    );
  });
}
