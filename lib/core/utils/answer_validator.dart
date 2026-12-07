import 'package:flutter/foundation.dart' show visibleForTesting;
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
        scoreMiss: false,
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
    // How close a wrong spoken answer came, for the "not sure" prompt.
    // [firstCorrect] only needs the verdict, on every partial result.
    bool scoreMiss = true,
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

    if (!scoreMiss) {
      return const ValidationResult(
        isCorrect: false,
        score: 0,
        type: ValidationResultType.incorrect,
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
      'nulle', 'sans', 'ni', 'guere', 'nan',
    },
    'en': {
      'not', 'no', 'never', 'nothing', 'nobody', 'none', 'neither', 'nor', //
      'nowhere', 'without', 'hardly', 'barely', 'scarcely', 'seldom', 'non', //
      'nope', 'nah',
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
                word.startsWith('아닌') ||
                // « 커피 말고 물 »: "not coffee, water".
                word.startsWith('말고') ||
                // « 커피 빼고요 »: "without coffee".
                word.startsWith('빼고') ||
                // « 그만 공부해요 »: "stop studying".
                (word.startsWith('그만') && !word.startsWith('그만큼')) ||
                word.startsWith('아녜') ||
                word.startsWith('아냐') ||
                word.startsWith('아닙') ||
                word.startsWith('아뇨') ||
                word.contains('않') ||
                // 없다, "there is not": 맛없어요 is not 맛있어요.
                word.contains('없') ||
                // 잘못했어요 is not 잘했어요.
                word.contains('잘못') ||
                _gluedKoreanNegation(word) ||
                // -지 마세요 glued (« 가지마세요 »); spaced, it is read with
                // the word before it (_negationCounts).
                word.contains('지마') ||
                word.contains('지말'),
          'fr' =>
            _negations['fr']!.contains(word) ||
                (afterNe && _frenchAfterNe.contains(word)),
          // « nondairy »: « non » glued to an English word.
          'en' =>
            _negations['en']!.contains(word) ||
                (word.length > 6 &&
                    word.startsWith('non') &&
                    !word.startsWith('none')),
          _ => _negations[lang]!.contains(word),
        },
      );

  /// Words that open with 안 without negating: 안녕, 안경, 안내… and 안
  /// "inside" with its particles.
  static const _anWords = [
    '안녕', '안경', '안내', '안전', '안쪽', '안개', '안부', '안방', '안주', //
    '안심', '안정', '안과', '안테', '안색', '안락', '안건', '안타깝', '안타까', //
    '안았', '안는', '안고', '안에', '안의', '안은',
    '안을', '안이', '안으', '안약', '안면', '안팎',
  ];

  /// Forms of 안다 "to hug" that open with 안 (« 안아 주세요 »), not a
  /// negation, while « 안아파요 » is « 안 아파요 ».
  static const _hugWords = {'안아', '안아요', '안아줘', '안아줘요', '안아주세요'};

  /// Verbs glued to a 안 that look like an [_anWords] word: « 안내려요 » is
  /// « 안 내려요 » (not getting off), not 안내 (guide).
  static const _anNegatedVerbs = [
    '안내려', '안내리', '안내렸', '안고파', '안고프', '안고팠', '안주세', //
    '안주십', '안주셔',
  ];

  /// Whether the 안 opening [word] belongs to it (안경, 안내, 안아 주세요).
  static bool _anOwnWord(String word) {
    if (_hugWords.contains(word)) return true;
    if (!_anWords.any(word.startsWith) ||
        _anNegatedVerbs.any(word.startsWith)) {
      return false;
    }
    // 안주 (snack), 안내 (guide), 안고 (hugging) are also 안 + 주다, 내다,
    // 고프다: only the noun with its particles keeps its 안 (« 안주를 »,
    // « 안내해요 »), « 안주나요 » is « 안 주나요 ».
    for (final w in _anVerbLike) {
      if (word.startsWith(w)) {
        final tail = word.substring(w.length);
        return tail.isEmpty ||
            _particleTail(tail) ||
            (w == '안내' && (tail.startsWith('하') || tail.startsWith('해')));
      }
    }
    return true;
  }

  static const _anVerbLike = ['안주', '안내', '안고'];

  /// 안/못 glued to the verb by dictation (« 안먹어요 », « 못가요 »).
  static bool _gluedKoreanNegation(String word) =>
      word.length > 1 &&
      (word.startsWith('못') || (word.startsWith('안') && !_anOwnWord(word)));

  /// French words after which « plus » and « personne » do not negate
  /// (« une personne », « le plus »).
  static const _frenchDeterminers = {
    'un', 'une', 'le', 'la', 'les', 'des', 'de', 'du', 'cette', 'chaque', //
    'en', 'au', 'aux', 'quelque', 'toute', 'ma', 'ta', 'sa', 'mon', 'ton', //
    'son', 'notre', 'votre', 'leur', 'ces', 'ce', 'cet', 'par', 'toutes',
  };

  /// Korean "do not" after -지 (« 가지 마세요 », « 마십시오 », « 말아요 »).
  static const _koreanDont = ['마세', '마십시', '마요', '마라', '말'];

  /// Words after which a « plus » without « ne » denies (« j'aime plus le
  /// café », « plus du tout »).
  static const _afterNegativePlus = {
    'le', 'la', 'les', 'l', 'du', 'de', 'des', 'd', 'jamais', 'rien', //
    'personne', 'aucun', 'aucune', 'ca', 'cela', 'ici', 'la-bas', 'trop',
    'beaucoup', 'vraiment', 'tellement', 'maintenant', 'a', 'au', 'aux', //
    'chez', 'dans', 'avec', 'pour', 'depuis', 'parce', 'car', 'mais', //
    'quand', 'mon', 'ma', 'mes', 'ton', 'ta', 'tes', 'son', 'sa', 'ses',
    'notre', 'votre', 'nos', 'vos', 'leur', 'leurs',
  };

  /// Negations that deny a word, not the verb (« sans », « without »).
  static const _privativeWords = {
    'ne',
    'sans',
    'without',
    'sin',
    'senza',
    'ohne',
  };

  /// Words said before an answer that add nothing to it (« euh personne »).
  /// Hesitations however dictation spells them (« hm », « euhm », « mmm »).
  static final _fillerSound = RegExp(r'^(e+u+h*m*|h+e*u*m+|h*m+h*|b[ae]h+)$');

  /// Words that name the answer said after them (« on dit personne »).
  static const _sayWords = {'dit', 'dis', 'dirais', 'dirait'};

  /// Words after the card « personne » that keep it a person.
  static const _personAdjectives = {
    'agee', 'agees', 'age', 'ages', 'handicapee', 'handicape', 'morale', //
    'physique', 'humaine', 'aimable', 'gentille', 'importante', 'seule',
    'sympa', 'sympathique', 'gentil', 'belle', 'bien', 'formidable', //
    'genial', 'geniale', 'adorable', 'charmante', 'intelligente', 'drole',
    'agreable', 'interessante', 'normale', 'speciale', 'ideale', 'parfaite',
  };

  static const _fillers = {
    'euh', 'heu', 'hum', 'hmm', 'mmh', 'ben', 'bah', 'bon', 'alors', //
    'donc', 'oui', 'ouais', 'eh', 'ah', 'oh', 'ok', 'voila',
  };

  static const _timeNouns = {
    'matin', 'soir', 'jour', 'nuit', 'midi', 'fois', 'moment', 'semaine', //
    'annee', 'mois', 'temps', 'ici',
  };

  static const _partitives = {'de', 'du', 'des', 'd'};

  /// « plus de temps que toi », « plus grand qu'avant »: a « que » two to
  /// four words after « plus » compares, unless it opens a clause of its own (« parce
  /// que », « depuis que », « ce que »).
  static bool _comparativeNear(List<String> words, int k) {
    for (var q = k + 2; q < words.length && q <= k + 4; q++) {
      final w = words[q];
      if (w != 'que' && w != 'qu' && !w.startsWith("qu'")) continue;
      return !_clauseQue.contains(words[q - 1]);
    }
    return false;
  }

  static const _clauseQue = {
    'parce', 'depuis', 'maintenant', 'alors', 'pendant', 'tandis', 'ce', //
    'bien', 'sans', 'pour', 'avant', 'apres',
  };

  /// Words after which « plus » means "more" (« un peu plus de café »,
  /// « encore plus »).
  static const _beforeMorePlus = {
    'peu', 'encore', 'beaucoup', 'bien', 'tellement', 'toujours', 'de', //
    'et', 'ou', 'en', 'deux', 'fois',
  };

  /// Verbs after which a « plus » without « ne » denies what follows
  /// (« je peux plus venir », « il veut plus manger »).
  static const _modalsBeforePlus = {
    'peux', 'peut', 'peuvent', 'pouvons', 'pouvez', 'veux', 'veut', //
    'veulent', 'voulons', 'voulez', 'sais', 'sait', 'savent', 'dois', 'doit',
    'doivent', 'faut',
  };

  /// « avoir » and the nouns it denies with « plus » (« j'ai plus faim »);
  /// « j'ai plus de temps » reads as a denial too, « j'ai plus de temps
  /// qu'avant » compares.
  static const _avoirForms = {'ai', 'as', 'a', 'avons', 'avez', 'ont'};
  static const _avoirNouns = {
    'faim', 'soif', 'peur', 'envie', 'sommeil', 'froid', 'chaud', 'mal', //
    'besoin', 'raison', 'tort', 'honte',
  };

  /// Words after which a leading « personne » is a person (« personne
  /// âgée »), not « nobody ».
  static const _afterAPerson = {
    'agee', 'agees', 'age', 'ages', 'handicapee', 'handicape', 'qui', //
    'morale', 'physique', 'humaine', 'aimable', 'gentille', 'importante',
    'seule', 'tres', 'assez',
  };

  /// Words after which « personne » is a person (« une autre personne »).
  static const _beforeAPerson = {
    ..._frenchDeterminers,
    'autre', 'seule', 'meme', 'bonne', 'grande', 'petite', 'jeune', //
    'vieille', 'premiere', 'derniere', 'quelle', 'chere', 'unique', //
    'belle', 'gentille', 'vraie', 'chouette', 'drole', 'sacree',
  };

  /// How many negations each word of [words] holds (a hyphenated word may
  /// hold one per part: « non-remboursable »). « plus » negates after a
  /// « ne » or in a sentence, not after a determiner (« le plus »);
  /// « personne » negates
  /// after a « ne », or in a sentence unless a determiner or an adjective
  /// makes it a person (spoken French drops the « ne »: « j'ai vu
  /// personne »); alone, it is the word "person".
  static List<int> _negationCounts(List<String> words, String? langCode) {
    var afterNe = false;
    return [
      for (var k = 0; k < words.length; k++)
        () {
          final previous = k > 0 ? words[k - 1] : '';
          final next = k + 1 < words.length ? words[k + 1] : '';
          // -지 마세요, "don't": 가지 마세요 is not 가세요, while 물을 마십시오
          // ("drink") stays.
          if (previous.endsWith('지') &&
              (words[k] == '마' || _koreanDont.any(words[k].startsWith)) &&
              _languages(langCode).contains('ko')) {
            return 1;
          }
          final count = words[k]
              .split('-')
              .where(
                (part) =>
                    part.isNotEmpty &&
                    _isNegation(
                      part,
                      langCode,
                      part == 'personne'
                          // In a sentence, « personne » without a word that
                          // makes it a person denies (« j'ai vu personne
                          // hier », « Personne parle »); « une personne »,
                          // « personne âgée » are people.
                          ? !_beforeAPerson.contains(previous) &&
                                // « une (très) belle personne », not « le
                                // matin personne vient ».
                                !(k > 1 &&
                                    !_timeNouns.contains(previous) &&
                                    (_frenchDeterminers.contains(
                                          words[k - 2],
                                        ) ||
                                        (k > 2 &&
                                            _frenchDeterminers.contains(
                                              words[k - 3],
                                            )))) &&
                                (afterNe ||
                                    (words.length > 1 &&
                                        !(k == 0 &&
                                            _afterAPerson.contains(next))))
                          // Spoken French drops the « ne » of « ne … plus »
                          // too: at the end (« j'en veux plus ») or before
                          // what it denies (« j'aime plus le café »); before
                          // an adjective it compares (« plus grand »).
                          // « plus de temps que toi » compares.
                          : !_frenchDeterminers.contains(previous) &&
                                !_beforeMorePlus.contains(previous) &&
                                // « je peux plus croire que… » denies.
                                (_modalsBeforePlus.contains(previous) ||
                                    !_comparativeNear(words, k)) &&
                                (afterNe ||
                                    (words.length > 1 &&
                                        (next.isEmpty ||
                                            // « y a plus d'eau »
                                            (next.startsWith("d'") &&
                                                (_avoirForms.contains(
                                                      previous,
                                                    ) ||
                                                    _modalsBeforePlus.contains(
                                                      previous,
                                                    ))) ||
                                            (_afterNegativePlus.contains(
                                                  next,
                                                ) &&
                                                // « il y a plus de café »
                                                // denies, « je bois plus de
                                                // café » compares.
                                                (!_partitives.contains(next) ||
                                                    // « plus du tout »
                                                    (next == 'du' &&
                                                        k + 2 < words.length &&
                                                        words[k + 2] ==
                                                            'tout') ||
                                                    _avoirForms.contains(
                                                      previous,
                                                    ) ||
                                                    _modalsBeforePlus.contains(
                                                      previous,
                                                    ))) ||
                                            // « je peux plus venir »
                                            _modalsBeforePlus.contains(
                                              previous,
                                            ) ||
                                            // « j'ai plus faim »
                                            (_avoirForms.contains(previous) &&
                                                _avoirNouns.contains(next))))),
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
        .replaceAll(_dashes, '-')
        // A sign and a decimal mark are heard: « -1 » is not « 1 »,
        // « 1,5 » is not « 15 ».
        .replaceAllMapped(
          RegExp(r'(^|[^\p{L}\p{N}])-(?=\d)', unicode: true),
          (m) => '${m[1]}minus ',
        )
        // « 2,000 » (en, ko), « 2.000 » and « 2 000 » (fr, de, es, it): a
        // thousands separator, not a decimal mark.
        .replaceAllMapped(
          RegExp(
            langCode == 'en' || langCode == 'ko'
                ? r'(\d)[ ,](?=\d{3}(?!\d))'
                : r'(\d)[ .](?=\d{3}(?!\d))',
          ),
          (m) => m[1]!,
        )
        .replaceAllMapped(
          RegExp(r'(\d)[.,](?=\d)'),
          (m) => '${m[1]} decimalpoint ',
        );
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
          .replaceAll(RegExp(r'\bn (?!importe)(?=[aeiouyh])'), 'ne ');
    }
    if (langCode == 'en' || langCode == null) {
      t = t
          .replaceAll(RegExp(r"\bwon(?:'| )?t\b"), 'will not')
          .replaceAll(RegExp(r"\b(?:can(?:'| )?t|cannot)\b"), 'can not')
          .replaceAll(RegExp(r"\bain(?:'| )?t\b"), 'is not')
          .replaceAll(RegExp(r"n't\b"), ' not')
          // « isn t »: the apostrophe heard as a space.
          .replaceAllMapped(
            RegExp(
              r'\b(do|does|did|is|are|was|were|could|would|should|'
              r'have|has|had|must|need)n t\b',
            ),
            (m) => '${m[1]} not',
          )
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
          .replaceAll(RegExp(r"\blet'?s\b"), 'let us')
          // Dictation writes « your welcome » for « you're welcome ».
          .replaceAll(RegExp(r'\byour welcome\b'), 'you are welcome')
          .replaceAll(RegExp(r'\bim\b'), 'i am')
          .replaceAll(RegExp(r'\bive\b'), 'i have')
          .replaceAll(RegExp(r"'re\b"), ' are')
          .replaceAll(RegExp(r"\bi'm\b"), 'i am')
          .replaceAll(RegExp(r"'ll\b"), ' will')
          .replaceAll(RegExp(r"'ve\b"), ' have')
          // « 'd » is "would" or "had", « 's » "is" or "has": the
          // contraction stays a word of its own that matches either.
          .replaceAll(RegExp(r"'d\b"), ' ʼd')
          // Only after a pronoun or a question word: « my sister's car »
          // is a possessive, never « my sister is car ».
          .replaceAllMapped(
            RegExp(
              r'\b(it|he|she|that|this|what|who|where|when|why|how|there|'
              r'here|everyone|everybody|everything|someone|somebody|'
              r"something|nobody|nothing)'s\b",
            ),
            (m) => '${m[1]} ʼs',
          );
    }
    final words = <String>[];
    // A hyphen stays inside its word: « dix-sept » is not « sept » with a
    // word in front.
    for (var w in t.split(RegExp(r"[^\p{L}\p{N}'-]+", unicode: true))) {
      w = w.replaceAll(RegExp(r"^['-]+|['-]+$"), '');
      // The elided article goes on both sides: outside grammar cards a
      // spoken « eau » holds « l'eau » (an isolated « l' » stays). Other
      // elisions stay on their word: the heard one is dropped only in the
      // comparison, when the answer has none (« d'eau » for « eau »).
      if (langCode == 'fr' || langCode == null) {
        final bare = w.replaceFirst(RegExp(r"^l'"), '');
        if (bare.isNotEmpty) w = bare;
      }
      if (w.isEmpty) continue;
      if (expected) {
        // Every part of an expected hyphenated word must be heard
        // (« excusez » is not « excusez-moi »).
        words.addAll(w.split('-').where((part) => part.isNotEmpty));
      } else {
        words.addAll(_splitCounter(w));
      }
    }
    return words;
  }

  /// A Korean number glued to its counter is two words: « 7시예요 » is « 7 »
  /// and « 시예요 », « 일곱개 » is « 일곱 » and « 개 ».
  static List<String> _splitCounter(String w) {
    final figure = RegExp(
      r'^(\d+)(\p{Script=Hangul}.*)$',
      unicode: true,
    ).firstMatch(w);
    if (figure != null) return [figure[1]!, figure[2]!];
    for (final n in _numberSeries['ko-native']!) {
      if (w.length > n.length &&
          w.startsWith(n) &&
          _isCounter(w.substring(n.length), loose: true)) {
        return [n, w.substring(n.length)];
      }
    }
    return [w];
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
    final n = expected.length;
    final m = heard.length;
    // French « ne » (also read in a learner's own word) may be left out.
    final elides = langCode == 'fr' || langCode == null;
    final expectedNeg = _negationCounts(expected, langCode);
    final heardNeg = _negationCounts(heard, langCode);
    // The card « personne » is the word "person": « personne sympa » holds
    // it, unless a « ne » or a verb makes it "nobody" (« personne me
    // répond »).
    if (n == 1 && expected.single == 'personne' && !heard.contains('ne')) {
      for (var k = 0; k < m; k++) {
        if (heard[k] != 'personne') continue;
        // « euh personne », « personne personne » keep the word; a verb
        // before it (« y a personne », « j'ai vu personne hier ») or after
        // it (« personne me répond ») makes it "nobody".
        var p = k - 1;
        while (p >= 0 &&
            (_fillers.contains(heard[p]) ||
                _fillerSound.hasMatch(heard[p]) ||
                heard[p] == 'personne')) {
          p--;
        }
        // « ça se dit personne », « on dit personne » name the word.
        final named = p >= 0 && _sayWords.contains(heard[p]);
        // After it, only a word that makes it a person (« personne
        // sympa »): any verb makes it "nobody" (« personne travaille »).
        // Hesitations after it are skipped too (« personne euh », not
        // « personne euh vient »).
        var q = k + 1;
        while (q < m &&
            (_fillers.contains(heard[q]) || _fillerSound.hasMatch(heard[q]))) {
          q++;
        }
        if ((p < 0 || named) &&
            (q == m ||
                heard[q] == 'personne' ||
                _personAdjectives.contains(heard[q]))) {
          heardNeg[k] = 0;
        }
      }
    }
    final negative = expectedNeg.any((c) => c > 0);
    final verbNegative = [
      for (var k = 0; k < n; k++)
        if (!_privativeWords.contains(expected[k]) || expected[k] == 'ne')
          expectedNeg[k],
    ].any((c) => c > 0);
    // « ne » may be left out only when another word carries the negation
    // (« c'est pas bon »), never when it is the only one (« je ne peux »).
    var otherNegations = 0;
    for (var k = 0; k < n; k++) {
      // « sans » denies a word, not the verb: « je ne peux venir sans
      // toi » still needs its « ne ».
      if (!_privativeWords.contains(expected[k])) {
        otherNegations += expectedNeg[k];
      }
    }
    final droppableNe = n > 1 && otherNegations > 0;

    int sum(List<int> counts, int from, int length) =>
        counts.sublist(from, from + length).fold(0, (a, b) => a + b);

    // An added « non » / « no » opens the answer (« Non, pas bon ») or
    // repeats it (« No, no »); anywhere else it negates (« I do not want no
    // tea »).
    final counts = expected.any(_isNumberWord);
    // A number word joins the expected number only next to it: « dix sept »
    // for « sept », not « seven cats and twenty one dogs » for « seven ».
    final expectedValues = {
      for (final w in expected)
        if (_isNumberWord(w)) _numberValue([w]),
      // The whole number too: « 21.5 » is not « twenty-one ».
      ..._numberRuns(expected),
    };
    bool numberAt(int k) =>
        k >= 0 &&
        k < m &&
        _isNumberWord(heard[k]) &&
        expectedValues.contains(_numberValue([heard[k]]));
    bool joinsNumbers(int j) =>
        numberAt(j - 1) ||
        numberAt(j + 1) ||
        (j - 2 >= 0 &&
            _numberJoins.contains(heard[j - 1]) &&
            numberAt(j - 2)) ||
        (j + 2 < m && _numberJoins.contains(heard[j + 1]) && numberAt(j + 2));
    bool extraAllowed(int j) {
      final w = heard[j];
      // « dix sept » is not « sept »: a number word next to a number makes
      // another number; « sept chats et deux chiens » still holds « sept ».
      // « two cents » holds « two »: « cents » is a number in French only.
      if (counts &&
          _isNumberWord(w) &&
          _inLanguage(w, langCode) &&
          // « 네 네 » repeats the word; « one hundred and one » adds to it.
          !((j > 0 && heard[j - 1] == w) || (j + 1 < m && heard[j + 1] == w)) &&
          // « 네, 한 번이요 »: a Korean number with its counter is a count
          // of its own, not a part of « 네 ».
          !(expected.any(_ambiguousNumbers.contains) &&
              j + 1 < m &&
              _isCounter(heard[j + 1], loose: true)) &&
          joinsNumbers(j)) {
        return false;
      }
      // « 7,5 », « sept virgule cinq », « sept et demi » are not « sept »;
      // « un café à 2,50 » still holds « café ».
      if (counts &&
          (_decimalWords.contains(w) || _fractionBars.contains(w)) &&
          !expected.contains(w) &&
          // « one point » is still « one »: a point needs a number after it.
          (!_decimalSeparators.contains(w) ||
              (j + 1 < m && _isNumberWord(heard[j + 1]))) &&
          (numberAt(j - 1) ||
              (j > 1 &&
                  _numberJoins.contains(heard[j - 1]) &&
                  numberAt(j - 2)) ||
              // « seven and a half », « deux heures et demie »
              (j > 2 &&
                  _fractionArticles.contains(heard[j - 1]) &&
                  _numberJoins.contains(heard[j - 2]) &&
                  numberAt(j - 3)) ||
              (j > 2 &&
                  _numberJoins.contains(heard[j - 1]) &&
                  numberAt(j - 3)) ||
              (j > 3 &&
                  _fractionArticles.contains(heard[j - 1]) &&
                  _numberJoins.contains(heard[j - 2]) &&
                  numberAt(j - 4)))) {
        return false;
      }
      // « three out of four » is neither number.
      if (counts &&
          w == 'out' &&
          j + 2 < m &&
          heard[j + 1] == 'of' &&
          _isNumberWord(heard[j + 2]) &&
          numberAt(j - 1)) {
        return false;
      }
      // « 다섯 번째 » is the fifth, not « 다섯 ».
      if (counts && w.endsWith('째') && numberAt(j - 1)) return false;
      // « moins sept » is not « sept ».
      if (counts &&
          _minusWords.contains(w) &&
          !expected.contains(w) &&
          j + 1 < m &&
          _isNumberWord(heard[j + 1])) {
        return false;
      }
      if (!checkNegations || heardNeg[j] == 0) return true;
      if (!negative) return false;
      // « je ne peux venir sans toi » is not « je peux venir sans toi »:
      // « sans » denies a word, not the verb.
      if (w == 'ne') return verbNegative;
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
        // Two different numbers never match (« seventy » is not « seven »,
        // « 13 » is not « trois »); « une » is « un », « 7 » is « sept ».
        if (e.single != h.single &&
            ((_isNumberWord(e.single) &&
                    _isNumberWord(h.single) &&
                    _numberValue(e) != _numberValue(h)) ||
                _gluedNumber(h.single, e.single) ||
                _gluedNumber(e.single, h.single))) {
          return false;
        }
        if ((_leadingKoreanNegations(e.single) !=
                    _leadingKoreanNegations(h.single) &&
                !(_koreanNegationWords.contains(e.single) &&
                    _leadingKoreanNegations(h.single) == 1 &&
                    h.single.startsWith(e.single))) ||
            _negativePrefix(h.single, e.single, langCode, threshold)) {
          return false;
        }
      }
      return sum(expectedNeg, i, ge) == sum(heardNeg, j, gh);
    }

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
        if (i < n && elides && droppableNe && expected[i] == 'ne') {
          reach(i + 1, j, here + 1);
        }
        // A number may take more words (« deux cent vingt et un »).
        final maxGe = i < n && _isNumberWord(expected[i]) ? 6 : 4;
        for (var ge = 1; ge <= maxGe && i + ge <= n; ge++) {
          final maxGh = _isNumberWord(heard[j < m ? j : 0]) ? 6 : 3;
          for (var gh = 1; gh <= maxGh && j + gh <= m; gh++) {
            if (!pairAllowed(i, ge, j, gh)) continue;
            final expectedText = expected.sublist(i, i + ge).join();
            var heardText = heard.sublist(j, j + gh).join();
            // An elision the answer does not have is dropped (« d'eau » for
            // « eau »); one it has must be heard (« d'accord »).
            if (gh == 1 && !_elision.hasMatch(expectedText)) {
              // « d'ici » holds « de » of « à partir de »: the elided word
              // is heard, then the next one.
              final elided = _heardElision.firstMatch(heardText)?[0];
              if (ge == 1 &&
                  elided != null &&
                  _elidedWords[expectedText] == elided) {
                reach(i + 1, j, here + 1);
              }
              heardText = heardText.replaceFirst(_heardElision, '');
            }
            final s = _wordScore(
              heardText,
              expectedText,
              spoken: spoken,
              french: french,
            );
            final bool close;
            final heardValue = _numberValue(heard.sublist(j, j + gh));
            final expectedValue = _numberValue(expected.sublist(i, i + ge));
            if (heardValue != null && expectedValue != null) {
              // Numbers match by value, however they are written: « 17 »,
              // « dix-sept » and « dix sept » are one number. Words count
              // only in the same language and series: « seven » is not
              // « sept », « 칠 » is not « 일곱 ».
              final counterForm =
                  heardText != expectedText &&
                  _counterForms[heardText] == expectedText;
              if (heardValue == expectedValue &&
                  _sameNumberSeries(
                    heard.sublist(j, j + gh),
                    expected.sublist(i, i + ge),
                  ) &&
                  // « 네 개 » is « 넷 », « 네, 알겠습니다 » is not.
                  (!counterForm ||
                      (j + gh < m && _isCounter(heard[j + gh], loose: true))) &&
                  // « 네 개 » is four things, not the card « 네 » (yes).
                  !(_ambiguousNumbers.contains(expectedText) &&
                      j + gh < m &&
                      _isCounter(heard[j + gh]) &&
                      !(i + ge < n && _isCounter(expected[i + ge]))) &&
                  // « 1.5 » does not hold « five ».
                  (j == 0 ||
                      !_decimalWords.contains(heard[j - 1]) ||
                      expected.contains(heard[j - 1])) &&
                  // « trois sur quatre » does not hold « quatre ».
                  !(j > 1 &&
                      _fractionBars.contains(heard[j - 1]) &&
                      _isNumberWord(heard[j - 2])) &&
                  !(j > 2 &&
                      heard[j - 1] == 'of' &&
                      heard[j - 2] == 'out' &&
                      _isNumberWord(heard[j - 3])) &&
                  // « 일곱 번째 », « 네 번째요 »: an ordinal.
                  !(j + gh < m && heard[j + gh].contains('째')) &&
                  // « 두 시간 반 » is two and a half hours, not « 둘 ».
                  !(j + gh + 1 < m &&
                      _isCounter(heard[j + gh], loose: true) &&
                      (heard[j + gh + 1] == '반' ||
                          (heard[j + gh + 1].startsWith('반') &&
                              _particleTail(
                                heard[j + gh + 1].substring(1),
                              ))))) {
                reach(i + ge, j + gh, here + ge);
              }
              continue;
            } else if (gh == 1 && heardText.contains('-')) {
              // A hyphenated word heard is one word, matched only by as many
              // expected words as it has parts, each close enough
              // (« excusez-mois » for « excusez-moi »); « dix-sept » is
              // neither « dix » nor « sept ».
              final parts = heardText.split('-');
              close =
                  _sameWords(heardText, expectedText) ||
                  (parts.length == ge &&
                      [
                        for (var k = 0; k < ge; k++)
                          // « twenty-seventh » is not « twenty-seven ».
                          !(parts[k] != expected[i + k] &&
                                  _isNumberWord(expected[i + k]) &&
                                  _ordinal.hasMatch(parts[k])) &&
                              !_negativePrefix(
                                parts[k],
                                expected[i + k],
                                langCode,
                                threshold,
                              ) &&
                              _wordScore(
                                    parts[k],
                                    expected[i + k],
                                    spoken: spoken,
                                    french: french,
                                  ) >=
                                  threshold,
                      ].every((ok) => ok));
            } else if (ge == 1 && gh == 1) {
              // A short word heard as its homophone (« too » or « two » for
              // « to ») counts: letter pairs say little about two letters.
              // A Latin word of one or two letters is heard exactly or as a
              // homophone: « top » is not « to » at any tolerance.
              final elision = _elision.firstMatch(expectedText)?[1];
              close =
                  // « eighth » is not « eight », « quart » not « quatre ».
                  heardText != expectedText &&
                      _isNumberWord(expectedText) &&
                      (_decimalWords.contains(heardText) ||
                          _ordinal.hasMatch(heardText))
                  ? false
                  : elision != null && !_bare(heardText).startsWith(elision)
                  // « accord » is not « d'accord », « aime » not « t'aime ».
                  ? false
                  // « 학교에 안가요 » holds the card « 안 »: dictation glues
                  // the negation to its verb.
                  : _koreanNegationWords.contains(expectedText)
                  ? heardText == expectedText ||
                        _leadingKoreanNegations(heardText) > 0
                  : _shortLatin.hasMatch(expectedText)
                  ? heardText == expectedText ||
                        (_contractions[heardText]?.contains(expectedText) ??
                            false) ||
                        (n > 1 &&
                            (_homophones[expectedText]?.contains(heardText) ??
                                false))
                  // « zweihundert » is not « dreihundert »: a compound
                  // number without a value matches only itself.
                  : (_compoundNumber(heardText, langCode) ||
                            _compoundNumber(expectedText, langCode)) &&
                        (_compoundNumber(heardText, langCode) ||
                            _isNumberWord(heardText)) &&
                        (_compoundNumber(expectedText, langCode) ||
                            _isNumberWord(expectedText))
                  ? _bare(heardText) == _bare(expectedText)
                  : s >= threshold;
            } else {
              // Words said together or apart (« aujourd hui », « 안녕히가세요 »)
              // match only when they spell the same: any looser match
              // swallows a short word (« rien » for « de rien »,
              // « understands » for « I understand »).
              close =
                  _sameWords(heardText, expectedText) ||
                  // « 공부 해요 », « 공부를 해요 », « 배가 고파요 »
                  (ge == 1 &&
                      (_koreanVerbForm(heardText, expectedText) ||
                          (gh == 2 &&
                              _koreanVerbForm(
                                '${heard[j].replaceFirst(_caseParticle, '')}'
                                '${heard[j + 1]}',
                                expectedText,
                              )) ||
                          // « 배가 너무 고파요 », « 공부를 열심히 해요 »: a word
                          // between them (a negation is counted apart).
                          // « 공부를 잘해요 »: an adverb glued to the verb.
                          (gh == 2 &&
                              _gluedAdverbs.any(
                                (a) =>
                                    heard[j + 1].length > a.length &&
                                    heard[j + 1].startsWith(a) &&
                                    _koreanVerbForm(
                                      '${heard[j].replaceFirst(_caseParticle, '')}'
                                      '${heard[j + 1].substring(a.length)}',
                                      expectedText,
                                    ),
                              )) ||
                          (gh == 3 &&
                              HangulDecomposer.containsHangul(heard[j + 1]) &&
                              // « 공부를 그만 해요 » stops studying.
                              heard[j + 1] != '그만' &&
                              _koreanVerbForm(
                                '${heard[j].replaceFirst(_caseParticle, '')}'
                                '${heard[j + 2]}',
                                expectedText,
                              ))));
            }
            if (close) {
              // A homophone counts as just close enough, so the verdict does
              // not hang on how « to » was spelled.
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
    if (_anOwnWord(word)) return 0;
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
    '이세요', '이십니다', '세요', '십니다',
  ];

  /// Whether [tail] is only particles, then maybe a polite ending
  /// (« 를요 », « 에서요 », « 예요 »).
  static bool _particleTail(String tail) {
    // ok[k]: tail[0..k) is a run of particles. Linear in the tail, whatever
    // repeats it holds.
    final ok = List<bool>.filled(tail.length + 1, false)..[0] = true;
    for (var k = 0; k < tail.length; k++) {
      if (!ok[k]) continue;
      for (final e in _politeEndings) {
        if (k + e.length == tail.length && tail.startsWith(e, k)) return true;
      }
      for (final p in _particles) {
        if (tail.startsWith(p, k)) ok[k + p.length] = true;
      }
    }
    return ok[tail.length];
  }

  /// For each position of [word], whether what follows it is a run of
  /// particles (and a polite ending): one backward pass.
  static List<bool> _particleTailsFrom(String word) {
    final n = word.length;
    final ok = List<bool>.filled(n + 1, false)..[n] = true;
    for (var k = n - 1; k >= 0; k--) {
      for (final e in _politeEndings) {
        if (k + e.length == n && word.startsWith(e, k)) ok[k] = true;
      }
      if (ok[k]) continue;
      for (final p in _particles) {
        if (k + p.length <= n && word.startsWith(p, k) && ok[k + p.length]) {
          ok[k] = true;
          break;
        }
      }
    }
    return ok;
  }

  /// Number words that combine into another number (« dix sept »,
  /// « twenty one », « 열 일곱 »), in every studiable language, after
  /// [_spokenWords] (no accents).
  static final Set<String> _numberWords = {
    for (final words in _numberSeries.values) ...words,
  }.difference(_numberJoins);

  /// Number words without a value: must stay empty.
  @visibleForTesting
  static Iterable<String> get numberWordsWithoutValue =>
      _numberWords.where((w) => !_numberValues.containsKey(w));

  /// Whether [w] is a number word or figure, or a hyphenated word made of
  /// them (« quatre-vingt »).
  static bool _isNumberWord(String w) =>
      _numberWords.contains(w) ||
      _figures.hasMatch(w) ||
      _germanNumber(w) != null ||
      (w.contains('-') && w.split('-').every(_numberWords.contains));

  static final _figures = RegExp(r'^\d+$');

  /// A German number glued with « und » (« einundzwanzig » 21), or null.
  static int? _germanNumber(String w) {
    final k = w.indexOf('und');
    if (k <= 0) return null;
    final units = _numberValues[w.substring(0, k)];
    final tens = _numberValues[w.substring(k + 3)];
    if (units == null || tens == null || units > 9 || tens % 10 != 0) {
      return null;
    }
    return units + tens;
  }

  /// The value of each simple number word, all languages together.
  static const _numberValues = <String, int>{
    'zero': 0, 'un': 1, 'une': 1, 'deux': 2, 'trois': 3, 'quatre': 4, //
    'cinq': 5, 'six': 6, 'sept': 7, 'huit': 8, 'neuf': 9, 'dix': 10,
    'onze': 11, 'douze': 12, 'treize': 13, 'quatorze': 14, 'quinze': 15,
    'seize': 16, 'vingt': 20, 'vingts': 20, 'trente': 30, 'quarante': 40,
    'cinquante': 50, 'soixante': 60, 'cent': 100, 'cents': 100,
    'mille': 1000, 'million': 1000000, 'millions': 1000000,
    'milliard': 1000000000, 'milliards': 1000000000, 'billion': 1000000000,
    'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, 'seven': 7,
    'eight': 8, 'nine': 9, 'ten': 10, 'eleven': 11, 'twelve': 12,
    'thirteen': 13, 'fourteen': 14, 'fifteen': 15, 'sixteen': 16,
    'seventeen': 17, 'eighteen': 18, 'nineteen': 19, 'twenty': 20,
    'thirty': 30, 'forty': 40, 'fifty': 50, 'sixty': 60, 'seventy': 70,
    'eighty': 80, 'ninety': 90, 'hundred': 100, 'thousand': 1000,
    'cero': 0, 'uno': 1, 'una': 1, 'dos': 2, 'tres': 3, 'cuatro': 4,
    'cinco': 5, 'seis': 6, 'siete': 7, 'ocho': 8, 'nueve': 9, 'diez': 10,
    'once': 11, 'doce': 12, 'trece': 13, 'catorce': 14, 'quince': 15,
    'veinte': 20, 'treinta': 30, 'cuarenta': 40, 'cincuenta': 50,
    'sesenta': 60, 'setenta': 70, 'ochenta': 80, 'noventa': 90, 'cien': 100,
    'ciento': 100, 'mil': 1000, 'millon': 1000000, 'millones': 1000000,
    'dieciseis': 16, 'diecisiete': 17, 'dieciocho': 18, 'diecinueve': 19,
    'due': 2, 'tre': 3, 'quattro': 4, 'cinque': 5, 'sei': 6, 'sette': 7,
    'otto': 8, 'nove': 9, 'dieci': 10, 'undici': 11, 'dodici': 12,
    'venti': 20, 'trenta': 30, 'quaranta': 40, 'cinquanta': 50,
    'sessanta': 60, 'settanta': 70, 'ottanta': 80, 'novanta': 90,
    'cento': 100, 'milione': 1000000, 'milioni': 1000000, 'tredici': 13,
    'quattordici': 14, 'quindici': 15, 'sedici': 16, 'diciassette': 17,
    'diciotto': 18, 'diciannove': 19,
    'null': 0, 'eins': 1, 'ein': 1, 'zwei': 2, 'drei': 3, 'vier': 4,
    'funf': 5, 'sechs': 6, 'sieben': 7, 'acht': 8, 'neun': 9, 'zehn': 10,
    'elf': 11, 'zwolf': 12, 'dreizehn': 13, 'vierzehn': 14, 'funfzehn': 15,
    'sechzehn': 16, 'siebzehn': 17, 'achtzehn': 18, 'neunzehn': 19,
    'zwanzig': 20, 'dreissig': 30, 'dreißig': 30, 'vierzig': 40,
    'funfzig': 50, 'sechzig': 60, 'siebzig': 70, 'achtzig': 80,
    'neunzig': 90, 'hundert': 100, 'tausend': 1000, 'millionen': 1000000,
    '하나': 1, '둘': 2, '셋': 3, '넷': 4, '다섯': 5, '여섯': 6, '일곱': 7,
    '여덟': 8, '아홉': 9, '열': 10, '스물': 20, '서른': 30, '마흔': 40,
    '쉰': 50, '예순': 60, '일흔': 70, '여든': 80, '아흔': 90, '한': 1, '두': 2, '세': 3,
    '네': 4, '일': 1, '이': 2, '삼': 3, '사': 4, '오': 5, '육': 6, '칠': 7,
    '팔': 8, '구': 9, '십': 10, '백': 100, '천': 1000, '만': 10000,
    '억': 100000000, '영': 0, '공': 0,
  };

  /// The value of number words said in a row (« dix sept » 17, « quatre
  /// vingt dix » 90, « twenty one » 21) or of a figure (« 17 »), or null.
  static int? _numberValue(List<String> words) {
    final all = [
      for (final w in words) ...w.split('-'),
    ].where((w) => w.isNotEmpty).toList();
    // A join stands between two number words: « one and » is not « one »,
    // « one a half » is not « one and a half ».
    for (var k = 0; k < all.length; k++) {
      if (_numberJoins.contains(all[k]) &&
          (k == 0 ||
              k == all.length - 1 ||
              _numberJoins.contains(all[k - 1]) ||
              _numberJoins.contains(all[k + 1]))) {
        return null;
      }
    }
    final parts = all.where((w) => !_numberJoins.contains(w)).toList();
    if (parts.isEmpty) return null;
    if (parts.length == 1 && _figures.hasMatch(parts.single)) {
      return int.tryParse(parts.single);
    }
    var total = 0;
    var current = 0;
    final french = _numberSeries['fr']!;
    var previous = '';
    for (final w in parts) {
      final frenchPair = french.contains(w) && french.contains(previous);
      previous = w;
      final v = _numberValues[w] ?? _germanNumber(w);
      if (v == null) return null;
      if (v >= 1000) {
        total += (current == 0 ? 1 : current) * v;
        current = 0;
      } else if (v == 100) {
        current = (current == 0 ? 1 : current) * 100;
      } else if (v == 20 && current % 100 == 4 && frenchPair) {
        current += 76; // quatre-vingt(s)
      } else {
        // Only a well-formed number adds up: a unit after a ten
        // (« vingt et un », « dix sept », « 열 일곱 »), a ten or a teen after
        // « soixante » / « quatre-vingt ». « un deux », « un un » or
        // « sept dix » are two numbers, not « trois », « deux », « dix-sept ».
        final last = current % 100;
        final ok =
            last == 0 ||
            (last % 10 == 0 && v < 10) ||
            // French only: « four twenty » is not « eighty ».
            ((last == 60 || last == 80) && v < 20 && frenchPair);
        if (!ok) return null;
        current += v;
      }
    }
    return total + current;
  }

  /// Number words by language and series: a figure belongs to all of them.
  static const _numberSeries = <String, Set<String>>{
    'fr': {
      'zero', 'un', 'une', 'deux', 'trois', 'quatre', 'cinq', 'six', 'sept', //
      'huit', 'neuf', 'dix', 'onze', 'douze', 'treize', 'quatorze', 'quinze',
      'seize', 'vingt', 'vingts', 'trente', 'quarante', 'cinquante',
      'soixante', 'cent', 'cents', 'mille', 'million', 'millions',
      'milliard', 'milliards', 'et',
    },
    'en': {
      'zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', //
      'eight', 'nine', 'ten', 'eleven', 'twelve', 'thirteen', 'fourteen',
      'fifteen', 'sixteen', 'seventeen', 'eighteen', 'nineteen', 'twenty',
      'thirty', 'forty', 'fifty', 'sixty', 'seventy', 'eighty', 'ninety',
      'hundred', 'thousand', 'million', 'billion', 'and',
    },
    'es': {
      'cero', 'uno', 'una', 'dos', 'tres', 'cuatro', 'cinco', 'seis', //
      'siete', 'ocho', 'nueve', 'diez', 'once', 'doce', 'trece', 'catorce',
      'quince', 'veinte', 'treinta', 'cuarenta', 'cincuenta', 'sesenta',
      'setenta', 'ochenta', 'noventa', 'cien', 'ciento', 'mil', 'millon',
      'millones', 'dieciseis', 'diecisiete', 'dieciocho', 'diecinueve', 'y',
    },
    'it': {
      'zero', 'uno', 'una', 'due', 'tre', 'quattro', 'cinque', 'sei', //
      'sette', 'otto', 'nove', 'dieci', 'undici', 'dodici', 'venti',
      'trenta', 'quaranta', 'cinquanta', 'sessanta', 'settanta', 'ottanta',
      'novanta', 'cento', 'mille', 'milione', 'milioni', 'tredici',
      'quattordici', 'quindici', 'sedici', 'diciassette', 'diciotto',
      'diciannove', 'e',
    },
    'de': {
      'null', 'eins', 'ein', 'zwei', 'drei', 'vier', 'funf', 'sechs', //
      'sieben', 'acht', 'neun', 'zehn', 'elf', 'zwolf', 'dreizehn',
      'vierzehn', 'funfzehn', 'sechzehn', 'siebzehn', 'achtzehn', 'neunzehn',
      'zwanzig', 'dreissig', 'dreißig', 'vierzig', 'funfzig', 'sechzig',
      'siebzig', 'achtzig', 'neunzig', 'hundert', 'tausend', 'million',
      'millionen', 'und',
    },
    // Native Korean numbers (하나, 일곱) are not Sino-Korean ones (일, 칠):
    // telling them apart is what a card teaches.
    'ko-native': {
      '하나', '둘', '셋', '넷', '다섯', '여섯', '일곱', '여덟', '아홉', '열', //
      '스물', '서른', '마흔', '쉰', '예순', '일흔', '여든', '아흔', '한', '두',
      '세', '네', '백', '천', '만', '억',
    },
    'ko-sino': {
      '일', '이', '삼', '사', '오', '육', '칠', '팔', '구', '십', '백', '천', //
      '만', '억', '영', '공',
    },
  };

  /// The series every word of [words] belongs to; a figure fits any.
  static Set<String> _seriesOf(List<String> words) {
    var series = _numberSeries.keys.toSet();
    for (final w in words) {
      for (final part in w.split('-')) {
        if (part.isEmpty || _figures.hasMatch(part)) continue;
        final glued = _germanNumber(part) != null;
        series = series
            .where((s) => glued ? s == 'de' : _numberSeries[s]!.contains(part))
            .toSet();
      }
    }
    return series;
  }

  /// Whether two numbers of equal value are said in one language and
  /// series (or one is in figures): « 7 » is « sept » and « 일곱 », but
  /// « seven » is not « sept » and « 칠 » is not « 일곱 ».
  /// Korean number words that are also everyday words (« 네 » yes, « 일 »
  /// work, « 사 » buy, « 만 » only): one matches only itself, or a counter
  /// form heard for its full native number (« 두 » for « 둘 »), never a
  /// figure: « 4 » is not « 네 ».
  static bool _sameNumberSeries(List<String> heard, List<String> expected) {
    final h = heard.join(' ');
    final e = expected.join(' ');
    if ([...heard, ...expected].any(_ambiguousNumbers.contains)) {
      return h == e || _counterForms[h] == e;
    }
    return _seriesOf(heard).intersection(_seriesOf(expected)).isNotEmpty;
  }

  static const _ambiguousNumbers = {
    '한', '두', '세', '네', '일', '이', '삼', '사', '오', '육', '칠', '팔', //
    '구', '십', '백', '천', '만', '억', '영', '공',
  };

  static const _counterForms = {'한': '하나', '두': '둘', '세': '셋', '네': '넷'};

  /// Words that join two number words (« vingt et un », « treinta y uno »).
  /// A number written as one word that has no value here (« dreihundert »,
  /// « ventuno », « doscientos »): it holds a number word of four letters
  /// or more.
  /// Only in a language that glues its numbers (es, it, de).
  static bool _compoundNumber(String w, String? langCode) =>
      _gluedNumberLanguages.contains(langCode) &&
      !_isNumberWord(w) &&
      _numberSeries[langCode]!.any(
        (root) =>
            root.length >= 4 && w.length > root.length && w.contains(root),
      );

  static const _gluedNumberLanguages = {'es', 'it', 'de'};

  /// Words that make a number a decimal one.
  static const _decimalWords = {
    'decimalpoint', 'virgule', 'point', 'comma', 'coma', 'punto', 'komma', //
    'demi', 'demie', 'half', 'medio', 'media', 'mezzo', 'mezza', 'halb', //
    'quart', 'quarter', 'cuarto', 'quarto', 'viertel', '반', '점', 'virgola', //
    'quarts', 'quarters', 'cuartos', 'quarti', 'tiers', 'third', 'thirds', //
    'tercio', 'terzo', 'drittel', 'tercios', 'terzi', 'halves', 'demis', //
    'fourth', 'fourths', 'fifth', 'fifths', 'sixth', 'sixths', 'eighth', //
    'eighths', 'tenth', 'tenths', 'cinquieme', 'cinquiemes', 'sixieme', //
    'sixiemes', 'huitieme', 'huitiemes', 'dixieme', 'dixiemes', 'quinto', //
    'quintos', 'quinti', 'funftel', 'achtel', 'zehntel',
  };

  /// [_decimalWords] that need a number after them (« sept virgule cinq »).
  static const _decimalSeparators = {
    'decimalpoint', 'virgule', 'point', 'comma', 'coma', 'punto', 'komma', //
    'virgola', '점', 'sur', 'over',
  };

  /// Words that make a fraction of two numbers (« trois sur quatre »).
  static const _fractionBars = {'sur', 'over'};

  /// Whether the number word [w] belongs to [langCode] (a figure, a word
  /// of an unknown language, always does).
  static bool _inLanguage(String w, String? langCode) =>
      langCode == null ||
      !_numberSeries.keys.any((s) => s.startsWith(langCode)) ||
      _seriesOf([w]).any((s) => s.startsWith(langCode));

  static const _fractionArticles = {'a', 'un', 'une', 'ein', 'eine'};

  /// The values of the runs of number words in [words] (« twenty one »).
  static Iterable<int> _numberRuns(List<String> words) sync* {
    var k = 0;
    while (k < words.length) {
      if (!_isNumberWord(words[k])) {
        k++;
        continue;
      }
      var end = k;
      while (end + 1 < words.length &&
          (_isNumberWord(words[end + 1]) ||
              (_numberJoins.contains(words[end + 1]) &&
                  end + 2 < words.length &&
                  _isNumberWord(words[end + 2])))) {
        end++;
      }
      final v = _numberValue(words.sublist(k, end + 1));
      if (v != null) yield v;
      k = end + 1;
    }
  }

  /// Words that make a number negative.
  static const _minusWords = {
    'minus',
    'moins',
    'menos',
    'meno',
    'negative',
    'negatif',
    'negativo',
  };

  static const _numberJoins = {'et', 'and', 'y', 'e', 'und'};

  /// Whether a Korean number word heard glued to another one (« 열일곱 »,
  /// « 백만 ») is another number than [expected].
  static bool _gluedNumber(String heard, String expected) {
    if (!_numberWords.contains(expected) || heard == expected) return false;
    // « 네네 » repeats « 네 »: a repeated word is not another number.
    if (heard.replaceAll(expected, '').isEmpty) return false;
    // « 하나만 », « 둘이 »: a native number takes particles (« 만 » is only
    // a number after a Sino-Korean one, « 백만 »).
    if (heard.startsWith(expected) &&
        _numberSeries['ko-native']!.contains(expected) &&
        !_numberSeries['ko-sino']!.contains(expected) &&
        _particleTail(heard.substring(expected.length))) {
      return false;
    }
    if (heard.endsWith(expected) &&
        _numberWords.contains(
          heard.substring(0, heard.length - expected.length),
        )) {
      return true;
    }
    return heard.startsWith(expected) &&
        _numberWords.contains(heard.substring(expected.length));
  }

  static bool _koreanVerbForm(String heard, String expected) {
    if (expected.length < 2 ||
        !expected.endsWith('다') ||
        !HangulDecomposer.containsHangul(expected)) {
      return false;
    }
    final stem = expected.substring(0, expected.length - 1);
    if (heard.startsWith(stem) &&
        _verbEndings.contains(heard.substring(stem.length))) {
      return true;
    }
    for (final form in _politeStems(stem)) {
      if (heard == form ||
          heard == '$form요' ||
          // « 도와주세요 »: the verb asked for politely.
          _helpEndings.any((e) => heard == '$form$e')) {
        return true;
      }
    }
    // « 가세요 », « 읽으세요 »: the honorific form.
    if (_honorificForms(stem).contains(heard)) return true;
    if (stem.endsWith('하')) {
      final base = stem.substring(0, stem.length - 1);
      if (!heard.startsWith(base)) return false;
      final tail = heard.substring(base.length);
      // « 공부해주세요 »
      return _haEndings.contains(tail) ||
          _helpEndings.any((e) => tail == '해$e');
    }
    return false;
  }

  /// The honorific forms of a Korean verb stem (가 → 가세요, 읽 → 읽으세요,
  /// 듣 → 들으세요, 돕 → 도우세요).
  static Set<String> _honorificForms(String stem) {
    final last = stem.codeUnitAt(stem.length - 1) - 0xAC00;
    if (last < 0 || last > 11171) return const {};
    final head = stem.substring(0, stem.length - 1);
    final cho = last ~/ 588;
    final jung = (last % 588) ~/ 28;
    final jong = last % 28;
    String syllable(int t) =>
        String.fromCharCode(0xAC00 + (cho * 21 + jung) * 28 + t);
    final List<String> bases;
    if (jong == 0) {
      bases = [stem];
    } else if (jong == 8) {
      // 만들 → 만드세요; 살 → 사세요 is also 사다 (« 책을 사세요 »): left
      // out.
      bases = _lDropHomonyms.contains(stem) ? [] : ['$head${syllable(0)}'];
    } else if (_dIrregular.any(stem.endsWith)) {
      bases = ['$head${syllable(8)}으'];
    } else if (jong == 17) {
      // 돕 → 도우세요, while 입 → 입으세요 is regular.
      bases = ['$head${syllable(0)}우', '$stem으'];
    } else {
      bases = ['$stem으'];
    }
    return {
      for (final base in bases)
        for (final e in _honorificEndings) '$base$e',
    };
  }

  static const _honorificEndings = {'세요', '십니다', '십시오', '셔요'};

  /// The -아/-어 stems of a Korean verb stem, contracted and irregular
  /// (마시 → 마셔, 오 → 와, 바쁘 → 바빠, 듣 → 들어, 돕 → 도와), plus its
  /// formal form (갑니다, 먹습니다).
  static Set<String> _politeStems(String stem) {
    final last = stem.codeUnitAt(stem.length - 1) - 0xAC00;
    if (last < 0 || last > 11171) return const {};
    final head = stem.substring(0, stem.length - 1);
    final cho = last ~/ 588;
    final jung = (last % 588) ~/ 28;
    final jong = last % 28;
    String syllable(int c, int v, [int t = 0]) =>
        String.fromCharCode(0xAC00 + (c * 21 + v) * 28 + t);
    // ㅏ or ㅗ in the last vowel takes 아, any other 어.
    var bright = jung == 0 || jung == 8;
    if (jung == 18 && head.isNotEmpty) {
      final before = head.codeUnitAt(head.length - 1) - 0xAC00;
      if (before >= 0 && before <= 11171) {
        final v = (before % 588) ~/ 28;
        bright = v == 0 || v == 8;
      }
    }
    final ah = bright ? '아' : '어';
    final forms = <String>{};
    if (jong == 0) {
      forms.add('$stem$ah');
      forms.add('$head${syllable(cho, jung, 17)}니다');
      switch (jung) {
        case 0 || 4 || 1 || 5 || 6: // 가 → 가, 서 → 서
          forms.add(stem);
        case 8: // 오 → 와
          forms.add('$head${syllable(cho, 9)}');
        case 13: // 주 → 줘
          forms.add('$head${syllable(cho, 14)}');
        case 20: // 마시 → 마셔
          forms.add('$head${syllable(cho, 6)}');
        case 18: // 바쁘 → 바빠, 쓰 → 써
          forms.add('$head${syllable(cho, bright ? 0 : 4)}');
        case 11: // 되 → 돼
          forms.add('$head${syllable(cho, 10)}');
      }
    } else {
      forms.add('$stem$ah');
      if (jong == 8) {
        // 만들 → 만듭니다: ㄹ drops before ㅂ니다; 살 → 삽니다 is also
        // 사다 (« 빵을 삽니다 »): left out.
        if (!_lDropHomonyms.contains(stem)) {
          forms.add('$head${syllable(cho, jung, 17)}니다');
        }
      } else {
        forms.add('$stem습니다');
      }
      if (_dIrregular.any(stem.endsWith)) {
        // 듣 → 들어, 걷 → 걸어 (믿 stays 믿어)
        forms.add('$head${syllable(cho, jung, 8)}$ah');
      } else if (jong == 17) {
        // 돕 → 도와, 춥 → 추워
        forms.add(
          '$head${syllable(cho, jung)}${bright && jung == 8 ? '와' : '워'}',
        );
      }
    }
    return forms;
  }

  /// ㄹ verbs whose ㄹ-less forms are another verb's (살다 → 사세요, 삽니다
  /// are 사다's too; 갈다 → 가다; 팔다 → 파다).
  static const _lDropHomonyms = {'살', '갈', '팔', '끌', '줄', '풀', '쓸', '날'};

  /// Verbs whose final ㄷ turns ㄹ before a vowel (듣다, 걷다, 묻다).
  static const _dIrregular = {'듣', '걷', '묻', '싣', '깨닫'};

  static final _caseParticle = RegExp('(?:이|가|을|를|은|는|도|만)\$');

  static const _helpEndings = {'주세요', '줘요', '줘', '주십시오'};

  static const _verbEndings = {'요', '어요', '아요', '어', '아', '네요', '지요', '죠'};
  static const _haEndings = {'해요', '해', '합니다', '하네요', '하죠'};

  /// Counters a Korean number takes (« 일곱 개 », « 7시 »).
  static const _counters = [
    '마리', '개', '시', '명', '살', '번', '잔', '병', '권', '장', '분', '층', //
    '사람', '달', '가지', '대', '주', '컵', '그릇', '송이', '켤레', '벌', //
    '인분', '접시', '봉지', '조각', '상자',
  ];

  /// Whether [w] is a counter, alone or with its particles (« 개 »,
  /// « 시예요 »): « 살게요 » and « 대단해요 » only open like one.
  ///
  /// [loose] also takes a unit word (« 두 시간 », « 두 개월 ») and 씩/쯤
  /// (« 두 개씩 »): only where the number has its counter form (두 for 둘),
  /// never to tell « 네 » (yes) from « 네 » (four), where « 네, 시간이
  /// 있어요 » is yes.
  static bool _isCounter(String w, {bool loose = false}) =>
      (loose ? [..._counters, ..._unitCounters] : _counters).any((c) {
        if (w == c) return true;
        if (!w.startsWith(c)) return false;
        var tail = w.substring(c.length);
        if (loose && (tail.startsWith('씩') || tail.startsWith('쯤'))) {
          tail = tail.substring(1);
          if (tail.isEmpty) return true;
        }
        return _particleTail(tail);
      });

  /// An ordinal (« seventh », « quatrième », « 다섯째 », « 4e », « 2nd »):
  /// not its number.
  static final _ordinal = RegExp(
    r'(?:th|ths|iemes?|째)$|^\d+(?:e|es|eme|emes|er|re|ere|th|st|nd|rd)$',
  );

  /// Adverbs dictation glues to a verb (« 잘해요 », « 열심히해요 »).
  static const _gluedAdverbs = ['잘', '열심히', '많이', '너무', '좀', '같이', '자주'];

  /// Unit words a counter-form number takes (« 한 시간 », « 세 개월 »).
  static const _unitCounters = ['시간', '개월', '주일', '년'];

  /// Korean particles that dictation may glue to the end of a word.
  static const _particles = [
    '에서', '으로', '이랑', '한테', '에게', '까지', '부터', '처럼', '보다', //
    '이', '가', '을', '를', '은', '는', '에', '의', '도', '로', '와', '과',
    '랑', '께', '만', '요', '하고', '씩', '쯤', '뿐',
  ];

  static final _elision = RegExp(r"^(d|m|t|qu|s|n|c|j)'");

  /// The word each French elision stands for.
  static const _elidedWords = {
    'de': "d'",
    'me': "m'",
    'te': "t'",
    'que': "qu'",
  };

  static final _heardElision = RegExp(r"^(?:l|d|j|m|t|qu)'");
  static const _koreanNegationWords = {'안', '못'};

  static final _shortLatin = RegExp(r'^[a-z]{1,2}$');

  /// Short words and the homophones speech may write for them.
  static const _homophones = {
    'to': {'too', 'two'},
    'by': {'buy', 'bye'},
    'for': {'four'},
    'a': {'ah', 'uh'},
    'i': {'eye'},
    'be': {'bee'},
    'or': {'oar'},
    'et': {'est', 'e'},
    'ou': {'u'},
    'on': {'ont'},
    'il': {'ils'},
    'ce': {'se'},
    'se': {'ce'},
    'en': {'an'},
  };

  /// The English words a spelled-out contraction may stand for.
  static const _contractions = {
    'ʼs': {'ʼs', 'is', 'has'},
    'ʼd': {'ʼd', 'would', 'had'},
  };

  /// A word without its apostrophes and hyphens, which are not sounds.
  static String _bare(String s) => s.replaceAll(_separators, '');

  static final _separators = RegExp("['ʼ-]");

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
    'ko': {'불', '부', '비', '무', '미'},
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
      final minLength = HangulDecomposer.containsHangul(short) ? 2 : 3;
      for (final p in prefixes) {
        if (!long.startsWith(p)) continue;
        final rest = long.substring(p.length);
        if (rest.length < minLength || short.length < minLength) continue;
        // « inintéressant » is « in » + « intéressant »; « intéressante »
        // is closer to « intéressant » whole than without its « in ».
        final restScore = rest == short ? 1.0 : rest.similarityTo(short);
        if (restScore >= threshold && restScore > long.similarityTo(short)) {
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
    // A Korean dictionary verb heard in its polite form: « 맛있어요 » for
    // « 맛있다 », « 공부해요 » for « 공부하다 », « 가요 » for « 가다 ».
    if (_koreanVerbForm(heard, expected)) return 1;
    // A Korean word with more than particles and a polite ending after it
    // is another word (« 사과나무 » is not « 사과 », « 책상 » not « 책 »).
    if (HangulDecomposer.containsHangul(heard) &&
        heard.length > expected.length &&
        heard.startsWith(expected)) {
      final tail = heard.substring(expected.length);
      // « 네네 » repeats « 네 ».
      if (tail.replaceAll(expected, '').isEmpty) return 1;
      if (!_particleTail(tail)) return 0;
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
      final tails = _particleTailsFrom(heard);
      for (var k = 1; k < heard.length; k++) {
        if (!tails[heard.length - k]) continue;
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
