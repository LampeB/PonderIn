import 'dart:typed_data';

import 'package:string_similarity/string_similarity.dart';
import 'package:unorm_dart/unorm_dart.dart' as unorm;

import '../constants/app_constants.dart';
import '../extensions/string_ext.dart';
import 'french_phonetics.dart';
import 'hangul_decomposer.dart';
import 'stt_debug_log.dart';

enum ValidationResultType { exact, acceptable, typo, incorrect }

class ValidationResult {
  const ValidationResult({
    required this.isCorrect,
    required this.score,
    required this.type,
    this.feedback,
    this.matchedWord,
    this.isOtherWord = false,
  });

  final bool isCorrect;
  final double score;
  final ValidationResultType type;
  final String? feedback;
  final String? matchedWord;

  /// The best match is another Korean word the app knows (VOICE-21): refused,
  /// whatever its [score].
  final bool isOtherWord;
}

abstract final class AnswerValidator {
  /// Spoken-answer acceptance threshold. Mutable: user-tunable in settings
  /// ("tolérance vocale") — accents, environments and patience differ.
  /// Typed answers keep the fixed [AppConstants.fuzzyThresholdTyping].
  static double drivingThreshold = AppConstants.fuzzyThresholdDriving;

  /// The first recognizer candidate that validates as correct, or null.
  /// Speech engines frequently rank a near-homophone above the user's
  /// actual word (field log 2026-07-06: primary "병환이" 0.87 with
  /// alternate "병아리" 1.00 — the answer); grading must consider every
  /// candidate, not just the top transcript.
  ///
  /// Candidates come from the most to the least likely: once one of them is
  /// another known word ([knownWords]), a later one passes only when it is
  /// the answer itself, not when it merely sounds like it.
  static String? firstCorrect({
    required List<String> candidates,
    required List<String> acceptedAnswers,
    String? langCode,
    bool isDrivingMode = false,
    bool preserveGrammar = false,
    Set<String> knownWords = const {},
  }) {
    var otherWordHeard = false;
    for (final candidate in candidates) {
      final v = validate(
        userAnswer: candidate,
        acceptedAnswers: acceptedAnswers,
        langCode: langCode,
        isDrivingMode: isDrivingMode,
        preserveGrammar: preserveGrammar,
        knownWords: knownWords,
      );
      // The [ValidationResultType.exact] tier starts at 0.98: one wrong letter
      // in a long sentence.
      if (v.isCorrect && (!otherWordHeard || v.score == 1)) return candidate;
      otherWordHeard = otherWordHeard || v.isOtherWord;
    }
    return null;
  }

  /// Removes disambiguation annotations from an accepted answer:
  /// "café (boisson)" → "café". Spoken/typed answers never contain the
  /// parenthetical, so scoring against the raw string only rejected
  /// correct answers over and over (field log 2026-07-09: "café" vs
  /// "café (boisson)" failed dozens of times in one session). Nested
  /// parentheses go too: « two (and not (three)) » → « two ».
  static String stripAnnotations(String s) {
    // One linear pass with a stack: a long run of nested parentheses (an
    // imported list) must not slow the quiz down, and an unclosed « ( »
    // stays text (« café (au lait »).
    final chars = s.split('');
    final drop = List<bool>.filled(chars.length, false);
    final open = <int>[];
    for (var k = 0; k < chars.length; k++) {
      if (chars[k] == '(') {
        open.add(k);
      } else if (chars[k] == ')' && open.isNotEmpty) {
        final start = open.removeLast();
        if (open.isEmpty) {
          for (var d = start; d <= k; d++) {
            drop[d] = true;
          }
        }
      }
    }
    final out = StringBuffer();
    for (var k = 0; k < chars.length; k++) {
      if (!drop[k]) {
        out.write(chars[k]);
      } else if (k == 0 || !drop[k - 1]) {
        out.write(' ');
      }
    }
    return out.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// The forms of an accepted answer that speech is graded against: the
  /// annotation goes first, so a "/" inside it (« I agree (contrast: I
  /// disagree / I do not agree) ») is not a variant separator, then each side
  /// of a slash (« riz / repas ») is a variant of its own.
  static List<String> spokenVariants(String answer) => [
    for (final part in _slashSides(stripAnnotations(answer)))
      if (part.trim().isNotEmpty) part.trim(),
  ];

  /// [words] as [validate] compares them with what was heard, for its
  /// `knownWords`: each spoken variant, normalised and without spaces.
  static Set<String> spokenKeys(Iterable<String> words, String langCode) => {
    for (final word in words)
      // Nearly every Korean word, read directly: a learner may have thousands.
      if (_plainHangul.hasMatch(word))
        word.replaceAll(' ', '')
      else
        for (final variant in spokenVariants(word))
          _spokenWords(variant, langCode).join(),
  }..remove('');

  static final _plainHangul = RegExp(r'^[가-힣 ]+$');

  /// Each side of a « / »: a gender ending is a whole word
  /// (« encantado/a » is « encantado » or « encantada », never « a »), and
  /// the « to » of an English verb holds for every side (« to see / watch »
  /// is « to see » or « to watch », never « watch »).
  static List<String> _slashSides(String text) {
    final sides = text
        .replaceAllMapped(
          RegExp(r'(\p{L}+)(os|o)/(as|a)(?!\p{L})', unicode: true),
          (m) => '${m[1]}${m[2]} / ${m[1]}${m[3]}',
        )
        .split('/')
        .map((side) => side.trim())
        .toList();
    if (sides.length > 1 && sides.first.startsWith('to ')) {
      return [
        for (final side in sides) side.startsWith('to ') ? side : 'to $side',
      ];
    }
    return sides;
  }

  /// [knownWords]: the Korean words of the app, as [spokenKeys]. A spoken
  /// Korean answer that is exactly another of them is refused (VOICE-21).
  static ValidationResult validate({
    required String userAnswer,
    required List<String> acceptedAnswers,
    String? langCode,
    bool isDrivingMode = false,
    bool preserveGrammar = false,
    bool typed = false,
    Set<String> knownWords = const {},
  }) {
    if (preserveGrammar) {
      return _validateGrammar(
        userAnswer,
        acceptedAnswers,
        spoken: isDrivingMode,
      );
    }
    if (typed) return _validateTyped(userAnswer, acceptedAnswers);

    // Spoken answers, V1 (Thomas, 7 December 2026, evening): one similarity
    // score, nothing else. Speech is graded on what dictation wrote, and
    // dictation is approximate: « pas con » is most likely « pas bon » misheard.
    // The best-matching run of words is scored, so words around the answer
    // (« euh », « s'il vous plaît ») do not count. No rule on meaning: a
    // wrong answer that sounds like the right one may pass (« bon » for
    // « pas bon »); docs/seed-content-authoring.md lists it as a known limit.
    // One exception, in Korean, where short words are close to each other
    // (Thomas, 25 December 2026): another word the app knows is refused.
    final variants = <String>{
      for (final a in acceptedAnswers) ...spokenVariants(a),
    }.toList();
    sttLog(
      '[VAL] validate: transcript="$userAnswer"  accepted=$variants  isDrivingMode=$isDrivingMode',
    );
    final french = langCode == 'fr';
    final heard = _spokenWords(userAnswer, langCode);
    if (heard.isEmpty) {
      sttLog('[VAL] → empty transcript → incorrect');
      return const ValidationResult(
        isCorrect: false,
        score: 0,
        type: ValidationResultType.incorrect,
      );
    }
    final threshold = isDrivingMode
        ? drivingThreshold
        : AppConstants.fuzzyThresholdTyping;

    final own = knownWords.isEmpty || langCode != 'ko'
        ? null
        : spokenKeys(variants, 'ko');
    double bestScore = 0;
    String? bestMatch;
    var isOtherWord = false;
    for (final variant in variants) {
      final expected = _spokenWords(variant, langCode);
      if (expected.isEmpty) continue;
      final (:score, :other) = _bestRunScore(
        heard,
        expected,
        spoken: isDrivingMode,
        french: french,
        isOther: own == null
            ? null
            : (start, end) => _isOtherWord(
                heard,
                start,
                end,
                own: own,
                known: knownWords,
                shortest: expected.join().length,
              ),
      );
      sttLog('[VAL]   vs "$variant" → score=${score.toStringAsFixed(3)}');
      if (score > bestScore || (score == bestScore && isOtherWord && !other)) {
        bestScore = score;
        bestMatch = variant;
        isOtherWord = other;
      }
    }

    if (isOtherWord) {
      sttLog(
        '[VAL] ❌ ANOTHER KNOWN WORD  score=${bestScore.toStringAsFixed(3)}',
      );
      return ValidationResult(
        isCorrect: false,
        score: bestScore,
        type: ValidationResultType.incorrect,
        matchedWord: bestMatch,
        isOtherWord: true,
      );
    }

    if (bestScore >= 0.98) {
      sttLog('[VAL] ✅ EXACT  score=${bestScore.toStringAsFixed(3)}');
      return ValidationResult(
        isCorrect: true,
        score: bestScore,
        type: ValidationResultType.exact,
        matchedWord: bestMatch,
      );
    }
    if (bestScore >= threshold) {
      sttLog('[VAL] ✅ ACCEPTABLE  score=${bestScore.toStringAsFixed(3)}');
      return ValidationResult(
        isCorrect: true,
        score: bestScore,
        type: bestScore >= 0.90
            ? ValidationResultType.acceptable
            : ValidationResultType.typo,
        matchedWord: bestMatch,
      );
    }
    sttLog(
      '[VAL] ❌ INCORRECT  score=${bestScore.toStringAsFixed(3)}  threshold=$threshold',
    );
    return ValidationResult(
      isCorrect: false,
      score: bestScore,
      type: ValidationResultType.incorrect,
      matchedWord: bestMatch,
    );
  }

  /// The best score of [expected] against any run of [heard] words about as
  /// long as it (one word less to one word more), read with and without its
  /// spaces (« aujourd hui », « 안녕히가세요 »). A Korean run may also lose
  /// one or two trailing syllables, a particle (« 사과를 » for « 사과 »).
  ///
  /// `other` tells that every run with that score is part of another known
  /// word, as [isOther] reads the heard words from `start` to `end`.
  static ({double score, bool other}) _bestRunScore(
    List<String> heard,
    List<String> expected, {
    required bool spoken,
    required bool french,
    bool Function(int start, int end)? isOther,
  }) {
    final target = expected.join(' ');
    final glued = expected.join();
    final shortest = expected.length > 1 ? expected.length - 1 : 1;
    final longest = expected.length + 1;
    var best = 0.0;
    // The places of the runs that reach the best score.
    final places = <(int, int)>{};
    final seen = <String, double>{};
    void score(String run, int start, int end) {
      for (final (a, b) in [(run, target), (run.replaceAll(' ', ''), glued)]) {
        final s = seen['$a\u0000$b'] ??= _scoreAgainst(
          a,
          b,
          spoken: spoken,
          french: french,
        );
        if (s > best) {
          best = s;
          places.clear();
        }
        if (s == best) places.add((start, end));
      }
    }

    if (heard.length < shortest) score(heard.join(' '), 0, heard.length);
    for (var length = shortest; length <= longest && best < 0.98; length++) {
      for (var start = 0; start + length <= heard.length; start++) {
        final run = heard.sublist(start, start + length).join(' ');
        score(run, start, start + length);
        // Only a run longer than the answer can hold a particle to cut.
        if (run.replaceAll(' ', '').length > glued.length &&
            HangulDecomposer.containsHangul(run)) {
          for (var cut = 1; cut <= 2 && cut < run.length; cut++) {
            final kept = run.substring(0, run.length - cut).trimRight();
            // The cut may take a whole word off (« 가다 네 »).
            score(kept, start, start + kept.split(' ').length);
          }
        }
      }
    }
    return (
      score: best,
      other:
          isOther != null &&
          best > 0 &&
          places.every((place) => isOther(place.$1, place.$2)),
    );
  }

  /// Whether the heard words from [start] to [end], alone or with the words
  /// around them, are another word the app knows: « 가다 » for « 사다 », but
  /// also « 저녁 » for « 저 » and « 안녕히 가세요 » for « 가 ». An accepted
  /// form ([own]) said as it is, or with a particle, is never another word.
  /// « 사과를 » answers « 사과 » even when the learner also added « 사과를 »;
  /// after one syllable a particle proves nothing (« 사과 » for « 사 »).
  /// With a particle, another word must be at least as long as the answer
  /// ([shortest]): « 가기 », « 고기 » misheard, is not the particle « 가 ».
  /// Any other ending makes an unknown word (« 사다리 » is not « 사다 »).
  static bool _isOtherWord(
    List<String> heard,
    int start,
    int end, {
    required Set<String> own,
    required Set<String> known,
    required int shortest,
  }) {
    final said = heard.sublist(start, end).join();
    if (own.contains(said)) return false;
    for (final particle in _particles) {
      if (!said.endsWith(particle)) continue;
      final word = said.substring(0, said.length - particle.length);
      if (word.length > 1 && own.contains(word)) return false;
    }
    for (var from = start; from >= 0; from--) {
      for (var to = end; to <= heard.length; to++) {
        final run = heard.sublist(from, to).join();
        final last = heard[to - 1].length;
        for (var cut = 0; cut <= 2 && cut < last; cut++) {
          final word = run.substring(0, run.length - cut);
          if (own.contains(word)) break;
          if (known.contains(word) &&
              (cut == 0 ||
                  (word.length >= shortest &&
                      _particles.contains(run.substring(word.length))))) {
            return true;
          }
        }
      }
    }
    return false;
  }

  /// Korean particles of one or two syllables, as they follow a noun, and the
  /// polite endings said after one (« 사과요 »).
  static const _particles = [
    '은', '는', '이', '가', '을', '를', '의', '에', '도', '만', '과', '와', //
    '로', '으로', '에서', '에게', '한테', '까지', '부터', '하고', '처럼', '보다', '이랑', //
    '요', '이요', '예요',
  ];

  /// Whether [heard], a result that may still grow, ends with the beginning
  /// of another known word: « 저 » before « 저녁 », « 안녕히 계세 » before
  /// « 안녕히 계세요 ». It must not win before the final result.
  static bool mayBecomeOtherWord(
    String heard, {
    required List<String> acceptedAnswers,
    required String langCode,
    required Set<String> knownWords,
  }) {
    if (langCode != 'ko' || knownWords.isEmpty) return false;
    final own = spokenKeys(acceptedAnswers, 'ko');
    final words = _spokenWords(heard, 'ko');
    return [
      for (var from = 0; from < words.length; from++) words.skip(from).join(),
    ].any(
      (end) => knownWords.any(
        (word) =>
            word.length > end.length &&
            word.startsWith(end) &&
            !own.contains(word),
      ),
    );
  }

  /// The words a spoken answer is graded on: [_normalize]d, split on
  /// anything but letters and digits, and a figure from 0 to 10 read as the
  /// language's word (« 7 » is « sept », « 7개 » is « 일곱 개 »).
  static List<String> _spokenWords(String text, String? langCode) {
    final numbers = _numberWords[langCode];
    var t = _normalize(text, french: langCode == 'fr');
    if (numbers != null) {
      t = t.replaceAllMapped(
        RegExp(r'(?<!\d)(10|\d)(?!\d)'),
        (m) => ' ${numbers[int.parse(m[1]!)]} ',
      );
    }
    return t
        .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
        .where((w) => w.isNotEmpty)
        .toList();
  }

  /// The words for 0 to 10, as [_normalize] writes them (no accents). The
  /// catalogue's number cards are 1 to 10; Korean cards use native numbers.
  static const _numberWords = {
    'fr': [
      'zero', 'un', 'deux', 'trois', 'quatre', 'cinq', 'six', 'sept', //
      'huit', 'neuf', 'dix',
    ],
    'en': [
      'zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', //
      'eight', 'nine', 'ten',
    ],
    'es': [
      'cero', 'uno', 'dos', 'tres', 'cuatro', 'cinco', 'seis', 'siete', //
      'ocho', 'nueve', 'diez',
    ],
    'it': [
      'zero', 'uno', 'due', 'tre', 'quattro', 'cinque', 'sei', 'sette', //
      'otto', 'nove', 'dieci',
    ],
    'de': [
      'null', 'eins', 'zwei', 'drei', 'vier', 'funf', 'sechs', 'sieben', //
      'acht', 'neun', 'zehn',
    ],
    'ko': ['영', '하나', '둘', '셋', '넷', '다섯', '여섯', '일곱', '여덟', '아홉', '열'],
  };

  /// Typed vocabulary answers (V1-09). A typed answer is right only when it
  /// is written as the dictionary writes the answer (Thomas, 7 December
  /// 2026), once [typedText] is applied: Unicode form, case, accents,
  /// ligatures, punctuation and extra spaces are ignored. Apostrophes,
  /// hyphens and spaces are part of the word: « aujourdhui », « peut etre »
  /// and « 안녕히가세요 » are not « aujourd'hui », « peut-être » and « 안녕히
  /// 가세요 ». Nothing may be added or left out: no article (« le chat » is
  /// not « chat »), no « to » (« buy » is not « to buy », « to to buy » is
  /// nothing). No similarity, phonetics, word splitting or particle
  /// stripping: those accepted "pas beau" for "beau", "impossible" for
  /// "possible" and "사과나무" for "사과". Speech keeps its own tolerances.
  static ValidationResult _validateTyped(
    String userAnswer,
    List<String> acceptedAnswers,
  ) {
    final input = typedText(userAnswer);
    if (input.isNotEmpty) {
      for (final answer in acceptedAnswers) {
        if (typedForms(answer).contains(input) ||
            // The answer as the card shows it, annotation and « / »
            // included, or the same without its annotation (`and / with`
            // for `and / with (spoken)`): a learner who copies the
            // correction is right.
            _shownText(userAnswer) == _shownText(answer) ||
            _shownText(userAnswer) == _shownText(stripAnnotations(answer))) {
          return ValidationResult(
            isCorrect: true,
            score: 1,
            type: ValidationResultType.exact,
            matchedWord: answer,
          );
        }
      }
    }
    return const ValidationResult(
      isCorrect: false,
      score: 0,
      type: ValidationResultType.incorrect,
    );
  }

  /// Normalised typed text: accents removed (Hangul recomposes), lower case,
  /// œ and æ expanded, punctuation dropped, every apostrophe written ' and
  /// every hyphen written -, without spaces around them, and spaces
  /// collapsed.
  static String typedText(String text) => unorm
      .nfc(unorm.nfd(text).replaceAll(RegExp('[̀-ͯ]'), ''))
      .toLowerCase()
      .replaceAll('œ', 'oe')
      .replaceAll('æ', 'ae')
      .replaceAll(RegExp('[’‘ʼ`´＇]'), "'")
      .replaceAll(_dashes, '-')
      // « encantado/a »: a slash between two letters is part of the word
      // (« encantadoa » is nothing).
      .replaceAllMapped(
        RegExp(r'(\p{L})/(\p{L})', unicode: true),
        (m) => '${m[1]}⁄${m[2]}',
      )
      .replaceAll(_typedPunctuation, '')
      .replaceAllMapped(RegExp(r"\s*(['-])\s*"), (m) => m[1]!)
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  /// [typedText] that keeps parentheses and slashes, so only the answer
  /// as shown (« café (boisson) ») matches, not its words run together.
  static String _shownText(String text) => typedText(
    text
        // The markers themselves, typed, are nothing: « café ¤boisson¦ ».
        .replaceAll(RegExp('[¤¦¬]'), '')
        .replaceAll('(', '¤')
        .replaceAll(')', '¦')
        .replaceAll('/', '¬'),
  );

  /// [typedText] without its spaces, apostrophes and hyphens: two answers
  /// with the same key are typed almost the same way. The content gate uses
  /// it to keep declared variants apart.
  static String typedKey(String text) =>
      typedText(text).replaceAll(RegExp("[ '-]"), '');

  /// Hyphens and dashes, the figure dash and the minus sign included.
  static final _dashes = RegExp('[‐‑‒–—−－]');

  /// Every punctuation mark but the apostrophe and the hyphen, full-width
  /// ones included (« 잘 지내요？ »). Symbols stay: « a=b » is not « ab ».
  static final _typedPunctuation = RegExp(
    r"[^\p{L}\p{N}\p{M}\p{S}\s'-]",
    unicode: true,
  );

  /// Every normalised form an accepted answer may be typed in: its
  /// annotation-free form ("café (boisson)" → "café"), both readings of an
  /// attached optional ending ("enchanté(e)" → "enchanté", "enchantée"), and
  /// each side of a slash ("riz / repas", never both at once), split once the
  /// annotation is gone.
  static Set<String> typedForms(String answer) {
    final optional = RegExp(r'(\p{L})\((\p{L}+)\)', unicode: true);
    final forms = <String>{};
    for (final reading in [
      answer.replaceAllMapped(optional, (m) => m[1]!),
      answer.replaceAllMapped(optional, (m) => '${m[1]}${m[2]}'),
    ]) {
      final bare = stripAnnotations(reading);
      forms.addAll(_slashSides(bare).map(typedText));
      // « encantado/a » typed as the dictionary writes it.
      if (RegExp(r'\p{L}/\p{L}', unicode: true).hasMatch(bare)) {
        forms.add(typedText(bare));
      }
    }
    return forms..remove('');
  }

  /// Grammar drills test the form itself, including articles, elisions,
  /// endings and particles. Speech recognition may add sentence punctuation.
  static ValidationResult _validateGrammar(
    String userAnswer,
    List<String> acceptedAnswers, {
    required bool spoken,
  }) {
    String normalize(String text) {
      if (spoken) {
        text = text.trimRight().replaceFirst(RegExp(r'[.!?…]+$'), '');
      }
      return unorm
          .nfc(text)
          .trim()
          .toLowerCase()
          .replaceAll('’', "'")
          .replaceAll(RegExp(r'\s+'), ' ');
    }

    final input = normalize(userAnswer);
    if (input.isNotEmpty) {
      for (final answer in acceptedAnswers) {
        if (normalize(answer) == input) {
          return ValidationResult(
            isCorrect: true,
            score: 1,
            type: ValidationResultType.exact,
            matchedWord: answer,
          );
        }
      }
    }
    return const ValidationResult(
      isCorrect: false,
      score: 0,
      type: ValidationResultType.incorrect,
    );
  }

  /// Korean initial lenis/aspirated/tense consonants are near-homophonous
  /// word-initially (밥 is pronounced with a voiceless ㅂ ≈ 팝) — NATIVE
  /// speakers produce these; STT picks either spelling (field 2026-07-13:
  /// a native speaker's 밥 transcribed 팝, scored 0.50). Spoken mode
  /// collapses the classes before jamo similarity; typed mode never does —
  /// spelling distinctions are the point when typing.
  static const _laxJamo = {
    'ㅍ': 'ㅂ',
    'ㅃ': 'ㅂ',
    'ㅌ': 'ㄷ',
    'ㄸ': 'ㄷ',
    'ㅋ': 'ㄱ',
    'ㄲ': 'ㄱ',
    'ㅊ': 'ㅈ',
    'ㅉ': 'ㅈ',
    'ㅆ': 'ㅅ',
  };

  // Jamo are single BMP code units — split('') is safe here.
  static String _laxKorean(String jamo) =>
      jamo.split('').map((c) => _laxJamo[c] ?? c).join();

  static double _scoreAgainst(
    String a,
    String b, {
    required bool spoken,
    required bool french,
  }) {
    if (a.isEmpty || b.isEmpty) return 0.0;
    if (a == b) return 1.0;

    final isKorean =
        HangulDecomposer.containsHangul(a) ||
        HangulDecomposer.containsHangul(b);

    final directScore = _similarity(a, b);

    if (isKorean) {
      final jamoA = _cached(a, 'j', HangulDecomposer.decompose);
      final jamoB = _cached(b, 'j', HangulDecomposer.decompose);
      var best = directScore;
      final jamoScore = _similarity(jamoA, jamoB);
      if (jamoScore > best) best = jamoScore;
      if (spoken) {
        // Capped below 1.0 so phonetic equivalence can't claim EXACT.
        final laxScore = _similarity(
          _laxKorean(jamoA),
          _laxKorean(jamoB),
        ).clamp(0.0, 0.95);
        if (laxScore > best) best = laxScore;
      }
      return best;
    }

    if (!french) return directScore;

    // French: also score in sound-space — STT errors are phonetic
    // ("Mauvi" for "mauvais" shares no bigrams but the same sounds).
    // Capped at 0.97 so only orthographic identity reaches the EXACT tier.
    final phoneticA = _cached(a, 'p', FrenchPhonetics.encode);
    final phoneticB = _cached(b, 'p', FrenchPhonetics.encode);
    // Empty encodings carry no evidence. The generic similarity library
    // treats two empty strings as identical (e.g. est/des both lose endings).
    if (phoneticA.isEmpty || phoneticB.isEmpty) return directScore;
    final phoneticScore = _similarity(phoneticA, phoneticB).clamp(0.0, 0.97);
    return directScore > phoneticScore ? directScore : phoneticScore;
  }

  /// The higher of two similarities: shared letter pairs (good on long
  /// strings) and edit distance (fair on short ones: « pakon » is one
  /// letter from « pabon »).
  static double _similarity(String a, String b) {
    final longest = a.length > b.length ? a.length : b.length;
    final shortest = a.length < b.length ? a.length : b.length;
    // Lengths this far apart cannot reach 0.5 on either measure, below every
    // tolerance (Souple is 0.55): skip the work, on every partial result.
    if (longest > 2 && shortest < longest / 3) return 0;
    final pairs = a.similarityTo(b);
    if (longest == 0) return pairs;
    final edits = 1 - _editDistance(a, b) / longest;
    return pairs > edits ? pairs : edits;
  }

  static int _editDistance(String a, String b) {
    // Two rows of code units: called for every run of every partial result.
    var previous = Int32List(b.length + 1);
    var current = Int32List(b.length + 1);
    for (var j = 0; j <= b.length; j++) {
      previous[j] = j;
    }
    for (var i = 1; i <= a.length; i++) {
      current[0] = i;
      final ca = a.codeUnitAt(i - 1);
      for (var j = 1; j <= b.length; j++) {
        final substitute =
            previous[j - 1] + (ca == b.codeUnitAt(j - 1) ? 0 : 1);
        final delete = previous[j] + 1;
        final insert = current[j - 1] + 1;
        var best = substitute < delete ? substitute : delete;
        if (insert < best) best = insert;
        current[j] = best;
      }
      final swap = previous;
      previous = current;
      current = swap;
    }
    return previous[b.length];
  }

  /// Jamo and French sound codes of the words being graded: the same runs
  /// come back on every partial result and every candidate.
  static final _codes = <String, String>{};

  static String _cached(String text, String kind, String Function(String) f) {
    if (_codes.length > 4000) _codes.clear();
    return _codes.putIfAbsent('$kind$text', () => f(text));
  }

  static String _normalize(String text, {required bool french}) {
    // French elisions collapse the article into the word — "l'eau", "d'eau",
    // "j'aime". STT (and users) answer with the article glued on, which
    // scored "l'eau" vs "eau" at 0.67 and failed the card over and over
    // (field log 2026-07-19: the water card was unanswerable). Stripping the
    // elided prefix makes the word-split pass see the bare word.
    final normalized = text.trim().toLowerCase().removeAccents();
    if (!french) return normalized;
    final apostrophes = normalized.replaceAll('’', "'");
    final bare = apostrophes.replaceAll(
      RegExp(r"\b(?:l|d|j|m|n|s|t|c|qu)'"),
      '',
    );
    // An isolated elision can itself be a study entry. It carries its literal
    // identity; stripping it cannot make every other elision an exact answer.
    return bare.trim().isEmpty ? apostrophes : bare;
  }
}
