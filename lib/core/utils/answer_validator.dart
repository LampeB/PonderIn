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
  }) {
    if (preserveGrammar) {
      return _validateGrammar(
        userAnswer,
        acceptedAnswers,
        spoken: isDrivingMode,
      );
    }
    if (typed) return _validateTyped(userAnswer, acceptedAnswers, langCode);
    // Expand the accepted answers before scoring; matching ANY form counts:
    //  - annotation-stripped: "café (boisson)" → "café"
    //  - slash-alternatives:  "riz / repas"    → "riz", "repas"
    acceptedAnswers = <String>{
      ...acceptedAnswers,
      for (final a in acceptedAnswers) stripAnnotations(a),
      for (final a in acceptedAnswers)
        ...a.split('/').map((p) => stripAnnotations(p)),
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
  /// normalisations are applied: Unicode form, case, accents, ligatures,
  /// apostrophes, hyphens, a forgotten "=", punctuation and spacing
  /// ([typedKey]). A leading article on the answer ("le chat", "the cat")
  /// and the English infinitive marker ("buy" for "to buy") are optional.
  /// No similarity, phonetics, word splitting or particle stripping: those
  /// accepted "pas beau" for "beau", "impossible" for "possible" and
  /// "사과나무" for "사과". Speech keeps its own tolerances.
  static ValidationResult _validateTyped(
    String userAnswer,
    List<String> acceptedAnswers,
    String? langCode,
  ) {
    final inputs = {
      typedKey(userAnswer),
      for (final bare in _withoutLeadingArticle(userAnswer, langCode))
        typedKey(bare),
    }..remove('');
    if (inputs.isNotEmpty) {
      for (final answer in acceptedAnswers) {
        for (final form in typedForms(answer, langCode)) {
          if (inputs.contains(typedKey(form))) {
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

  /// The comparison key of a typed answer: NFC with accents removed (Hangul
  /// recomposes), lower case, ligatures expanded, and apostrophes, hyphens,
  /// "=", punctuation and whitespace dropped.
  static String typedKey(String text) {
    final bare = unorm
        .nfc(unorm.nfd(text).replaceAll(RegExp('[̀-ͯ]'), ''))
        .toLowerCase()
        .replaceAll('œ', 'oe')
        .replaceAll('æ', 'ae');
    return bare.replaceAll(_typedIgnored, '');
  }

  static final _typedIgnored = RegExp(
    '[\\s\'’‘ʼ`´=\\-‐‑–—.,;:!?¿¡…"«»“”()\\[\\]]',
  );

  /// Every form an accepted answer may be typed in: the whole string, its
  /// annotation-free form ("café (boisson)" → "café"), each side of a slash
  /// ("riz / repas"), both readings of an attached optional ending
  /// ("enchanté(e)" → "enchanté", "enchantée"), each without a leading
  /// article ("l'eau" → "eau"), and, in English, the verb without its
  /// infinitive marker ("to buy" → "buy").
  static Set<String> typedForms(String answer, String? langCode) {
    final forms = <String>{};
    void add(String form) {
      final optional = RegExp(r'(\p{L})\((\p{L}+)\)', unicode: true);
      final withEnding = form.replaceAllMapped(
        optional,
        (m) => '${m[1]}${m[2]}',
      );
      for (final f in [
        form.trim(),
        stripAnnotations(form.replaceAllMapped(optional, (m) => m[1]!)),
        stripAnnotations(withEnding),
        stripAnnotations(form),
      ]) {
        if (f.isEmpty) continue;
        forms
          ..add(f)
          ..addAll(_withoutLeadingArticle(f, langCode));
        if (langCode == 'en' && f.toLowerCase().startsWith('to ')) {
          final verb = f.substring(3).trim();
          if (verb.isNotEmpty) forms.add(verb);
        }
      }
    }

    add(answer);
    if (answer.contains('/')) answer.split('/').forEach(add);
    return forms;
  }

  static const _leadingArticles = {
    'fr': [
      "de l'",
      'de la ',
      "l'",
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

  /// The typed answer without one leading article, if it has one.
  static Iterable<String> _withoutLeadingArticle(
    String text,
    String? langCode,
  ) sync* {
    final lower = text.trim().toLowerCase().replaceAll('’', "'");
    for (final article in _leadingArticles[langCode] ?? const <String>[]) {
      if (lower.startsWith(article) && lower.length > article.length) {
        yield lower.substring(article.length);
        return;
      }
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
