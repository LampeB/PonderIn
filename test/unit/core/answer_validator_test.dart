import 'package:flutter_test/flutter_test.dart';
import 'package:ponderin/core/utils/answer_validator.dart';

/// AnswerValidator drives every typing/voice verdict. Coverage found the
/// STT-oriented passes untested: the multi-word transcript pass and the two
/// Korean particle-strip passes (prefix match, trailing-strip).
void main() {
  ValidationResult validate(
    String user,
    List<String> accepted, {
    bool driving = false,
    String langCode = 'fr',
  }) => AnswerValidator.validate(
    userAnswer: user,
    acceptedAnswers: accepted,
    isDrivingMode: driving,
    langCode: langCode,
  );

  group('exact grammar spelling', () {
    for (final spoken in [false, true]) {
      test('canonical French and Hangul equivalents, spoken=$spoken', () {
        ValidationResult grammar(String user, String expected) =>
            AnswerValidator.validate(
              userAnswer: spoken ? '$user.' : user,
              acceptedAnswers: [expected],
              isDrivingMode: spoken,
              preserveGrammar: true,
            );

        for (final (composed, decomposed) in [
          ('étudie', 'e\u0301tudie'),
          ('제가', '\u110c\u1166\u1100\u1161'),
        ]) {
          expect(
            grammar(decomposed, composed).type,
            ValidationResultType.exact,
          );
          expect(grammar(composed, decomposed).matchedWord, decomposed);
        }
        expect(grammar('etudie', 'étudie').isCorrect, isFalse);
        expect(grammar('e\u0300tudie', 'étudie').isCorrect, isFalse);
        expect(grammar('étudies', 'étudie').isCorrect, isFalse);
        expect(grammar('저를', '제가').isCorrect, isFalse);
        expect(grammar('ㅈㅔㄱㅏ', '제가').isCorrect, isFalse);
      });
    }
  });

  group('base verdicts', () {
    test('empty transcript → incorrect', () {
      final r = validate('   ', ['chat']);
      expect(r.isCorrect, isFalse);
      expect(r.type, ValidationResultType.incorrect);
    });

    test('exact match → exact, matchedWord set', () {
      final r = validate('chat', ['chat', 'minou']);
      expect(r.isCorrect, isTrue);
      expect(r.type, ValidationResultType.exact);
      expect(r.matchedWord, 'chat');
      expect(r.score, 1.0);
    });

    test('case, accents and whitespace are normalized away', () {
      final r = validate('  Éléphant ', ['elephant']);
      expect(r.isCorrect, isTrue);
      expect(r.type, ValidationResultType.exact);
    });

    test('near-miss above 0.90 → acceptable', () {
      // "bibliothequ" vs "bibliotheque": one char short → dice ≈ 0.95.
      final r = validate('bibliothequ', ['bibliothèque']);
      expect(r.isCorrect, isTrue);
      expect(r.type, ValidationResultType.acceptable);
    });

    test('near-miss between threshold and 0.90 still accepts', () {
      // "bibliotheqe" vs "bibliotheque": orthographic dice ≈ 0.857. Since
      // the phonetic pass (2026-07-10) it is also SOUND-identical (silent
      // letters), which lifts it into the acceptable tier — the tier
      // matters less than the verdict.
      final r = validate('bibliotheqe', ['bibliothèque']);
      expect(r.isCorrect, isTrue);
      expect(r.type, isNot(ValidationResultType.exact));
    });

    test('unrelated word → incorrect with the best score reported', () {
      final r = validate('voiture', ['chat']);
      expect(r.isCorrect, isFalse);
      expect(r.type, ValidationResultType.incorrect);
    });

    test('best of several accepted answers wins', () {
      final r = validate('minou', ['chat', 'minou']);
      expect(r.isCorrect, isTrue);
      expect(r.matchedWord, 'minou');
    });
  });

  group('multi-word transcript pass (STT gives a sentence)', () {
    test('the answer buried in a longer transcript is found word-by-word', () {
      // Whole-string similarity of "le petit chat" vs "chat" is far below the
      // threshold; the per-word pass matches "chat" exactly.
      final r = validate('le petit chat', ['chat']);
      expect(r.isCorrect, isTrue);
      expect(r.type, ValidationResultType.exact);
      expect(r.matchedWord, 'chat');
    });

    test('a sentence with no matching word stays incorrect', () {
      final r = validate('une grande maison', ['chat']);
      expect(r.isCorrect, isFalse);
    });
    test('V1 has no rule on meaning: a negation around the answer passes', () {
      // Thomas, 7 December 2026 (evening): one similarity score, nothing
      // else. Documented as a known limit.
      for (final (spoken, answer, lang) in [
        ('pas beau', 'beau', 'fr'),
        ('not happy', 'happy', 'en'),
        ('안 좋아요', '좋아요', 'ko'),
      ]) {
        final r = validate(spoken, [answer], driving: true, langCode: lang);
        expect(r.isCorrect, isTrue, reason: spoken);
      }
    });

    test('a negative answer still matches its own negation', () {
      final r = validate('non pas du tout', ['pas du tout'], driving: true);
      expect(r.isCorrect, isTrue);
    });

    test('words around the answer without negation still pass', () {
      final r = validate('il est beau', ['beau'], driving: true);
      expect(r.isCorrect, isTrue);
    });
  });

  test('grading every candidate of a partial result stays fast', () {
    final knownWords = {for (var k = 0; k < 5000; k++) '낱말$k'};
    // stt_race grades each candidate of each partial result on the UI
    // thread. A generous budget: it catches a slower algorithm, not noise.
    final candidates = [
      for (var k = 0; k < 5; k++) '음 저는 오늘 아침에 커피를 마시고 싶어요 정말로 $k',
    ];
    AnswerValidator.firstCorrect(
      candidates: candidates,
      acceptedAnswers: const ['안녕히 가세요', '안녕히 계세요'],
      langCode: 'ko',
      isDrivingMode: true,
    );
    final watch = Stopwatch()..start();
    for (var k = 0; k < 10; k++) {
      AnswerValidator.firstCorrect(
        candidates: candidates,
        acceptedAnswers: const ['안녕히 가세요', '안녕히 계세요'],
        langCode: 'ko',
        isDrivingMode: true,
        knownWords: knownWords,
      );
    }
    expect(watch.elapsedMilliseconds / 10, lessThan(100));
  });

  group('spoken V1: reference answers per language', () {
    // The real voice path grades with isDrivingMode: true.
    bool said(String spoken, String answer, String lang) =>
        validate(spoken, [answer], driving: true, langCode: lang).isCorrect;

    test('right answers, misheard or with words around, pass', () {
      for (final (spoken, answer, lang) in [
        ('pas con', 'pas bon', 'fr'),
        ('euh le chat', 'chat', 'fr'),
        ("un café s'il vous plaît", 'café (boisson)', 'fr'),
        ('sil vous plais', "s'il vous plaît", 'fr'),
        ('aujourd hui', "aujourd'hui", 'fr'),
        ('7', 'sept', 'fr'),
        ("de l'eau", 'eau', 'fr'),
        ('repas', 'riz / repas', 'fr'),
        ('um the station', 'station', 'en'),
        ('to watch', 'to see / watch', 'en'),
        ('10', 'ten', 'en'),
        ('커피 주세요', '커피', 'ko'),
        ('사과를', '사과', 'ko'),
        ('안녕히가세요', '안녕히 가세요', 'ko'),
        ('7', '일곱', 'ko'),
        ('팝', '밥', 'ko'),
        ('encantada', 'encantado/a', 'es'),
        ('por favor un café', 'café', 'es'),
        ('mi piace', 'mi piace', 'it'),
        ('ähm die Katze', 'Katze', 'de'),
        ('5', 'fünf', 'de'),
      ]) {
        expect(said(spoken, answer, lang), isTrue, reason: spoken);
      }
    });

    test('a different word is refused', () {
      for (final (spoken, answer, lang) in [
        ('maison', 'chat', 'fr'),
        ('huit', 'sept', 'fr'),
        ('je ne sais pas', 'pomme', 'fr'),
        ('dog', 'cat', 'en'),
        ('three', 'seven', 'en'),
        ('물', '커피', 'ko'),
        ('하나', '일곱', 'ko'),
        ('perro', 'gato', 'es'),
        ('Hund', 'Katze', 'de'),
      ]) {
        expect(said(spoken, answer, lang), isFalse, reason: spoken);
      }
    });

    test('known limits of a score without meaning', () {
      // Accepted by design (docs/seed-content-authoring.md): a negation or
      // a longer word that holds the answer.
      for (final (spoken, answer, lang) in [
        ('pas bon', 'bon', 'fr'),
        ('dix sept', 'sept', 'fr'),
      ]) {
        expect(said(spoken, answer, lang), isTrue, reason: spoken);
      }
    });
  });

  group('Korean particle passes (STT appends particles)', () {
    test(
      'a heard run longer than the answer is cut back: answer + particle → exact',
      () {
        // User said 사과, STT transcribed 사과를 (object particle appended).
        final r = validate('사과를', ['사과']);
        expect(r.isCorrect, isTrue);
        expect(r.type, ValidationResultType.exact);
        expect(r.score, 1.0);
        expect(r.matchedWord, '사과');
      },
    );

    test('a single-char answer + particle is cut back too → exact', () {
      // 물 (water) + 을: the heard run is longer than the answer, so the
      // 1-char cut re-scores it and finds the exact match.
      final r = validate('물을', ['물']);
      expect(r.isCorrect, isTrue);
      expect(r.score, 1.0);
      expect(r.matchedWord, '물');
    });

    test('unrelated Korean word is still rejected after all passes', () {
      final r = validate('바나나', ['사과']);
      expect(r.isCorrect, isFalse);
      expect(r.type, ValidationResultType.incorrect);
    });
  });

  group('phonetic pass (field bug 2026-07-10 — whisper garbles sounds)', () {
    for (final spoken in [false, true]) {
      test('isolated elisions keep literal identity, spoken=$spoken', () {
        for (final given in ["d'", 'd’', 'j’', "qu'"]) {
          final result = validate(given, ["l'"], driving: spoken);
          expect(result.isCorrect, isFalse, reason: given);
          expect(result.type, ValidationResultType.incorrect);
        }
        expect(
          validate('l’', ["l'"], driving: spoken).type,
          ValidationResultType.exact,
        );
        expect(
          validate("l'", ['l’'], driving: spoken).type,
          ValidationResultType.exact,
        );
        expect(
          validate('d’eau', ['eau'], driving: spoken).type,
          ValidationResultType.exact,
        );
        expect(
          validate("l'eau", ['eau'], driving: spoken).type,
          ValidationResultType.exact,
        );
        expect(validate('   ', ["l'"], driving: spoken).isCorrect, isFalse);
      });
    }

    for (final spoken in [false, true]) {
      test('empty French phonetic codes yield no credit, spoken=$spoken', () {
        for (final (given, expected, directScore) in [
          ('des', 'est', 0.5),
          ('est', 'des', 0.5),
          ('chat', 'est', 0.25),
          ('est', 'chat', 0.25),
        ]) {
          final result = validate(given, [expected], driving: spoken);
          expect(result.isCorrect, isFalse, reason: '$given → $expected');
          expect(result.score, directScore);
        }
        expect(
          validate('est', ['est'], driving: spoken).type,
          ValidationResultType.exact,
        );
        final phonetic = validate('mauvé', ['mauvais'], driving: spoken);
        expect(phonetic.isCorrect, isTrue);
        expect(phonetic.type, ValidationResultType.acceptable);
      });
    }

    for (final spoken in [false, true]) {
      test('English cat and cap stay distinct (spoken: $spoken)', () {
        expect(
          validate('cap', ['cat'], langCode: 'en', driving: spoken).isCorrect,
          isFalse,
        );
      });
    }

    test('"Mauvi" scores close to "mauvais" — same sounds, alien spelling', () {
      final r = validate('Mauvi', ['mauvais'], driving: true);
      // /movi/ vs /move/ — sound-space similarity must beat the near-zero
      // bigram score and clear the lenient (Souple 0.55) bar.
      expect(r.score, greaterThanOrEqualTo(0.55));
    });

    test('"Tadung" stays garbage against "mauvais"', () {
      final r = validate('Tadung', ['mauvais'], driving: true);
      expect(r.score, lessThan(0.35));
    });

    test('"Doigre" vs "boire" lands in the borderline band, not a fail', () {
      final r = validate('Doigre', ['boire'], driving: true);
      expect(r.isCorrect, isFalse);
      expect(r.score, greaterThanOrEqualTo(0.35));
    });

    test('phonetic near-match never claims the EXACT tier', () {
      final r = validate('mauvé', ['mauvais'], driving: true);
      expect(r.isCorrect, isTrue);
      expect(r.type, isNot(ValidationResultType.exact));
    });

    test('unrelated French words remain rejected', () {
      expect(
        validate('bonjour', ['mauvais'], driving: true).isCorrect,
        isFalse,
      );
    });
  });

  group('Korean spoken phonetic leniency (field 2026-07-13)', () {
    // A NATIVE speaker's 밥 was transcribed 팝 — word-initial lenis ㅂ is
    // voiceless, near-homophonous with ㅍ. Spoken mode collapses
    // lenis/aspirated/tense classes; typed mode never does.
    test('팝 accepts for 밥 when SPOKEN', () {
      final r = validate('팝', ['밥'], driving: true);
      expect(r.isCorrect, isTrue);
      expect(r.type, isNot(ValidationResultType.exact));
    });

    test('팝 stays wrong for 밥 when TYPED', () {
      expect(validate('팝', ['밥']).isCorrect, isFalse);
    });

    test('other class pairs: 통 accepts for 동 spoken', () {
      expect(validate('통', ['동'], driving: true).isCorrect, isTrue);
    });

    test('genuinely different Korean words stay rejected spoken', () {
      expect(validate('물', ['밥'], driving: true).isCorrect, isFalse);
    });
  });

  group('another known Korean word (VOICE-21)', () {
    final known = AnswerValidator.spokenKeys(const [
      '사다', '가다', '맛있다', '맛없다', '안녕히 가세요', '안녕히 계세요', //
      '저', '저녁', '가', '사과', '사자 (동물)', '가방', '이', '고기', '밥', '커피',
    ], 'ko');
    ValidationResult say(
      String heard,
      List<String> accepted, {
      String langCode = 'ko',
      bool typed = false,
      bool preserveGrammar = false,
    }) => AnswerValidator.validate(
      userAnswer: heard,
      acceptedAnswers: accepted,
      langCode: langCode,
      isDrivingMode: !typed,
      typed: typed,
      preserveGrammar: preserveGrammar,
      knownWords: known,
    );

    test('is refused, alone, with a particle or with words around it', () {
      for (final (heard, answer) in [
        ('가다', '사다'),
        ('가 다', '사다'),
        ('음 가다', '사다'),
        ('가다 네', '사다'),
        ('음 가다 네네', '사다'),
        ('안녕히 계세요 네', '안녕히 가세요'),
        ('맛없다', '맛있다'),
        ('안녕히 계세요', '안녕히 가세요'),
        ('안녕히계세요.', '안녕히 가세요'),
        ('음 안녕히 계세요', '안녕히 가세요'),
        ('사자를', '사과'),
        ('사다요', '사자'),
        // The end of a word is not a particle.
        ('저녁', '저'),
        ('저녁을', '저'),
        ('안녕히 가세요', '가'),
      ]) {
        final result = say(heard, [answer]);
        expect(result.isCorrect, isFalse, reason: '$heard for $answer');
        expect(result.type, ValidationResultType.incorrect);
        expect(result.isOtherWord, isTrue, reason: '$heard for $answer');
      }
    });

    test('the answer, its particles, its other forms and misheard '
        'words still pass', () {
      for (final (heard, accepted) in [
        ('사다', ['사다']),
        ('가다 사다', ['사다']),
        ('사과를', ['사과']),
        ('가방이', ['가방']),
        ('저는', ['저']),
        ('저녁 저는', ['저']),
        ('커피 주세요', ['커피']),
        ('안녕히가세요', ['안녕히 가세요']),
        // Another accepted form of the same card is not another word.
        ('가다', ['사다', '가다']),
        // Not words of the app: most likely the answer misheard.
        ('오기', ['고기']),
        ('가기', ['고기']),
        ('팝', ['밥']),
        // It starts like « 사다 », but « 리 » is not a particle.
        ('사다리', ['사자']),
      ]) {
        expect(say(heard, accepted).isCorrect, isTrue, reason: heard);
      }
    });

    test('a particle after the answer wins over a word written the same', () {
      // The learner may add « 사과를 » or « 커피를 주세요 » as a word of its own.
      final own = {...known, '사과를', '커피를주세요', '사과'};
      bool passes(String heard, String answer) => AnswerValidator.validate(
        userAnswer: heard,
        acceptedAnswers: [answer],
        langCode: 'ko',
        isDrivingMode: true,
        knownWords: own,
      ).isCorrect;
      expect(passes('사과를', '사과'), isTrue);
      expect(passes('커피를 주세요', '커피'), isTrue);
      // One syllable is too short to tell « 사 » (four) + 과 from « 사과 ».
      expect(passes('사과', '사'), isFalse);
    });

    test('known words are compared as they are heard', () {
      expect(
        AnswerValidator.spokenKeys(const [
          '안녕히 가세요', '사자 (동물)', '밥 / 식사', '7개', '잘 지내세요?', ' ', //
        ], 'ko'),
        {'안녕히가세요', '사자', '밥', '식사', '일곱개', '잘지내세요'},
      );
    });

    test('a partial result may still become another known word', () {
      bool may(String heard, String answer, {String langCode = 'ko'}) =>
          AnswerValidator.mayBecomeOtherWord(
            heard,
            acceptedAnswers: [answer],
            langCode: langCode,
            knownWords: known,
          );
      expect(may('저', '저'), isTrue); // 저녁
      expect(may('음 안녕히 계세', '안녕히 가세요'), isTrue);
      expect(may('안녕히 가세', '안녕히 가세요'), isFalse);
      expect(may('사과', '사과'), isFalse);
      expect(may('저', '저', langCode: 'fr'), isFalse);
    });

    test('keeps its score, so hands-free asks to say it again', () {
      expect(
        say('가다', ['사다']).score,
        validate('가다', ['사다'], driving: true, langCode: 'ko').score,
      );
    });

    test('changes nothing in other languages, typing or grammar', () {
      expect(say('가다', ['사다'], langCode: 'fr').isCorrect, isTrue);
      expect(say('가다', ['가다'], typed: true).isCorrect, isTrue);
      expect(say('가다', ['가다'], preserveGrammar: true).isCorrect, isTrue);
    });

    test('its less likely transcripts pass only when they are the answer', () {
      String? first(List<String> candidates) => AnswerValidator.firstCorrect(
        candidates: candidates,
        acceptedAnswers: const ['사다'],
        langCode: 'ko',
        isDrivingMode: true,
        knownWords: known,
      );
      expect(first(['카다']), '카다');
      expect(first(['가다', '카다']), isNull);
      expect(first(['가다', '사다']), '사다');
    });

    test('in a long sentence too, one wrong letter is not the answer', () {
      const answer = '저는 내일 아침에 친구하고 같이 시장에서 사과를 사요';
      const other = '저는 내일 아침에 친구하고 같이 시장에서 사과를 팔아요';
      const misheard = '저는 내일 아침에 친구하고 같이 시장에서 사고를 사요';
      String? first(List<String> candidates) => AnswerValidator.firstCorrect(
        candidates: candidates,
        acceptedAnswers: const [answer],
        langCode: 'ko',
        isDrivingMode: true,
        knownWords: AnswerValidator.spokenKeys(const [answer, other], 'ko'),
      );
      expect(first([misheard]), misheard);
      expect(first([other, misheard]), isNull);
      expect(first([other, answer]), answer);
    });
  });

  group('annotated answers (field bug 2026-07-09)', () {
    // "café" spoken against stored answer "café (boisson)" was rejected
    // dozens of times in one hands-free session — the parenthetical is a
    // disambiguation note, never part of the spoken/typed answer.
    test('spoken form matches an annotated accepted answer exactly', () {
      final r = validate('café', ['café (boisson)']);
      expect(r.isCorrect, isTrue);
      expect(r.type, ValidationResultType.exact);
    });

    test('typing the full annotated string still matches', () {
      final r = validate('café (boisson)', ['café (boisson)']);
      expect(r.isCorrect, isTrue);
    });

    test('annotation does not open the door to wrong words', () {
      final r = validate('vin', ['café (boisson)']);
      expect(r.isCorrect, isFalse);
    });

    test('slash-alternatives: either side of "riz / repas" matches', () {
      expect(validate('riz', ['riz / repas']).isCorrect, isTrue);
      expect(validate('repas', ['riz / repas']).isCorrect, isTrue);
      expect(validate('pain', ['riz / repas']).isCorrect, isFalse);
    });

    // The voice tolerance widget test (quiz_screen_test) relies on these.
    test('Korean near-misses sit between the voice tolerance steps', () {
      double score(String heard) => AnswerValidator.validate(
        userAnswer: heard,
        acceptedAnswers: const ['고양이'],
        langCode: 'ko',
        isDrivingMode: true,
      ).score;
      expect(score('고야'), allOf(greaterThan(0.55), lessThan(0.75)));
      expect(score('고양'), allOf(greaterThan(0.75), lessThan(0.85)));
    });

    test('drivingThreshold is tunable: a 0.77 near-miss flips with it', () {
      // "Restorong" vs "restaurant" ≈ 0.77 — accepted at the default
      // (0.75), rejected once the user picks Strict (0.85).
      final prev = AnswerValidator.drivingThreshold;
      try {
        AnswerValidator.drivingThreshold = 0.75;
        expect(
          validate('Restorong', ['restaurant'], driving: true).isCorrect,
          isTrue,
        );
        AnswerValidator.drivingThreshold = 0.85;
        expect(
          validate('Restorong', ['restaurant'], driving: true).isCorrect,
          isFalse,
        );
      } finally {
        AnswerValidator.drivingThreshold = prev;
      }
    });

    test('stripAnnotations collapses whitespace', () {
      expect(AnswerValidator.stripAnnotations('café (boisson)'), 'café');
      expect(
        AnswerValidator.stripAnnotations('avoir (posséder) qqch'),
        'avoir qqch',
      );
    });
  });

  group('French elision (the water card, field bug 2026-07-19)', () {
    test("l'eau matches eau exactly", () {
      final r = validate("l'eau", ['eau'], driving: true);
      expect(r.isCorrect, isTrue);
      expect(r.type, ValidationResultType.exact);
    });

    test("a natural 'de l'eau' answer matches eau", () {
      expect(validate("de l'eau", ['eau'], driving: true).isCorrect, isTrue);
    });

    test('typographic apostrophe (STT often emits ’) also matches', () {
      expect(validate('l’eau', ['eau'], driving: true).isCorrect, isTrue);
    });

    test('elision on BOTH sides stays consistent (accepted answer has it)', () {
      expect(validate("j'aime", ["j'aime"], driving: true).isCorrect, isTrue);
      expect(validate('aime', ["j'aime"], driving: true).isCorrect, isTrue);
    });

    test('unrelated words still fail (no false accepts from stripping)', () {
      expect(validate("l'ours", ['eau'], driving: true).isCorrect, isFalse);
    });
  });

  group('ligatures (the œuf card, field bug 2026-07-22)', () {
    test('recognizer "œuf" matches stored "oeuf" exactly', () {
      final r = validate('œuf', ['oeuf'], driving: true);
      expect(r.isCorrect, isTrue);
      expect(r.type, ValidationResultType.exact);
    });

    test('both directions and with an article', () {
      expect(validate('oeuf', ['œuf'], driving: true).isCorrect, isTrue);
      expect(validate('un œuf', ['oeuf'], driving: true).isCorrect, isTrue);
    });
  });

  group('typed answers (V1-09: no false positives)', () {
    bool typed(String user, String answer, String lang) =>
        AnswerValidator.validate(
          userAnswer: user,
          acceptedAnswers: [answer],
          langCode: lang,
          typed: true,
        ).isCorrect;

    test('negation, affixes, particles and extra words change the meaning', () {
      for (final (user, answer, lang) in [
        ('pas beau', 'beau', 'fr'),
        ('ne mange pas', 'manger', 'fr'),
        ('impossible', 'possible', 'fr'),
        ('grande', 'grand', 'fr'),
        ('grand-mère', 'mère', 'fr'),
        ('dix-sept', 'sept', 'fr'),
        ('rien', 'de rien', 'fr'),
        ('not good', 'good', 'en'),
        ('hot dog', 'dog', 'en'),
        ('unhappy', 'happy', 'en'),
        ('books', 'book', 'en'),
        ('someone', 'goodbye (to someone leaving)', 'en'),
        ('안 좋아요', '좋아요', 'ko'),
        ('안좋아요', '좋아요', 'ko'),
        ('못 가요', '가요', 'ko'),
        ('사과나무', '사과', 'ko'),
        ('학생들', '학생', 'ko'),
        ('사과를', '사과', 'ko'),
        ('맛없다', '맛있다', 'ko'),
      ]) {
        expect(typed(user, answer, lang), isFalse, reason: '$user / $answer');
      }
    });

    test('no similarity: a typo is wrong', () {
      expect(typed('maisno', 'maison', 'fr'), isFalse);
      expect(typed('horse', 'house', 'en'), isFalse);
      expect(typed('팝', '밥', 'ko'), isFalse);
    });

    test('documented normalisations still pass', () {
      for (final (user, answer, lang) in [
        ('Été', 'été', 'fr'),
        ('ou', 'où', 'fr'), // accent tolerance is intended
        ('e\u0301te\u0301', 'été', 'fr'),
        ('oeuf', 'œuf', 'fr'),
        ('aujourd’hui', "aujourd'hui", 'fr'),
        ('peut – être', 'peut-être', 'fr'),
        ('comment allez-vous', 'comment allez-vous ?', 'fr'),
        ('  Merci  ', 'merci', 'fr'),
        ('Merci !', 'merci', 'fr'),
        ('je  suis', 'je suis', 'fr'),
        ('\u110c\u1166\u1100\u1161', '제가', 'ko'),
        ('잘 지내요', '잘 지내요?', 'ko'),
        ('잘 지내요？', '잘 지내요?', 'ko'),
        ('peut−être', 'peut-être', 'fr'),
      ]) {
        expect(typed(user, answer, lang), isTrue, reason: '$user / $answer');
      }
    });

    test('declared forms of the accepted answer pass', () {
      for (final (user, answer, lang) in [
        ('repas', 'riz / repas', 'fr'),
        ('café', 'café (boisson)', 'fr'),
        ('café (boisson)', 'café (boisson)', 'fr'),
        ('riz / repas', 'riz / repas', 'fr'),
        ('enchanté', 'enchanté(e)', 'fr'),
        ('enchantée', 'enchanté(e)', 'fr'),
        ('encantada', 'encantado/a', 'es'),
        ('encantado/a', 'encantado/a', 'es'),
        ('to watch', 'to see / watch', 'en'),
        ('to buy', 'to buy', 'en'),
        ('toward', 'to / toward (destination, time)', 'en'),
        ('and / with', 'and / with (spoken)', 'en'),
        ('temps / heure', 'temps / heure (durée)', 'fr'),
      ]) {
        expect(typed(user, answer, lang), isTrue, reason: '$user / $answer');
      }
      final r = AnswerValidator.validate(
        userAnswer: 'hi',
        acceptedAnswers: ['hello', 'hi'],
        langCode: 'en',
        typed: true,
      );
      expect(r.type, ValidationResultType.exact);
      expect(r.matchedWord, 'hi');
    });

    test('the dictionary form only: nothing added, nothing left out', () {
      // Thomas, 7 December 2026: « on accepte que les réponses exactes
      // telles qu'on les verrait dans le dico ».
      for (final (user, answer, lang) in [
        ('encantadoa', 'encantado/a', 'es'),
        ('buy', 'to buy', 'en'),
        ('to to buy', 'to buy', 'en'),
        ('cafe boisson', 'café (boisson)', 'fr'),
        ('watch', 'to see / watch', 'en'),
        ('riz repas', 'riz / repas', 'fr'),
        ('café ¤boisson¦', 'café (boisson)', 'fr'),
        ('riz ¬ repas', 'riz / repas', 'fr'),
        ('café [boisson]', 'café (boisson)', 'fr'),
        ('be hungry', 'to be hungry', 'en'),
        ('to watch', 'watch', 'en'),
        ('the cat', 'cat', 'en'),
        ('le chat', 'chat', 'fr'),
        ("l'eau", 'eau', 'fr'),
        ('eau', "l'eau", 'fr'),
      ]) {
        expect(typed(user, answer, lang), isFalse, reason: '$user / $answer');
      }
    });

    test('apostrophes, hyphens and spaces must be typed as written', () {
      for (final (user, answer, lang) in [
        ('aujourdhui', "aujourd'hui", 'fr'),
        ('peut etre', 'peut-être', 'fr'),
        ('peutetre', 'peut-être', 'fr'),
        ('안녕히가세요', '안녕히 가세요', 'ko'),
        ('잘 못했어요', '잘못했어요', 'ko'),
        ('now here', 'nowhere', 'en'),
        ('re-sign', 'resign', 'en'),
        ('a=b', 'ab', 'en'),
        ('peutêtre', 'peut－être', 'fr'),
      ]) {
        expect(typed(user, answer, lang), isFalse, reason: '$user / $answer');
      }
    });

    test('a "/" inside an annotation is not a typed variant', () {
      const answer = 'I agree (contrast: I disagree / I do not agree)';
      expect(typed('i do not agree', answer, 'en'), isFalse);
      expect(typed('i agree', answer, 'en'), isTrue);
      expect(AnswerValidator.typedForms('two (and (not) three)'), {'two'});
    });

    test('blank input is wrong even against punctuation-only answers', () {
      expect(typed('  ', 'merci', 'fr'), isFalse);
      expect(typed('?', '?', 'fr'), isFalse);
    });
  });
}
