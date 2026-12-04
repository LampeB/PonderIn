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

  test('every final keeps its representative sound', () {
    // Independent of the implementation's table: 아 + each of the 27 finals,
    // in Unicode order.
    const expected = [
      'k', 'k', 'k', 'n', 'n', 'n', 't', 'l', 'k', 'm', 'l', 'l', 'l', //
      'p', 'l', 'm', 'p', 'p', 't', 't', 'ng', 't', 't', 'k', 't', 'p', 't',
    ];
    const finals = [
      'ㄱ', 'ㄲ', 'ㄳ', 'ㄴ', 'ㄵ', 'ㄶ', 'ㄷ', 'ㄹ', 'ㄺ', 'ㄻ', 'ㄼ', 'ㄽ', //
      'ㄾ', 'ㄿ', 'ㅀ', 'ㅁ', 'ㅂ', 'ㅄ', 'ㅅ', 'ㅆ', 'ㅇ', 'ㅈ', 'ㅊ', 'ㅋ',
      'ㅌ', 'ㅍ', 'ㅎ',
    ];
    for (var i = 0; i < 27; i++) {
      final s = String.fromCharCode(0xC544 + i + 1);
      expect(HangulSyllables.letters(s).last, finals[i], reason: s);
      expect(HangulSyllables.romanize(s), 'a${expected[i]}', reason: s);
    }
  });
}
