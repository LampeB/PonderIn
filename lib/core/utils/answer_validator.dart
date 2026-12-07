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
  });

  final bool isCorrect;
  final double score;
  final ValidationResultType type;
  final String? feedback;
  final String? matchedWord;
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
  static String? firstCorrect({
    required List<String> candidates,
    required List<String> acceptedAnswers,
    String? langCode,
    bool isDrivingMode = false,
    bool preserveGrammar = false,
  }) {
    for (final candidate in candidates) {
      final v = validate(
        userAnswer: candidate,
        acceptedAnswers: acceptedAnswers,
        langCode: langCode,
        isDrivingMode: isDrivingMode,
        preserveGrammar: preserveGrammar,
      );
      if (v.isCorrect) return candidate;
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
    // One linear pass: a long run of nested parentheses (an imported list)
    // must not slow the quiz down.
    final out = StringBuffer();
    var depth = 0;
    for (final rune in s.runes) {
      final c = String.fromCharCode(rune);
      if (c == '(') {
        depth++;
        out.write(' ');
      } else if (c == ')' && depth > 0) {
        depth--;
      } else if (depth == 0) {
        out.write(c);
      }
    }
    return out.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// The forms of an accepted answer that speech is graded against: the
  /// annotation goes first, so a "/" inside it (« I agree (contrast: I
  /// disagree / I do not agree) ») is not a variant separator, then each side
  /// of a slash (« riz / repas ») is a variant of its own.
  static List<String> spokenVariants(String answer) => [
    for (final part in stripAnnotations(answer).split('/'))
      if (part.trim().isNotEmpty) part.trim(),
  ];

  static ValidationResult validate({
    required String userAnswer,
    required List<String> acceptedAnswers,
    String? langCode,
    bool isDrivingMode = false,
    bool preserveGrammar = false,
    bool typed = false,
  }) {
    if (preserveGrammar) {
      return _validateGrammar(
        userAnswer,
        acceptedAnswers,
        spoken: isDrivingMode,
      );
    }
    if (typed) return _validateTyped(userAnswer, acceptedAnswers);

    final variants = <String>{
      for (final a in acceptedAnswers) ...spokenVariants(a),
    }.toList();
    sttLog(
      '[VAL] validate: transcript="$userAnswer"  accepted=$variants  isDrivingMode=$isDrivingMode',
    );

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
    final french = langCode == 'fr';
    sttLog('[VAL] heard words: $heard  threshold=$threshold');

    double bestScore = -1;
    String? bestMatch;
    for (final variant in variants) {
      final score = _coverage(
        _spokenWords(variant, langCode, expected: true),
        heard,
        langCode: langCode,
        threshold: threshold,
        spoken: isDrivingMode,
        french: french,
      );
      sttLog('[VAL]   vs "$variant" → ${score?.toStringAsFixed(3) ?? 'no'}');
      if (score != null && score > bestScore) {
        bestScore = score;
        bestMatch = variant;
      }
    }

    if (bestMatch != null) {
      final type = bestScore >= 0.98
          ? ValidationResultType.exact
          : bestScore >= 0.90
          ? ValidationResultType.acceptable
          : ValidationResultType.typo;
      sttLog('[VAL] ✅ $type  score=${bestScore.toStringAsFixed(3)}');
      return ValidationResult(
        isCorrect: true,
        score: bestScore,
        type: type,
        matchedWord: bestMatch,
      );
    }

    // Not accepted. The score says how close it came, for the "not sure"
    // prompt (HF-11): a transcript that only fails on a negation (« pas
    // beau » for « beau ») is a clear miss and scores 0.
    double closest = 0;
    String? closestMatch;
    for (final variant in variants) {
      final words = _spokenWords(variant, langCode, expected: true);
      final failsOnNegation =
          _coverage(
            words,
            heard,
            langCode: langCode,
            threshold: threshold,
            spoken: isDrivingMode,
            french: french,
            checkNegations: false,
          ) !=
          null;
      if (failsOnNegation) {
        // A clear miss for every variant: « not a good idea » is not
        // "almost" another accepted wording.
        closest = 0;
        closestMatch = null;
        break;
      }
      // « not good idea » for « a good idea » adds a negation: a clear miss.
      // « unhappy » for « happy » reverses the word: a clear miss too, at
      // any tolerance.
      final addsNegation =
          _negationCounts(heard, langCode).fold(0, (a, b) => a + b) >
              _negationCounts(words, langCode).fold(0, (a, b) => a + b) ||
          heard.any(
            (h) =>
                words.any((w) => _negativePrefix(h, w, langCode, _closeEnough)),
          );
      final score = addsNegation
          ? 0.0
          : _scoreAgainst(
              heard.join(' '),
              words.join(' '),
              spoken: isDrivingMode,
              french: french,
            );
      if (score > closest) {
        closest = score;
        closestMatch = variant;
      }
    }
    sttLog('[VAL] ❌ INCORRECT  closest=${closest.toStringAsFixed(3)}');
    return ValidationResult(
      isCorrect: false,
      score: closest,
      type: ValidationResultType.incorrect,
      matchedWord: closestMatch,
    );
  }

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
        if (typedForms(answer).contains(input)) {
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
      .replaceAll(_typedPunctuation, '')
      .replaceAllMapped(RegExp(r"\s*(['-])\s*"), (m) => m[1]!)
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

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
      forms.addAll(bare.split('/').map(typedText));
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

    final directScore = a.similarityTo(b);

    if (isKorean) {
      final jamoA = HangulDecomposer.decompose(a);
      final jamoB = HangulDecomposer.decompose(b);
      var best = directScore;
      final jamoScore = jamoA.similarityTo(jamoB);
      if (jamoScore > best) best = jamoScore;
      if (spoken) {
        // Capped below 1.0 so phonetic equivalence can't claim EXACT.
        final laxScore = _laxKorean(
          jamoA,
        ).similarityTo(_laxKorean(jamoB)).clamp(0.0, 0.95);
        if (laxScore > best) best = laxScore;
      }
      return best;
    }

    if (!french) return directScore;

    // French: also score in sound-space — STT errors are phonetic
    // ("Mauvi" for "mauvais" shares no bigrams but the same sounds).
    // Capped at 0.97 so only orthographic identity reaches the EXACT tier.
    final phoneticA = FrenchPhonetics.encode(a);
    final phoneticB = FrenchPhonetics.encode(b);
    // Empty encodings carry no evidence. The generic similarity library
    // treats two empty strings as identical (e.g. est/des both lose endings).
    if (phoneticA.isEmpty || phoneticB.isEmpty) return directScore;
    final phoneticScore = phoneticA.similarityTo(phoneticB).clamp(0.0, 0.97);
    return directScore > phoneticScore ? directScore : phoneticScore;
  }

  /// Negation words of the V1 languages, after [_spokenWords]: French (the
  /// elided « n' » reads « ne »), English (« n't » reads « not »), Korean
  /// (안/못 before the verb, glued or not, 못 inside a word as in 잘못, 아니…
  /// for no and "is not", 않 for the long form -지 않다, -지 마세요 for "do
  /// not") and the other studiable languages (es, it, de). « sans »,
  /// « without », « sin », « senza » and « ohne » negate too.
  /// Each language has its own list: « dont » is a French relative pronoun.
  static const _negations = <String, Set<String>>{
    'fr': {
      'ne', 'pas', 'non', 'jamais', 'aucun', 'aucune', 'rien', 'nul', //
      'nulle', 'sans', 'ni',
    },
    'en': {
      'not', 'no', 'never', 'nothing', 'nobody', 'none', 'neither', 'nor', //
      'nowhere', 'without',
    },
    'ko': {'안', '못'},
    'es': {
      'no', 'nunca', 'jamas', 'nada', 'nadie', 'ninguno', 'ninguna', //
      'ningun', 'ni', 'tampoco', 'sin',
    },
    'it': {
      'no', 'non', 'mai', 'niente', 'nulla', 'nessuno', 'nessuna', //
      'nessun', 'neanche', 'nemmeno', 'neppure', 'senza',
    },
    'de': {
      'nicht', 'kein', 'keine', 'keinen', 'keinem', 'keiner', 'keins', //
      'nie', 'niemals', 'nichts', 'niemand', 'nein', 'ohne',
    },
  };

  /// Words that say "no" on their own. A speaker may add one, or repeat
  /// one (« No, no »), when the expected answer is itself negative.
  static const _interjections = <String, Set<String>>{
    'fr': {'non'},
    'en': {'no'},
    'es': {'no'},
    'it': {'no'},
    'de': {'nein'},
    'ko': {'아니', '아니요', '아뇨', '아니오'},
  };

  /// French words that negate only after « ne » (« ne … plus », « ne …
  /// personne »), never alone (« plus grand », « une personne »).
  static const _frenchAfterNe = {'plus', 'personne'};

  static List<String> _languages(String? langCode) =>
      _negations.containsKey(langCode) ? [langCode!] : _negations.keys.toList();

  /// Whether [word] negates. [afterNe]: the sentence holds a French « ne ».
  /// A learner's own word, or a language without a list, checks them all.
  static bool _isNegation(String word, String? langCode, bool afterNe) =>
      _languages(langCode).any(
        (lang) => switch (lang) {
          'ko' =>
            _negations['ko']!.contains(word) ||
                (word.startsWith('아니') && !word.startsWith('아니면')) ||
                word.startsWith('아닙') ||
                word.startsWith('아뇨') ||
                word.contains('않') ||
                // 잘못했어요 is not 잘했어요.
                word.contains('잘못') ||
                _gluedKoreanNegation(word) ||
                // -지 마세요, "don't": 가지 마세요 is not 가세요.
                word == '마' ||
                word.startsWith('마세') ||
                word == '마라' ||
                word.startsWith('마십시') ||
                word.startsWith('말아') ||
                word.startsWith('말고') ||
                word.contains('지마') ||
                word.contains('지말'),
          'fr' =>
            _negations['fr']!.contains(word) ||
                (afterNe && _frenchAfterNe.contains(word)),
          _ => _negations[lang]!.contains(word),
        },
      );

  /// Words that open with 안 without negating: 안녕, 안경, 안내… and 안
  /// "inside" with its particles.
  static const _anWords = [
    '안녕', '안경', '안내', '안전', '안쪽', '안개', '안부', '안방', '안주', //
    '안심', '안정', '안과', '안테', '안색', '안락', '안건', '안타깝', //
    '안았', '안는', '안고', '안기', '안다', '안에', '안의', '안은',
    '안을', '안이', '안으', '안약', '안면', '안팎',
  ];

  /// 안/못 glued to the verb by dictation (« 안먹어요 », « 못가요 »).
  static bool _gluedKoreanNegation(String word) =>
      word.length > 1 &&
      (word.startsWith('못') ||
          (word.startsWith('안') && !_anWords.any(word.startsWith)));

  /// French words after which « plus » and « personne » do not negate
  /// (« une personne », « le plus »).
  static const _frenchDeterminers = {
    'un', 'une', 'le', 'la', 'les', 'des', 'de', 'du', 'cette', 'chaque', //
    'en', 'au', 'aux', 'quelque', 'toute',
  };

  /// Words after which « personne » is a person (« une autre personne »).
  static const _beforeAPerson = {
    ..._frenchDeterminers,
    'autre', 'seule', 'meme', 'bonne', 'grande', 'petite', 'jeune', //
    'vieille', 'premiere', 'derniere', 'quelle', 'chere',
  };

  /// How many negations each word of [words] holds (a hyphenated word may
  /// hold one per part: « non-remboursable »). « plus » negates only after a
  /// « ne » and not after a determiner (« le plus »); « personne » negates
  /// after a « ne », or in a sentence unless a determiner or an adjective
  /// makes it a person (spoken French drops the « ne »: « j'ai vu
  /// personne »); alone, it is the word "person".
  static List<int> _negationCounts(List<String> words, String? langCode) {
    var afterNe = false;
    return [
      for (var k = 0; k < words.length; k++)
        () {
          final previous = k > 0 ? words[k - 1] : '';
          final count = words[k]
              .split('-')
              .where(
                (part) =>
                    part.isNotEmpty &&
                    _isNegation(
                      part,
                      langCode,
                      part == 'personne'
                          ? !_beforeAPerson.contains(previous) &&
                                (afterNe || words.length > 1)
                          : afterNe && !_frenchDeterminers.contains(previous),
                    ),
              )
              .length;
          if (words[k] == 'ne') afterNe = true;
          return count;
        }(),
    ];
  }

  static bool _isInterjection(String word, String? langCode) =>
      _languages(langCode).any((l) => _interjections[l]!.contains(word));

  /// The words a spoken answer is graded on: lower case, no accents, split
  /// on anything but letters, digits, apostrophes and hyphens. French elisions are
  /// dropped (« l'eau » → « eau ») except « s' » (« s'il ») and « n' »,
  /// « c' » and « j' », which read « ne », « ce » and « je »;
  /// English contractions are spelled out (« don't » → « do not »).
  static List<String> _spokenWords(
    String text,
    String? langCode, {
    bool expected = false,
  }) {
    var t = text
        .trim()
        .toLowerCase()
        .removeAccents()
        .replaceAll(RegExp('[’‘ʼ＇]'), "'")
        .replaceAll(_dashes, '-');
    if (langCode == 'fr' || langCode == null) {
      // « n'importe » is not a negation (« n'importe quel chat »).
      // « c' » reads « ce », so « c'est pas bon » holds every word of « ce
      // n'est pas bon » but its « ne ».
      t = t
          .replaceAll(RegExp(r"\bn'(?!importe)"), 'ne ')
          .replaceAll(RegExp(r"\bc'(?=\p{L})", unicode: true), 'ce ')
          .replaceAll(RegExp(r"\bj'(?=\p{L})", unicode: true), 'je ')
          // « c est », « n est »: an elision heard apart.
          .replaceAll(RegExp(r'\bc (?=[aeiouyh])'), 'ce ')
          .replaceAll(RegExp(r'\bn (?=[aeiouyh])'), 'ne ');
    }
    if (langCode == 'en' || langCode == null) {
      t = t
          .replaceAll(RegExp(r"\bwon'?t\b"), 'will not')
          .replaceAll(RegExp(r"\b(?:can'?t|cannot)\b"), 'can not')
          .replaceAll(RegExp(r"\bain'?t\b"), 'is not')
          .replaceAll(RegExp(r"n't\b"), ' not')
          .replaceAllMapped(
            RegExp(
              r'\b(do|does|did|is|are|was|were|could|would|should|have|has|'
              r'had|must|need)nt\b',
            ),
            (m) => '${m[1]} not',
          )
          // « you are welcome » is « you're welcome ».
          .replaceAllMapped(
            RegExp(r'\b(you|they)(re|ve|ll)\b'),
            (m) =>
                '${m[1]} ${const {'re': 'are', 've': 'have', 'll': 'will'}[m[2]]}',
          )
          .replaceAll(RegExp(r'\bim\b'), 'i am')
          .replaceAll(RegExp(r'\bive\b'), 'i have')
          .replaceAll(RegExp(r"'re\b"), ' are')
          .replaceAll(RegExp(r"\bi'm\b"), 'i am')
          .replaceAll(RegExp(r"'ll\b"), ' will')
          .replaceAll(RegExp(r"'ve\b"), ' have')
          // « 'd » is "would" or "had", « 's » "is" or "has": the
          // contraction stays a word of its own that matches either.
          .replaceAll(RegExp(r"'d\b"), ' ʼd')
          .replaceAllMapped(
            RegExp(
              r'\b(it|he|she|that|what|there|here|who|where|how|when|why|'
              r"everyone|everything|nobody|nothing|this)'s\b",
            ),
            (m) => '${m[1]} ʼs',
          );
    }
    final words = <String>[];
    // A hyphen stays inside its word: « dix-sept » is not « sept » with a
    // word in front.
    for (var w in t.split(RegExp(r"[^\p{L}\p{N}'-]+", unicode: true))) {
      w = w.replaceAll(RegExp(r"^['-]+|['-]+$"), '');
      if (langCode == 'fr' || langCode == null) {
        // An isolated elision can itself be a study entry ("l'").
        final bare = w.replaceFirst(RegExp(r"^(?:l|d|j|m|t|qu)'"), '');
        if (bare.isNotEmpty) w = bare;
      }
      if (w.isEmpty) continue;
      if (expected) {
        // Every part of an expected hyphenated word must be heard
        // (« excusez » is not « excusez-moi »).
        words.addAll(w.split('-').where((part) => part.isNotEmpty));
      } else {
        words.add(w);
      }
    }
    return words;
  }

  /// How well [heard] covers [expected], or null when it does not
  /// (Thomas, 7 December 2026: « accepter les approximations mais vérifier
  /// que dans l'ensemble ce soit proche, s'il manque un mot complet ça fait
  /// beaucoup »). Every expected word must be heard, in order, each close
  /// enough on its own ([threshold], phonetics and Korean particles
  /// included); up to three words on either side may be read as one
  /// (« aujourd hui », « 안녕히가세요 »). French « ne » may be left out. Extra
  /// words are fine, except a negation the answer does not have: « pas
  /// beau » is not « beau », « I did not not understand » is not « I did
  /// not understand ». A negative answer allows an added « non » / « no »
  /// and a repeated one (« No, no »), and a French « ne ». The score is the
  /// mean closeness of the expected words.
  static double? _coverage(
    List<String> expected,
    List<String> heard, {
    required String? langCode,
    required double threshold,
    required bool spoken,
    required bool french,
    bool checkNegations = true,
  }) {
    if (expected.isEmpty || heard.isEmpty) return null;
    // French « ne » (also read in a learner's own word) may be left out.
    final elides = langCode == 'fr' || langCode == null;
    final expectedNeg = _negationCounts(expected, langCode);
    final heardNeg = _negationCounts(heard, langCode);
    final negative = expectedNeg.any((c) => c > 0);
    int sum(List<int> counts, int from, int length) =>
        counts.sublist(from, from + length).fold(0, (a, b) => a + b);

    // An added « non » / « no » opens the answer (« Non, pas bon ») or
    // repeats it (« No, no »); anywhere else it negates (« I do not want no
    // tea »).
    final counts = expected.any(_isNumberWord);
    bool extraAllowed(int j) {
      final w = heard[j];
      // « dix sept » is not « sept »: a number word added to a number
      // makes another number.
      if (counts && _isNumberWord(w)) return false;
      if (!checkNegations || heardNeg[j] == 0) return true;
      if (!negative) return false;
      if (w == 'ne') return true;
      return _isInterjection(w, langCode) &&
          (j == 0 || (heard[j - 1] == w && (j == 1 || heard[j - 2] == w)));
    }

    bool pairAllowed(int i, int ge, int j, int gh) {
      if (!checkNegations) return true;
      final e = expected.sublist(i, i + ge);
      final h = heard.sublist(j, j + gh);
      // Korean words spaced differently (« 안 가요 », « 안가요 »): spacing
      // does not change a Korean meaning, while « not able » is not
      // « notable ».
      if (HangulDecomposer.containsHangul(e.join()) && e.join() == h.join()) {
        return true;
      }
      if (ge == 1 && gh == 1) {
        if (e.single == h.single) return true;
        if (_leadingKoreanNegations(e.single) !=
                _leadingKoreanNegations(h.single) ||
            _negativePrefix(h.single, e.single, langCode, threshold)) {
          return false;
        }
      }
      return sum(expectedNeg, i, ge) == sum(heardNeg, j, gh);
    }

    final n = expected.length;
    final m = heard.length;
    // best[i][j]: highest summed closeness with expected[0..i) and
    // heard[0..j) consumed; null when unreachable.
    final best = List.generate(n + 1, (_) => List<double?>.filled(m + 1, null));
    best[0][0] = 0;
    for (var i = 0; i <= n; i++) {
      for (var j = 0; j <= m; j++) {
        final here = best[i][j];
        if (here == null) continue;
        void reach(int i2, int j2, double s) {
          final old = best[i2][j2];
          if (old == null || s > old) best[i2][j2] = s;
        }

        if (j < m && extraAllowed(j)) reach(i, j + 1, here);
        if (i < n && elides && n > 1 && expected[i] == 'ne') {
          reach(i + 1, j, here + 1);
        }
        for (var ge = 1; ge <= 3 && i + ge <= n; ge++) {
          for (var gh = 1; gh <= 3 && j + gh <= m; gh++) {
            if (!pairAllowed(i, ge, j, gh)) continue;
            final heardText = heard.sublist(j, j + gh).join();
            final expectedText = expected.sublist(i, i + ge).join();
            final s = _wordScore(
              heardText,
              expectedText,
              spoken: spoken,
              french: french,
            );
            final bool close;
            if (gh == 1 && heardText.contains('-')) {
              // A hyphenated word heard is one word, matched only by the
              // expected words it spells (« dix-sept » is neither « dix »
              // nor « sept »).
              close = _sameWords(heardText, expectedText);
            } else if (ge == 1 && gh == 1) {
              // A Latin word of one or two letters (« to », « a ») heard
              // approximately (« too ») counts
              // when the whole answer stays close (the mean below): the
              // letter-pair similarity of two or three letters says little.
              close =
                  s >= threshold ||
                  (n > 1 &&
                      RegExp(r'^[a-z]{1,2}$').hasMatch(_bare(expectedText)) &&
                      s >= 0.5);
            } else {
              // Words said together or apart (« aujourd hui », « 안녕히가세요 »)
              // match only when they spell the same: any looser match
              // swallows a short word (« rien » for « de rien »,
              // « understands » for « I understand »).
              close = _sameWords(heardText, expectedText);
            }
            if (close) {
              // A short word let through counts as just close enough, so the
              // verdict does not hang on how « to » was spelled.
              final credit = ge == 1 && gh == 1
                  ? (s < threshold ? threshold : s)
                  : 1.0;
              reach(i + ge, j + gh, here + credit * ge);
            }
          }
        }
      }
    }
    final total = best[n][m];
    if (total == null || total / n < threshold) return null;
    return total / n;
  }

  /// How many 안/못 open a Korean word: dictation glues the negation to the
  /// verb (« 안가요 », « 안안가요 »). A word whose opening 안 belongs to it
  /// (안경, 안내) has the same count on both sides, so only a heard word with
  /// more or fewer than the expected one adds or drops a negation.
  static int _leadingKoreanNegations(String word) {
    if (_anWords.any(word.startsWith)) return 0;
    var count = 0;
    while (count < word.length - 1 &&
        (word[count] == '안' || word[count] == '못')) {
      count++;
    }
    return count;
  }

  /// Polite endings a Korean answer may take after its particles
  /// (« 사과예요 », « 물이요 », « 사과입니다 »).
  static const _politeEndings = [
    '이에요', '입니다', '예요', '에요', '이요', '이야', '요', '야', //
  ];

  /// Whether [tail] is only particles, then maybe a polite ending
  /// (« 를요 », « 에서요 », « 예요 »).
  static bool _particleTail(String tail) {
    if (tail.isEmpty) return true;
    if (_politeEndings.contains(tail)) return true;
    for (final p in _particles) {
      if (tail.startsWith(p) && _particleTail(tail.substring(p.length))) {
        return true;
      }
    }
    return false;
  }

  /// Number words that combine into another number (« dix sept »,
  /// « twenty one »), French and English.
  static const _numberWords = {
    'un', 'une', 'deux', 'trois', 'quatre', 'cinq', 'six', 'sept', 'huit', //
    'neuf', 'dix', 'onze', 'douze', 'treize', 'quatorze', 'quinze', 'seize',
    'vingt', 'vingts', 'trente', 'quarante', 'cinquante', 'soixante', 'cent',
    'cents', 'mille', 'one', 'two', 'three', 'four', 'five', 'seven',
    'eight', 'nine', 'ten', 'eleven', 'twelve', 'twenty', 'thirty', 'forty',
    'fifty', 'sixty', 'seventy', 'eighty', 'ninety', 'hundred', 'thousand',
  };

  static bool _isNumberWord(String w) => _numberWords.contains(w);

  /// Korean particles that dictation may glue to the end of a word.
  static const _particles = [
    '에서', '으로', '이랑', '한테', '에게', '까지', '부터', '처럼', '보다', //
    '이', '가', '을', '를', '은', '는', '에', '의', '도', '로', '와', '과',
    '랑', '께', '만', '요',
  ];

  /// The English words a spelled-out contraction may stand for.
  static const _contractions = {
    'ʼs': {'ʼs', 'is', 'has'},
    'ʼd': {'ʼd', 'would', 'had'},
  };

  /// A word without its apostrophes and hyphens, which are not sounds.
  static String _bare(String s) => s.replaceAll(RegExp("['-]"), '');

  /// Two joined groups spell the same words, a Korean particle aside.
  static bool _sameWords(String heard, String expected) {
    heard = _bare(heard);
    expected = _bare(expected);
    if (heard == expected) return true;
    return HangulDecomposer.containsHangul(heard) &&
        heard.startsWith(expected) &&
        _particleTail(heard.substring(expected.length));
  }

  /// Prefixes that turn a word into its opposite: « impossible » is not
  /// « possible », « impolie » not « poli », « unhappy » not « happy »,
  /// either way round.
  static const _privatives = <String, Set<String>>{
    'fr': {'in', 'im', 'il', 'ir', 'mal', 'de', 'des', 'me', 'mes', 'non', 'a'},
    'en': {'un', 'in', 'im', 'il', 'ir', 'dis', 'mis', 'non', 'a'},
    'es': {'in', 'im', 'des', 'dis', 'i', 'a'},
    'it': {'in', 'im', 'il', 'ir', 'dis', 's', 'a'},
    'de': {'un', 'miss'},
  };

  /// The similarity under which a word stripped of a reversing prefix is
  /// not the expected word any more, whatever the voice tolerance.
  static const _closeEnough = 0.7;

  /// Whether [heard] is [expected] with a reversing prefix added or
  /// dropped, endings aside (« impossibles » for « possible »).
  static bool _negativePrefix(
    String heard,
    String expected,
    String? lang,
    double threshold,
  ) {
    heard = _bare(heard);
    expected = _bare(expected);
    if (heard == expected) return false;
    final prefixes = <String>{
      for (final l
          in _privatives.containsKey(lang) ? [lang!] : _privatives.keys)
        ..._privatives[l]!,
    };
    bool adds(String long, String short) {
      for (final p in prefixes) {
        if (!long.startsWith(p) || short.startsWith(p)) continue;
        final rest = long.substring(p.length);
        if (rest.length < 3 || short.length < 3) continue;
        if (rest == short || rest.similarityTo(short) >= threshold) {
          return true;
        }
      }
      return false;
    }

    return adds(heard, expected) || adds(expected, heard);
  }

  /// One expected word against what was heard for it. Korean dictation
  /// appends particles (« 사과 » heard « 사과를 »): a known particle at the
  /// end of the heard word is dropped before scoring, any other syllable
  /// counts (« 사과나무 » is not « 사과 »).
  static double _wordScore(
    String heard,
    String expected, {
    required bool spoken,
    required bool french,
  }) {
    // A contraction matches the words it may stand for.
    final either = _contractions[heard] ?? _contractions[expected];
    if (either != null &&
        (either.contains(heard) || heard == expected) &&
        (either.contains(expected) || heard == expected)) {
      return 1;
    }
    // « sil » heard for « s'il »: an apostrophe is not a sound.
    heard = _bare(heard);
    expected = _bare(expected);
    // A Korean word with more than particles and a polite ending after it
    // is another word (« 사과나무 » is not « 사과 », « 책상 » not « 책 »).
    if (HangulDecomposer.containsHangul(heard) &&
        heard.length > expected.length &&
        heard.startsWith(expected) &&
        !_particleTail(heard.substring(expected.length))) {
      return 0;
    }
    // And a Korean word cut before a whole syllable that is not a particle
    // is another word (« 사과 » is not « 사과나무 »; « 고양 » for « 고양이 »
    // stays a near miss).
    if (HangulDecomposer.containsHangul(expected) &&
        expected.length > heard.length &&
        heard.isNotEmpty &&
        expected.startsWith(heard) &&
        !_particleTail(expected.substring(heard.length))) {
      return 0;
    }
    var score = _scoreAgainst(heard, expected, spoken: spoken, french: french);
    if (score < 1 && HangulDecomposer.containsHangul(heard)) {
      for (var k = 1; k < heard.length; k++) {
        if (!_particleTail(heard.substring(heard.length - k))) continue;
        final s = _scoreAgainst(
          heard.substring(0, heard.length - k),
          expected,
          spoken: spoken,
          french: french,
        );
        if (s > score) score = s;
      }
    }
    return score;
  }
}
