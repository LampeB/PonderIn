/// Hangul syllable structure for the Niveau 0 course: split a syllable into
/// its letters, build one back from letters, and romanise an isolated
/// syllable in the Revised Romanization.
abstract final class HangulSyllables {
  static const initials = [
    'ㄱ', 'ㄲ', 'ㄴ', 'ㄷ', 'ㄸ', 'ㄹ', 'ㅁ', 'ㅂ', 'ㅃ', 'ㅅ', //
    'ㅆ', 'ㅇ', 'ㅈ', 'ㅉ', 'ㅊ', 'ㅋ', 'ㅌ', 'ㅍ', 'ㅎ',
  ];
  static const vowels = [
    'ㅏ', 'ㅐ', 'ㅑ', 'ㅒ', 'ㅓ', 'ㅔ', 'ㅕ', 'ㅖ', 'ㅗ', 'ㅘ', //
    'ㅙ', 'ㅚ', 'ㅛ', 'ㅜ', 'ㅝ', 'ㅞ', 'ㅟ', 'ㅠ', 'ㅡ', 'ㅢ', 'ㅣ',
  ];
  static const finals = [
    '', 'ㄱ', 'ㄲ', 'ㄳ', 'ㄴ', 'ㄵ', 'ㄶ', 'ㄷ', 'ㄹ', 'ㄺ', //
    'ㄻ', 'ㄼ', 'ㄽ', 'ㄾ', 'ㄿ', 'ㅀ', 'ㅁ', 'ㅂ', 'ㅄ', 'ㅅ',
    'ㅆ', 'ㅇ', 'ㅈ', 'ㅊ', 'ㅋ', 'ㅌ', 'ㅍ', 'ㅎ',
  ];

  static const _initialRr = [
    'g', 'kk', 'n', 'd', 'tt', 'r', 'm', 'b', 'pp', 's', //
    'ss', '', 'j', 'jj', 'ch', 'k', 't', 'p', 'h',
  ];
  static const _vowelRr = [
    'a', 'ae', 'ya', 'yae', 'eo', 'e', 'yeo', 'ye', 'o', 'wa', //
    'wae', 'oe', 'yo', 'u', 'wo', 'we', 'wi', 'yu', 'eu', 'ui', 'i',
  ];
  // A final consonant is said with its representative sound.
  static const _finalRr = [
    '', 'k', 'k', 'k', 'n', 'n', 'n', 't', 'l', 'k', //
    'm', 'l', 'l', 'l', 'p', 'l', 'm', 'p', 'p', 't',
    't', 'ng', 't', 't', 'k', 't', 'p', 't',
  ];

  static bool isSyllable(String s) =>
      s.runes.length == 1 && s.runes.first >= 0xAC00 && s.runes.first <= 0xD7A3;

  /// The letters of [syllable] in writing order: initial, vowel, final.
  static List<String> letters(String syllable) {
    final offset = syllable.runes.first - 0xAC00;
    final fin = finals[offset % 28];
    return [
      initials[offset ~/ (21 * 28)],
      vowels[(offset % (21 * 28)) ~/ 28],
      if (fin.isNotEmpty) fin,
    ];
  }

  /// The syllable written with [letters] (initial, vowel, optional final),
  /// or null when they do not form one.
  static String? compose(List<String> letters) {
    if (letters.length < 2 || letters.length > 3) return null;
    final i = initials.indexOf(letters[0]);
    final v = vowels.indexOf(letters[1]);
    final f = letters.length == 3 ? finals.indexOf(letters[2]) : 0;
    if (i < 0 || v < 0 || f <= 0 && letters.length == 3) return null;
    return String.fromCharCode(0xAC00 + (i * 21 + v) * 28 + f);
  }

  /// Revised Romanization of [syllable] said on its own.
  static String romanize(String syllable) {
    final offset = syllable.runes.first - 0xAC00;
    return _initialRr[offset ~/ (21 * 28)] +
        _vowelRr[(offset % (21 * 28)) ~/ 28] +
        _finalRr[offset % 28];
  }
}
