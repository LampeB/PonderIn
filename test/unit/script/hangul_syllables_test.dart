import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_kr/core/script/hangul_syllables.dart';

void main() {
  test('a syllable splits into its letters and builds back', () {
    expect(HangulSyllables.letters('한'), ['ㅎ', 'ㅏ', 'ㄴ']);
    expect(HangulSyllables.letters('아'), ['ㅇ', 'ㅏ']);
    expect(HangulSyllables.compose(['ㅎ', 'ㅏ', 'ㄴ']), '한');
    expect(HangulSyllables.compose(['ㅇ', 'ㅏ']), '아');
    for (final s in ['가', '닭', '쀍', '이', '읽']) {
      expect(HangulSyllables.compose(HangulSyllables.letters(s)), s);
    }
  });

  test('letters in the wrong order or role build nothing', () {
    expect(HangulSyllables.compose(['ㅏ', 'ㅎ', 'ㄴ']), isNull);
    expect(HangulSyllables.compose(['ㅎ', 'ㄴ']), isNull);
    expect(HangulSyllables.compose(['ㅎ']), isNull);
    expect(HangulSyllables.compose(['ㅎ', 'ㅏ', 'ㅏ']), isNull);
    expect(HangulSyllables.compose(['ㅎ', 'ㅏ', 'ㄴ', 'ㄴ']), isNull);
  });

  test('an isolated syllable romanises in the Revised Romanization', () {
    for (final (s, rr) in [
      ('아', 'a'),
      ('어', 'eo'),
      ('으', 'eu'),
      ('가', 'ga'),
      ('라', 'ra'),
      ('까', 'kka'),
      ('차', 'cha'),
      ('한', 'han'),
      ('밥', 'bap'),
      ('옷', 'ot'),
      ('강', 'gang'),
      ('말', 'mal'),
      ('의', 'ui'),
      ('외', 'oe'),
    ]) {
      expect(HangulSyllables.romanize(s), rr, reason: s);
    }
  });
}
