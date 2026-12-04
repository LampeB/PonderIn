import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_kr/data/seed/declared_answers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a seed word lends its declared answers to quiz cards', () async {
    final declared = DeclaredAnswers(rootBundle);
    expect(await declared.forWord(seedId: 'oui', lang: 'ko', word: '네'), ['예']);
    expect(
      await declared.forWord(seedId: 'bonjour', lang: 'en', word: 'hello'),
      ['hi'],
    );
  });

  test(
    'an edited word, a user concept or an unknown language gets none',
    () async {
      final declared = DeclaredAnswers(rootBundle);
      expect(
        await declared.forWord(seedId: 'oui', lang: 'ko', word: '응'),
        isEmpty,
      );
      expect(
        await declared.forWord(seedId: null, lang: 'ko', word: '네'),
        isEmpty,
      );
      expect(
        await declared.forWord(seedId: 'oui', lang: 'xx', word: '네'),
        isEmpty,
      );
    },
  );
}
