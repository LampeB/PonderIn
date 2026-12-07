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
    String out = s;
    String previous;
    do {
      previous = out;
      out = out.replaceAll(RegExp(r'\([^()]*\)'), ' ');
    } while (out != previous);
    return out.replaceAll(RegExp(r'\s+'), ' ').trim();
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
        _spokenWords(variant, langCode),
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
      final words = _spokenWords(variant, langCode);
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
      final score = failsOnNegation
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
  /// ligatures expanded, punctuation dropped, every apostrophe written ' and
  /// every hyphen written -, without spaces around them, and spaces
  /// collapsed.
  static String typedText(String text) => unorm
      .nfc(unorm.nfd(text).replaceAll(RegExp('[̀-ͯ]'), ''))
      .toLowerCase()
      .replaceAll('œ', 'oe')
      .replaceAll('æ', 'ae')
      .replaceAll(RegExp('[’‘ʼ`´]'), "'")
      .replaceAll(RegExp('[‐‑–—]'), '-')
      .replaceAll(_typedPunctuation, '')
      .replaceAllMapped(RegExp(r"\s*(['-])\s*"), (m) => m[1]!)
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  /// [typedText] without its spaces, apostrophes and hyphens: two answers
  /// with the same key are typed almost the same way. The content gate uses
  /// it to keep declared variants apart.
  static String typedKey(String text) =>
      typedText(text).replaceAll(RegExp("[ '-]"), '');

  static final _typedPunctuation = RegExp('[.,;:!?¿¡…"«»“”()\\[\\]]');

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
  /// (안/못 before the verb, split from it, 아니… for no and "is not", 않 for
  /// the long form -지 않다) and the other studiable languages (es, it, de).
  /// Each language has its own list: « dont » is a French relative pronoun.
  static const _negations = <String, Set<String>>{
    'fr': {'ne', 'pas', 'non', 'jamais', 'aucun', 'aucune', 'rien', 'nul'},
    'en': {
      'not', 'no', 'never', 'nothing', 'nobody', 'none', 'neither', 'nor', //
      'nowhere',
    },
    'ko': {'안', '못'},
    'es': {
      'no', 'nunca', 'jamas', 'nada', 'nadie', 'ninguno', 'ninguna', //
      'ningun', 'ni', 'tampoco',
    },
    'it': {
      'no', 'non', 'mai', 'niente', 'nulla', 'nessuno', 'nessuna', //
      'nessun', 'neanche', 'nemmeno', 'neppure',
    },
    'de': {
      'nicht', 'kein', 'keine', 'keinen', 'keinem', 'keiner', 'keins', //
      'nie', 'niemals', 'nichts', 'niemand', 'nein',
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
                word.startsWith('아니') ||
                word.startsWith('아닙') ||
                word.startsWith('아뇨') ||
                word.contains('않'),
          'fr' =>
            _negations['fr']!.contains(word) ||
                (afterNe && _frenchAfterNe.contains(word)),
          _ => _negations[lang]!.contains(word),
        },
      );

  static bool _isInterjection(String word, String? langCode) =>
      _languages(langCode).any((l) => _interjections[l]!.contains(word));

  /// The words a spoken answer is graded on: lower case, no accents, split
  /// on anything but letters, digits and apostrophes. French elisions are
  /// dropped (« l'eau » → « eau ») except « n' » and « c' », which read « ne »
  /// and « ce »;
  /// English contractions are spelled out (« don't » → « do not »); Korean
  /// 안/못 glued to the verb by dictation (« 안가요 ») is split from it, on
  /// both sides alike, except in 안녕….
  static List<String> _spokenWords(String text, String? langCode) {
    var t = text.trim().toLowerCase().removeAccents().replaceAll(
      RegExp('[’‘ʼ]'),
      "'",
    );
    if (langCode == 'fr' || langCode == null) {
      // « n'importe » is not a negation (« n'importe quel chat »).
      // « c' » reads « ce », so « c'est pas bon » holds every word of « ce
      // n'est pas bon » but its « ne ».
      t = t
          .replaceAll(RegExp(r"\bn'(?!importe)"), 'ne ')
          .replaceAll(RegExp(r"\bc'(?=\p{L})", unicode: true), 'ce ');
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
          );
    }
    final words = <String>[];
    for (var w in t.split(RegExp(r"[^\p{L}\p{N}']+", unicode: true))) {
      w = w.replaceAll(RegExp(r"^'+|'+$"), '');
      if (langCode == 'fr' || langCode == null) {
        // An isolated elision can itself be a study entry ("l'").
        final bare = w.replaceFirst(RegExp(r"^(?:l|d|j|m|s|t|qu)'"), '');
        if (bare.isNotEmpty) w = bare;
      }
      if (w.isEmpty) continue;
      // « 안안가요 »: each glued 안/못 is a word of its own.
      while (w.length > 1 &&
          (w.startsWith('안') || w.startsWith('못')) &&
          !w.startsWith('안녕')) {
        words.add(w.substring(0, 1));
        w = w.substring(1);
      }
      words.add(w);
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
    final expectedNe = expected.contains('ne');
    final heardNe = heard.contains('ne');
    bool negates(String w, bool afterNe) => _isNegation(w, langCode, afterNe);
    final negative = expected.any((w) => negates(w, expectedNe));

    bool extraAllowed(String w) {
      if (!checkNegations || !negates(w, heardNe)) return true;
      if (!negative) return false;
      return w == 'ne' || _isInterjection(w, langCode);
    }

    bool pairAllowed(List<String> e, List<String> h) {
      if (!checkNegations || e.join() == h.join()) return true;
      return e.where((w) => negates(w, expectedNe)).length ==
          h.where((w) => negates(w, heardNe)).length;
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

        if (j < m && extraAllowed(heard[j])) reach(i, j + 1, here);
        if (i < n && elides && expected[i] == 'ne') reach(i + 1, j, here + 1);
        for (var ge = 1; ge <= 3 && i + ge <= n; ge++) {
          for (var gh = 1; gh <= 3 && j + gh <= m; gh++) {
            final e = expected.sublist(i, i + ge);
            final h = heard.sublist(j, j + gh);
            if (!pairAllowed(e, h)) continue;
            final s = _wordScore(
              h.join(),
              e.join(),
              spoken: spoken,
              french: french,
            );
            if (s >= threshold) reach(i + ge, j + gh, here + s * ge);
          }
        }
      }
    }
    final total = best[n][m];
    return total == null ? null : total / n;
  }

  /// One expected word (or group) against what was heard for it. Korean
  /// dictation appends particles (« 사과 » heard « 사과를 »): an expected word
  /// of two syllables or more that starts the heard one counts as exact, and
  /// one or two trailing syllables may be dropped before scoring.
  static double _wordScore(
    String heard,
    String expected, {
    required bool spoken,
    required bool french,
  }) {
    var score = _scoreAgainst(heard, expected, spoken: spoken, french: french);
    if (score < 1 && HangulDecomposer.containsHangul(heard)) {
      if (expected.length >= 2 && heard.startsWith(expected)) return 1;
      for (var strip = 1; strip <= 2 && strip < heard.length; strip++) {
        final s = _scoreAgainst(
          heard.substring(0, heard.length - strip),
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
