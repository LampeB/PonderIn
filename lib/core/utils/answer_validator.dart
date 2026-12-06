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
  /// "café (boisson)" failed dozens of times in one session).
  static String stripAnnotations(String s) => s
      .replaceAll(RegExp(r'\([^)]*\)'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static ValidationResult validate({
    required String userAnswer,
    required List<String> acceptedAnswers,
    String? langCode,
    bool isDrivingMode = false,
    bool preserveGrammar = false,
    bool typed = false,
    String? category,
  }) {
    if (preserveGrammar) {
      return _validateGrammar(
        userAnswer,
        acceptedAnswers,
        spoken: isDrivingMode,
      );
    }
    if (typed) {
      return _validateTyped(userAnswer, acceptedAnswers, langCode, category);
    }
    // Expand the accepted answers before scoring; matching ANY form counts:
    //  - annotation-stripped: "café (boisson)" → "café"
    //  - slash-alternatives:  "riz / repas"    → "riz", "repas"
    acceptedAnswers = <String>{
      ...acceptedAnswers,
      for (final a in acceptedAnswers) stripAnnotations(a),
      // Annotations go first: a "/" inside one (« I agree (contrast: I
      // disagree / I do not agree) ») is not a variant separator.
      for (final a in acceptedAnswers)
        ...stripAnnotations(a).split('/').map((p) => p.trim()),
    }.where((a) => a.trim().isNotEmpty).toList();
    sttLog(
      '[VAL] validate: transcript="$userAnswer"  accepted=$acceptedAnswers  isDrivingMode=$isDrivingMode',
    );

    if (userAnswer.trim().isEmpty) {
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
    final normalizedUser = _normalize(userAnswer, french: french);
    sttLog('[VAL] normalized: "$normalizedUser"  threshold=$threshold');

    // A negation reverses the meaning: "pas beau" spoken for « beau », or
    // 안 좋아요 for 좋아요, must not pass on similarity or on the per-word
    // pass, unless the expected answer is itself negative.
    acceptedAnswers = _matchableAnswers(
      userAnswer,
      acceptedAnswers,
      langCode: langCode,
    );
    if (acceptedAnswers.isEmpty) {
      sttLog('[VAL] → no accepted variant has as many negations → incorrect');
      return const ValidationResult(
        isCorrect: false,
        score: 0,
        type: ValidationResultType.incorrect,
      );
    }

    double bestScore = 0;
    String? bestMatch;

    for (final answer in acceptedAnswers) {
      final score = _scoreAgainst(
        normalizedUser,
        _normalize(answer, french: french),
        spoken: isDrivingMode,
        french: french,
      );
      sttLog('[VAL]   vs "$answer" → score=${score.toStringAsFixed(3)}');
      if (score > bestScore) {
        bestScore = score;
        bestMatch = answer;
      }
    }
    sttLog(
      '[VAL] After main loop: bestScore=${bestScore.toStringAsFixed(3)}  bestMatch="$bestMatch"',
    );

    if (bestScore < threshold && normalizedUser.contains(' ')) {
      for (final word in normalizedUser.split(RegExp(r'\s+'))) {
        if (word.isEmpty) continue;
        for (final answer in acceptedAnswers) {
          final score = _scoreAgainst(
            word,
            _normalize(answer, french: french),
            spoken: isDrivingMode,
            french: french,
          );
          if (score > bestScore) {
            bestScore = score;
            bestMatch = answer;
          }
        }
      }
    }

    // Korean STT commonly appends a grammatical particle to the spoken word
    // (e.g. user says "사과" → STT gives "사과를").  Two extra passes:
    //  1. Prefix check: if the expected answer (≥ 2 chars) is a prefix of
    //     the transcript, treat it as exact — the extra chars are a particle.
    //  2. Trailing-strip: try removing 1–2 trailing characters and re-score,
    //     which catches single-character particles that skew the similarity.
    if (bestScore < threshold &&
        HangulDecomposer.containsHangul(normalizedUser)) {
      sttLog('[VAL] Below threshold — running Korean particle-strip pass');
      outer:
      for (final answer in acceptedAnswers) {
        final normAnswer = _normalize(answer, french: french);
        if (normAnswer.length >= 2 && normalizedUser.startsWith(normAnswer)) {
          sttLog(
            '[VAL]   prefix match: "$normalizedUser" starts with "$normAnswer" → score=1.0',
          );
          bestScore = 1.0;
          bestMatch = answer;
          break outer;
        }
        for (
          int strip = 1;
          strip <= 2 && strip < normalizedUser.length;
          strip++
        ) {
          final stripped = normalizedUser.substring(
            0,
            normalizedUser.length - strip,
          );
          final score = _scoreAgainst(
            stripped,
            normAnswer,
            spoken: isDrivingMode,
            french: french,
          );
          sttLog(
            '[VAL]   strip=$strip → "$stripped" vs "$normAnswer" = ${score.toStringAsFixed(3)}',
          );
          if (score > bestScore) {
            bestScore = score;
            bestMatch = answer;
          }
        }
      }
      sttLog(
        '[VAL] After particle-strip pass: bestScore=${bestScore.toStringAsFixed(3)}  bestMatch="$bestMatch"',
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

  /// Typed vocabulary answers (V1-09). A typed answer is right only when it
  /// is the expected answer or a declared variant once the documented
  /// normalisations are applied ([typedText]): Unicode form, case, accents,
  /// ligatures and punctuation are ignored; apostrophes, hyphens and "=" count
  /// as separators, and a separator of the answer may be left out
  /// ("안녕히가세요", "peut etre", "aujourdhui") but never added
  /// ("잘 못했어요" is not "잘못했어요"). A noun may take a leading article
  /// ("le chat", "l'eau", "leau", "the cat"), and an English verb may add an
  /// infinitive marker the accepted form lacks ("to watch" for "watch"), never
  /// drop one ("buy" is not "to buy"). [category] is the
  /// concept's category ('nom', 'verbe'…); null (a learner's own word) allows
  /// articles but not the infinitive marker. No similarity, phonetics, word
  /// splitting or particle stripping: those accepted "pas beau" for "beau",
  /// "impossible" for "possible" and "사과나무" for "사과". Speech keeps its
  /// own tolerances.
  static ValidationResult _validateTyped(
    String userAnswer,
    List<String> acceptedAnswers,
    String? langCode,
    String? category,
  ) {
    final inputs = typedInputs(userAnswer, langCode, category);
    if (inputs.isNotEmpty) {
      for (final answer in acceptedAnswers) {
        for (final form in typedForms(answer, langCode, category)) {
          if (inputs.any((input) => _dropsOnlySeparators(input, form))) {
            return ValidationResult(
              isCorrect: true,
              score: 1,
              type: ValidationResultType.exact,
              matchedWord: answer,
            );
          }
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
  /// ligatures expanded, punctuation dropped, and every separator (space,
  /// apostrophe, hyphen, "=") turned into a single space.
  static String typedText(String text) => unorm
      .nfc(unorm.nfd(text).replaceAll(RegExp('[̀-ͯ]'), ''))
      .toLowerCase()
      .replaceAll('œ', 'oe')
      .replaceAll('æ', 'ae')
      .replaceAll(_typedSeparators, ' ')
      .replaceAll(_typedPunctuation, '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  /// [typedText] without its separators: two answers with the same key can
  /// be typed the same way. The content gate uses it to detect collisions.
  static String typedKey(String text) => typedText(text).replaceAll(' ', '');

  static final _typedSeparators = RegExp("[\\s'’‘ʼ`´=\\-‐‑–—]");
  static final _typedPunctuation = RegExp('[.,;:!?¿¡…"«»“”()\\[\\]]');

  /// True when [input] is [answer] with some of its separators left out.
  static bool _dropsOnlySeparators(String input, String answer) {
    var i = 0;
    var j = 0;
    while (i < answer.length && j < input.length) {
      if (answer[i] == input[j]) {
        i++;
        j++;
      } else if (answer[i] == ' ') {
        i++;
      } else {
        return false;
      }
    }
    return j == input.length && answer.substring(i).trim().isEmpty;
  }

  static bool _takesArticle(String? category) =>
      category == null || category == 'nom' || category == 'lieu';

  /// A typed "to" before an English verb is optional only when the accepted
  /// form lacks it ("to watch" for "to see / watch"); the "to" of an answer is
  /// never optional ("buy" is not "to buy": Thomas, 6 December 2026).
  static bool _addsTo(String? langCode, String? category, String typed) =>
      langCode == 'en' && category == 'verbe' && typed.startsWith('to ');

  /// The normalised forms a typed answer is compared in: as typed, without a
  /// leading article (nouns), and without a typed "to" (English verbs whose
  /// accepted form lacks it).
  static Set<String> typedInputs(
    String text,
    String? langCode,
    String? category,
  ) {
    final typed = typedText(text);
    return {
      typed,
      if (_takesArticle(category))
        for (final bare in _withoutArticle(text, langCode, glued: true))
          typedText(bare),
      if (_addsTo(langCode, category, typed)) typed.substring(3),
    }..remove('');
  }

  /// Every normalised form an accepted answer may be typed in: the whole
  /// string, its annotation-free form ("café (boisson)" → "café"), each side
  /// of a slash ("riz / repas"), both readings of an attached optional ending
  /// ("enchanté(e)" → "enchanté", "enchantée"), each without a leading
  /// article for nouns ("l'eau" → "eau"). The "to" of an English verb stays:
  /// "to buy" is never "buy".
  static Set<String> typedForms(
    String answer,
    String? langCode, [
    String? category,
  ]) {
    final forms = <String>{};
    final optional = RegExp(r'(\p{L})\((\p{L}+)\)', unicode: true);
    void add(String form) {
      for (final f in [
        form,
        stripAnnotations(form.replaceAllMapped(optional, (m) => m[1]!)),
        stripAnnotations(
          form.replaceAllMapped(optional, (m) => '${m[1]}${m[2]}'),
        ),
        stripAnnotations(form),
      ]) {
        final typed = typedText(f);
        if (typed.isEmpty) continue;
        forms.add(typed);
        if (_takesArticle(category)) {
          forms.addAll(_withoutArticle(f, langCode).map(typedText));
        }
      }
    }

    add(answer);
    if (answer.contains('/')) answer.split('/').forEach(add);
    return forms..remove('');
  }

  static const _articles = {
    'fr': [
      "de l'",
      'de l ',
      'de la ',
      "l'",
      'l ',
      'les ',
      'le ',
      'la ',
      'une ',
      'un ',
      'des ',
      'du ',
    ],
    'en': ['the ', 'an ', 'a '],
  };

  /// [text] without one leading article, read before accents are removed so
  /// "là-bas" keeps its "là". With [glued] (the learner's input), a French
  /// "l" glued to a word starting with a vowel or h ("leau") counts as an
  /// article whose apostrophe was forgotten.
  static Iterable<String> _withoutArticle(
    String text,
    String? langCode, {
    bool glued = false,
  }) sync* {
    final lower = unorm
        .nfc(text)
        .toLowerCase()
        .replaceAll(RegExp('[’‘ʼ`´]'), "'")
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    for (final article in _articles[langCode] ?? const <String>[]) {
      if (lower.startsWith(article) && lower.length > article.length) {
        yield lower.substring(article.length);
        return;
      }
    }
    if (glued &&
        langCode == 'fr' &&
        RegExp('^l[aeiouyhéèêàâîôû]').hasMatch(lower)) {
      yield lower.substring(1);
    }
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

  /// Negation words of the V1 languages, after [_normalize]: French (the
  /// elided « n' » is stripped, « ne » and « pas » remain), English and
  /// Korean (안/못 before the verb, 아니 as the word for no, 않 for the long
  /// form -지 않다), and the other studiable languages (es, it, de). Each
  /// language has its own list: « dont » is a French relative pronoun, not
  /// "don't" without its apostrophe.
  static const _negations = <String, Set<String>>{
    'fr': {'ne', 'pas', 'non', 'jamais', 'aucun', 'aucune', 'rien'},
    'en': {
      'not', 'no', 'never', 'nothing', 'nobody', 'none', 'neither', 'nor', //
      'cannot', 'dont', 'doesnt', 'didnt', 'isnt', 'arent', 'wasnt',
      'werent', 'cant', 'couldnt', 'wouldnt', 'shouldnt', 'havent', 'hasnt',
      'hadnt', 'aint', 'mustnt',
    },
    'ko': {'안', '못', '아니', '아니요', '아뇨'},
    'es': {
      'no', 'nunca', 'jamas', 'nada', 'nadie', 'ninguno', 'ninguna', //
      'ningun', 'ni', 'tampoco',
    },
    'it': {
      'no',
      'non',
      'mai',
      'niente',
      'nulla',
      'nessuno',
      'nessuna',
      'nessun',
      'neanche',
      'nemmeno',
      'neppure',
    },
    'de': {
      'nicht', 'kein', 'keine', 'keinen', 'keinem', 'keiner', 'keins', //
      'nie', 'niemals', 'nichts', 'niemand', 'nein',
    },
  };

  /// Words that say "no" on their own, per language: they negate only when
  /// nothing else does (« non pas du tout » holds one negation, « no
  /// grazie » one too). English and Spanish « no » is never one of them: it
  /// negates the noun or the verb (« I have no tea », « no nada »).
  static const _interjections = <String, Set<String>>{
    'fr': {'non'},
    'it': {'no'},
    'de': {'nein'},
    'ko': {'아니요', '아뇨'},
  };

  /// French words that negate only after « ne » (« ne … plus », « ne …
  /// personne »), never alone (« plus grand », « une personne »).
  static const _frenchAfterNe = {'plus', 'personne'};

  /// The words of [text] for negation counting: lower case, no accents,
  /// split on anything but letters, digits and apostrophes (« didn't…
  /// arrive », « not—really »). French elided « n' » is « ne ».
  static List<String> _negationWords(String text, String? langCode) {
    var t = text.toLowerCase().removeAccents().replaceAll('’', "'");
    if (langCode == 'fr' || langCode == null) {
      // « n'importe » is not a negation (« n'importe quel chat »).
      t = t.replaceAll(RegExp(r"\bn'(?!importe)"), 'ne ');
    }
    return t
        .split(RegExp(r"[^\p{L}\p{N}']+", unicode: true))
        .map((w) => w.replaceAll(RegExp(r"^'+|'+$"), ''))
        .where((w) => w.isNotEmpty)
        .toList();
  }

  static bool _isNegation(String word, String lang, bool afterNe) =>
      switch (lang) {
        'en' => word.endsWith("n't") || _negations['en']!.contains(word),
        // 않 only ever spells the long negation -지 않다, glued or not
        // (« 좋지않아요 » from dictation).
        'ko' => _negations['ko']!.contains(word) || word.contains('않'),
        'fr' =>
          _negations['fr']!.contains(word) ||
              (afterNe && _frenchAfterNe.contains(word)),
        _ => _negations[lang]!.contains(word),
      };

  /// How many negations [text] holds: « I didn't not understand » holds two,
  /// « ce n'est pas bon » one (« ne … pas » is one negation), « no grazie »
  /// one. A learner's own word, or a language without its own list, counts
  /// the negations of every known language.
  static int _negationCount(String text, String? langCode) {
    final words = _negationWords(text, langCode);
    final langs = _negations.containsKey(langCode)
        ? [langCode!]
        : _negations.keys.toList();
    final afterNe = words.contains('ne');
    final hits = [
      for (final w in words)
        if (langs.any((l) => _isNegation(w, l, afterNe))) w,
    ];
    if (hits.isEmpty) return 0;
    // « ne » pairs with the word that follows it; it counts alone only when
    // the speaker dropped that word.
    final strong = hits
        .where(
          (w) =>
              w != 'ne' &&
              !langs.any((l) => _interjections[l]?.contains(w) ?? false),
        )
        .length;
    return strong > 0 ? strong : 1;
  }

  /// Korean dictation glues 안/못 to the verb: « 안좋아요 » for 좋아요, or
  /// « 학교에 안가요 » for 학교에 가요, adds a negation that [answer] does not
  /// have. Only a prefix glued to a word of the answer counts, so « 안녕하세요 »
  /// stays a greeting.
  static bool _gluesKoreanNegation(String transcript, String answer) {
    final answerWords = _negationWords(answer, 'ko').toSet();
    return _negationWords(transcript, 'ko').any(
      (w) =>
          (w.startsWith('안') || w.startsWith('못')) &&
          w.length > 1 &&
          !answerWords.contains(w) &&
          answerWords.any(
            (aw) =>
                !aw.startsWith('안') &&
                !aw.startsWith('못') &&
                w.substring(1).startsWith(aw),
          ),
    );
  }

  /// The accepted answers a transcript may still match once negations are
  /// counted, in both directions. Each declared variant is judged on its own,
  /// without its annotation; the composite forms (« unacceptable / not OK »,
  /// « two (and not three) ») are dropped, their parts being in the list. A
  /// variant matches only with as many negations as the transcript: « pas
  /// mauvais » is not « mauvais » although « pas bon » is accepted, « I
  /// didn't not understand » is not « I didn't understand », and « lecker »
  /// is not « nicht lecker ».
  static List<String> _matchableAnswers(
    String userAnswer,
    List<String> acceptedAnswers, {
    required String? langCode,
  }) {
    final korean = langCode == 'ko' || langCode == null;
    final spoken = _negationCount(userAnswer, langCode);
    return [
      for (final a in acceptedAnswers)
        if (!a.contains('/') &&
            stripAnnotations(a) == a &&
            spoken + (korean && _gluesKoreanNegation(userAnswer, a) ? 1 : 0) ==
                _negationCount(a, langCode))
          a,
    ];
  }

  static String _normalize(String text, {required bool french}) {
    // French elisions collapse the article into the word — "l'eau", "d'eau",
    // "j'aime". STT (and users) answer with the article glued on, which
    // scored "l'eau" vs "eau" at 0.67 and failed the card over and over
    // (field log 2026-07-19: the water card was unanswerable). Stripping the
    // elided prefix makes the word-split pass see the bare word.
    // iOS dictation writes the typographic apostrophe: « don’t » must read
    // as "don't" in every language.
    final normalized = text.trim().toLowerCase().removeAccents().replaceAll(
      '’',
      "'",
    );
    if (!french) return normalized;
    final bare = normalized.replaceAll(
      RegExp(r"\b(?:l|d|j|m|n|s|t|c|qu)'"),
      '',
    );
    // An isolated elision can itself be a study entry. It carries its literal
    // identity; stripping it cannot make every other elision an exact answer.
    return bare.trim().isEmpty ? normalized : bare;
  }
}
