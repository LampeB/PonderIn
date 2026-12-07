import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_kr/core/utils/answer_validator.dart';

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
    test('the answer with an article is found word by word', () {
      // Whole-string similarity of "le chat" vs "chat" is below the
      // threshold; the per-word pass matches "chat" exactly.
      final r = validate('le chat', ['chat']);
      expect(r.isCorrect, isTrue);
      expect(r.type, ValidationResultType.exact);
      expect(r.matchedWord, 'chat');
    });

    test('a sentence with no matching word stays incorrect', () {
      final r = validate('une grande maison', ['chat']);
      expect(r.isCorrect, isFalse);
    });
    test('a negation around the answer is refused when spoken', () {
      // "pas beau" said for « beau » means the opposite (V1 follow-up).
      for (final (spoken, answer, lang) in [
        ('pas beau', 'beau', 'fr'),
        ('ce n\'est pas beau', 'beau', 'fr'),
        ('ne mange jamais', 'manger', 'fr'),
        ('not happy', 'happy', 'en'),
        ("i don't eat", 'eat', 'en'),
        ("i didn't eat", 'eat', 'en'),
        ("i won't go", 'go', 'en'),
        ('i wasnt happy', 'happy', 'en'),
        ('i don’t eat', 'eat', 'en'),
        ('nobody eats', 'eat', 'en'),
        ('안 좋아요', '좋아요', 'ko'),
        ('좋지 않아요', '좋아요', 'ko'),
        ('좋지않아요', '좋아요', 'ko'),
        ('no bueno', 'bueno', 'es'),
        ('non buono', 'buono', 'it'),
        ('nicht gut', 'gut', 'de'),
        ('pas beau', 'beau', 'pt'),
        ('no grazie', 'grazie', 'it'),
        ('nein danke', 'danke', 'de'),
        ("ce n'est plus delicieux", 'délicieux', 'fr'),
        ("didn't…arrive", 'arrive', 'en'),
        ('not—really happy', 'really happy', 'en'),
        ('안좋아요', '좋아요', 'ko'),
        ('못가요', '가요', 'ko'),
        ('못 가요', '가요', 'ko'),
      ]) {
        final r = validate(spoken, [answer], driving: true, langCode: lang);
        expect(r.isCorrect, isFalse, reason: spoken);
      }
    });

    test('a double negation is not the single one', () {
      final r = validate(
        "i didn't not understand",
        ["i didn't understand"],
        driving: true,
        langCode: 'en',
      );
      expect(r.isCorrect, isFalse);
      expect(
        validate(
          "i didn't understand",
          ["i didn't understand"],
          driving: true,
          langCode: 'en',
        ).isCorrect,
        isTrue,
      );
    });

    test('a negation in an annotation or another variant does not count', () {
      // Each variant is judged alone, without its annotation.
      for (final (spoken, accepted) in [
        ('not three', ['two (and not three)']),
        ('not acceptable', ['unacceptable / not OK']),
        ('not to make a reservation', ['to make a reservation (not cancel)']),
      ]) {
        final r = validate(spoken, accepted, driving: true, langCode: 'en');
        expect(r.isCorrect, isFalse, reason: spoken);
      }
      expect(
        validate(
          'not ok',
          ['unacceptable / not OK'],
          driving: true,
          langCode: 'en',
        ).isCorrect,
        isTrue,
      );
    });

    test('a negation the answer has must be said', () {
      for (final (spoken, answer, lang) in [
        ('lecker', 'nicht lecker', 'de'),
        (
          'i recommend this restaurant',
          'I do not recommend this restaurant',
          'en',
        ),
        ('bon', 'pas bon', 'fr'),
      ]) {
        final r = validate(spoken, [answer], driving: true, langCode: lang);
        expect(r.isCorrect, isFalse, reason: spoken);
      }
      expect(
        validate(
          'nicht',
          ['nicht (Verneinung)'],
          driving: true,
          langCode: 'de',
        ).isCorrect,
        isTrue,
      );
    });

    test('English and Spanish « no » is a negation anywhere', () {
      expect(
        validate(
          'i have no tea',
          ['I have tea'],
          driving: true,
          langCode: 'en',
        ).isCorrect,
        isFalse,
      );
      expect(
        validate(
          'nada muy bien',
          ['no nada muy bien'],
          driving: true,
          langCode: 'es',
        ).isCorrect,
        isFalse,
      );
    });

    test('a glued Korean negation counts anywhere in the sentence', () {
      final r = validate('학교에 안가요', ['학교에 가요'], driving: true, langCode: 'ko');
      expect(r.isCorrect, isFalse);
    });

    test('a "/" inside an annotation is not a variant', () {
      final r = validate(
        'i do not agree',
        ['I agree (contrast: I disagree / I do not agree)'],
        driving: true,
        langCode: 'en',
      );
      expect(r.isCorrect, isFalse);
    });

    test('« n\'importe » is not a negation', () {
      final r = validate("n'importe quel chat", [
        "n'importe quel chat",
      ], driving: true);
      expect(r.isCorrect, isTrue);
    });

    test('a glued Korean greeting is not a negation', () {
      final r = validate('안녕하세요', ['안녕하세요'], driving: true, langCode: 'ko');
      expect(r.isCorrect, isTrue);
    });

    test('a negation only matches a negative accepted answer', () {
      // « pas bon » is a declared variant of « mauvais (au goût) »: it must
      // not open the door to « pas mauvais », its opposite.
      final accepted = ['mauvais (au goût)', 'pas bon'];
      expect(
        validate('pas mauvais', accepted, driving: true).isCorrect,
        isFalse,
      );
      expect(validate('pas bon', accepted, driving: true).isCorrect, isTrue);
      expect(validate('mauvais', accepted, driving: true).isCorrect, isTrue);
    });

    test('a negative answer still matches its own negation', () {
      final r = validate('non pas du tout', ['pas du tout'], driving: true);
      expect(r.isCorrect, isTrue);
    });

    test('only words that cannot change the answer are heard around it', () {
      // Thomas, 7 December 2026 (evening): a whitelist of extra words.
      for (final (spoken, answer, lang) in [
        ("c'est beau", 'beau', 'fr'),
        ('euh une personne', 'personne', 'fr'),
        ('personne personne', 'personne', 'fr'),
        ("s'il vous plaît, un café", 'café', 'fr'),
        ('oui, le chat', 'chat', 'fr'),
        ("it's a cat, please", 'cat', 'en'),
        ('um the station', 'station', 'en'),
        ('por favor, un café', 'café', 'es'),
        ('ähm, bitte die Katze', 'Katze', 'de'),
        ('커피 주세요', '커피', 'ko'),
        ('저기요 커피요', '커피', 'ko'),
        ('일곱 개', '일곱', 'ko'),
        ('두 시간', '둘', 'ko'),
        ('네 네', '네', 'ko'),
        ('안경 주세요', '안경', 'ko'),
        ('연못이요', '연못', 'ko'),
        ('마십니다', '마시다', 'ko'),
        ('커피 좀 주세요', '커피', 'ko'),
        ("un café s'il te plaît", 'café', 'fr'),
        ('빵이요', '빵', 'ko'),
        ('s il vous plaît, un café', 'café', 'fr'),
        ('커피주세요', '커피', 'ko'),
        ('네, 일곱', '일곱', 'ko'),
        ('Um, no, no', 'no', 'en'),
        ('euh, non, pas bon', 'non, pas bon', 'fr'),
        ('주무세요', '자다', 'ko'),
        ('드세요', '먹다', 'ko'),
        ('계세요', '있다', 'ko'),
        ('the shop is open', "the shop's open", 'en'),
        ('물주세요', '물', 'ko'),
        ('to watch', 'to see / watch', 'en'),
        ('encantada', 'encantado/a', 'es'),
        ('non merci', 'non', 'fr'),
        ('no thanks', 'no', 'en'),
        ('sí, gracias', 'sí', 'es'),
        ('sì grazie', 'sì', 'it'),
        ('ja danke', 'ja', 'de'),
        ('네 감사합니다', '네', 'ko'),
        ('이거 사과예요', '사과', 'ko'),
        ('es agua', 'agua', 'es'),
        ('es ist Wasser', 'Wasser', 'de'),
        ('it is a cat', 'cat', 'en'),
        ('voilà le chat', 'chat', 'fr'),
        ('커피좀주세요', '커피', 'ko'),
        ('커피 이에요', '커피', 'ko'),
        ('물 이요', '물', 'ko'),
        ("ce n'est pas bon", 'pas bon', 'fr'),
        ("non, ce n'est pas bon", 'pas bon', 'fr'),
      ]) {
        expect(
          validate(spoken, [answer], driving: true, langCode: lang).isCorrect,
          isTrue,
          reason: spoken,
        );
      }
      for (final (spoken, answer, lang) in [
        ('il est beau', 'beau', 'fr'),
        ('personne travaille', 'personne', 'fr'),
        ('personne sympa', 'personne', 'fr'),
        ('la maison dont je parle', 'maison', 'fr'),
        ('sept et demi', 'sept', 'fr'),
        ('dix sept', 'sept', 'fr'),
        ('trois sur quatre', 'quatre', 'fr'),
        ('seventh', 'seven', 'en'),
        ('two cents', 'two', 'en'),
        ('je bois plus de café', 'café', 'fr'),
        ('커피 빼고요', '커피', 'ko'),
        ('그만 공부해요', '공부하다', 'ko'),
        ('배가 너무 고파요', '배고프다', 'ko'),
        ('네, 살게요', '네', 'ko'),
        ('두 번 반복해요', '둘', 'ko'),
        ('여기', '역', 'ko'),
        ('oui non', 'non', 'fr'),
        ('yes no', 'no', 'en'),
        ('네 아니요', '아니요', 'ko'),
        ('bon soir', 'soir', 'fr'),
        ("m'aider", 'aider', 'fr'),
        ('안먹어요', '안', 'ko'),
        ('가세요', '가', 'ko'),
        ('먹아요', '먹다', 'ko'),
        ('7 %', 'sept', 'fr'),
        ("d'où", 'où', 'fr'),
        ("d'ici", 'ici', 'fr'),
        ('de là-bas', 'là-bas', 'fr'),
        ('a', 'encantado/a', 'es'),
        ('malo bueno', 'malo (de sabor)', 'es'),
        ('bueno malo', 'malo (de sabor)', 'es'),
        ('de où', 'où', 'fr'),
        ("ce n'est beau", 'beau', 'fr'),
        ('it cat', 'cat', 'en'),
        ('vous café', 'café', 'fr'),
      ]) {
        expect(
          validate(spoken, [answer], driving: true, langCode: lang).isCorrect,
          isFalse,
          reason: spoken,
        );
      }
    });
  });

  test('more than twelve extra words is not an answer', () {
    bool said(int hesitations) => validate(
      '${List.filled(hesitations, 'euh').join(' ')} chat',
      ['chat'],
      driving: true,
    ).isCorrect;
    expect(said(12), isTrue);
    expect(said(13), isFalse);
    final noise = List.filled(60, 'deux cent vingt et un je crois').join(' ');
    expect(
      validate(noise, ['deux cent vingt et un'], driving: true).isCorrect,
      isFalse,
    );
  });

  group('spoken answers: every expected word must be heard', () {
    // Thomas, 7 December 2026: « accepter les approximations mais vérifier
    // que dans l'ensemble ce soit proche, s'il manque un mot complet ça fait
    // beaucoup ».
    bool said(String spoken, List<String> accepted, String lang) =>
        validate(spoken, accepted, driving: true, langCode: lang).isCorrect;

    test('a missing word is a wrong answer', () {
      for (final (spoken, answer, lang) in [
        ("s'il plaît", "s'il vous plaît", 'fr'),
        ('merci', 'merci beaucoup', 'fr'),
        ('bonne', 'bonne nuit', 'fr'),
        ('understand', 'I do not understand', 'en'),
        ('가세요', '안녕히 가세요', 'ko'),
      ]) {
        expect(said(spoken, [answer], lang), isFalse, reason: spoken);
      }
    });

    test('approximate words, spacing and contractions still pass', () {
      for (final (spoken, answer, lang) in [
        ('sil vous plais', "s'il vous plaît", 'fr'),
        ('aujourd hui', "aujourd'hui", 'fr'),
        ("c'est pas bon", "ce n'est pas bon", 'fr'),
        ('i do not understand', "I don't understand", 'en'),
        ('i dont understand', 'I do not understand', 'en'),
        ('안녕히가세요', '안녕히 가세요', 'ko'),
        ('안녕히 가세요', '안녕히가세요', 'ko'),
        ('안 가요', '안가요', 'ko'),
        ('안가요', '안 가요', 'ko'),
        ('아니오', '아니요', 'ko'),
        ('peut être', 'peut-être', 'fr'),
        ('non-remboursable', 'non remboursable', 'fr'),
        ('you are welcome', "you're welcome", 'en'),
        ('how are you', "how're you", 'en'),
        ('i am sure', "I'm sure", 'en'),
        ('nice too meet you', 'nice to meet you', 'en'),
        ('too buy', 'to buy', 'en'),
        ('dix sept', 'dix-sept', 'fr'),
        ("j'ai pas faim", "je n'ai pas faim", 'fr'),
        ('c est pas bon', "ce n'est pas bon", 'fr'),
        ('youre welcome', "you're welcome", 'en'),
        ('im fine', "I'm fine", 'en'),
        ('we were there', 'we were there', 'en'),
        ('where is the station', "where's the station", 'en'),
        ('i had already seen him', "I'd already seen him", 'en'),
        ('she has already eaten', "she's already eaten", 'en'),
        ('마라탕 먹어요', '마라탕 먹어요', 'ko'),
        ('네 네', '네', 'ko'),
        ('네네', '네', 'ko'),
        ('quatre-vingt-dix-sept', 'quatre-vingt-dix-sept', 'fr'),
        ('einundzwanzig', 'einundzwanzig', 'de'),
        ("it's cold", 'it is cold', 'en'),
        ("what's your name", 'what is your name', 'en'),
        ('7', '일곱', 'ko'),
        ('두 개', '둘', 'ko'),
        ('17', 'diecisiete', 'es'),
        ('40', 'cuarenta', 'es'),
        ('vingt et un', 'vingt et un', 'fr'),
        ('quatre-vingt-dix-sept', 'quatre vingt dix sept', 'fr'),
        ('cent deux', '102', 'fr'),
        ('ont a faim', 'on a faim', 'fr'),
        ('non-stop', 'non-stop', 'en'),
        ('일곱개', '일곱', 'ko'),
        ('7시예요', '일곱', 'ko'),
        ('2개', '둘', 'ko'),
        ('하나만', '하나', 'ko'),
        ('둘이', '둘', 'ko'),
        ('맛있어요', '맛있다', 'ko'),
        ('마셔요', '마시다', 'ko'),
        ('만듭니다', '만들다', 'ko'),
        ('만드세요', '만들다', 'ko'),
        ('두 컵이요', '둘', 'ko'),
        ('안주를 주세요', '안주', 'ko'),
        ('공부를 해요', '공부하다', 'ko'),
        ('배가 고파요', '배고프다', 'ko'),
        ('두 접시 주세요', '둘', 'ko'),
        ('네 인분이요', '넷', 'ko'),
        ('사과뿐이에요', '사과', 'ko'),
        ('선생님이세요', '선생님', 'ko'),
        ('hm personne', 'personne', 'fr'),
        ('personne euh', 'personne', 'fr'),
        ('둘씩', '둘', 'ko'),
        ('두 시간', '둘', 'ko'),
        ('한 시간이요', '하나', 'ko'),
        ('두 개씩', '둘', 'ko'),
        ('입으세요', '입다', 'ko'),
        ('hmm personne', 'personne', 'fr'),
        ('가세요', '가다', 'ko'),
        ('읽으세요', '읽다', 'ko'),
        ('공부해주세요', '공부하다', 'ko'),
        ('공부도 해요', '공부하다', 'ko'),
        ('두 주', '둘', 'ko'),
        ('euh personne', 'personne', 'fr'),
        ('oui personne', 'personne', 'fr'),
        ('personne personne', 'personne', 'fr'),
        ('도와주세요', '돕다', 'ko'),
        ('두 사람', '둘', 'ko'),
        ('네 달', '넷', 'ko'),
        ('personne', 'personne', 'fr'),
        ('네 개', '넷', 'ko'),
        ('twenty-six', 'twenty-six', 'en'),
        ('와요', '오다', 'ko'),
        ('봐요', '보다', 'ko'),
        ('들어요', '듣다', 'ko'),
        ('걸어요', '걷다', 'ko'),
        ('도와요', '돕다', 'ko'),
        ('내려요', '내리다', 'ko'),
        ('바빠요', '바쁘다', 'ko'),
        ('배고파요', '배고프다', 'ko'),
        ('갑니다', '가다', 'ko'),
        ('살아요', '살다', 'ko'),
        ('공부 해요', '공부하다', 'ko'),
        ('공부해요', '공부하다', 'ko'),
        ('your welcome', "you're welcome", 'en'),
        ('deux cent vingt et un', '221', 'fr'),
        ('2 000', '2000', 'fr'),
        ('아냐', '아냐', 'ko'),
        ("l'eau", "l'eau", 'fr'),
        ('a l ecole', "à l'école", 'fr'),
        ('it costs 2,000 dollars', 'it costs 2000 dollars', 'en'),
        ('2.000', '2000', 'de'),
        ('221', 'deux cent vingt et un', 'fr'),
        ('1,5 kg', '1,5 kg', 'fr'),
        ("d'accord", "d'accord", 'fr'),
        ('d accord', "d'accord", 'fr'),
        ("je t'aime", "je t'aime", 'fr'),
        ("let's go", 'let us go', 'en'),
        ('let us go', "let's go", 'en'),
        ('10', '열', 'ko'),
        ('ce lever', 'se lever', 'fr'),
        ('ils mange', 'il mange', 'fr'),
        ('je vous an prie', 'je vous en prie', 'fr'),
        ('dreihundert', 'dreihundert', 'de'),
        ("j'ai plus faim", "je n'ai plus faim", 'fr'),
        ("where's the station", 'where is the station', 'en'),
        ('180', 'cent quatre-vingts', 'fr'),
        ("je n'ai pas faim", "je n'ai pas faim", 'fr'),
        ('two two', 'two', 'en'),
        ('7', 'sept', 'fr'),
        ('7 chats', 'sept chats', 'fr'),
        ('17', 'dix-sept', 'fr'),
        ('dix sept', 'dix-sept', 'fr'),
        ('quatre vingt', 'quatre-vingts', 'fr'),
        ('une', 'un', 'fr'),
        ('its cold', "it's cold", 'en'),
        ('whats your name', "what's your name", 'en'),
        ('the shop is open', "the shop's open", 'en'),
        ('someone is waiting', "someone's waiting", 'en'),
        ('excusez-mois', 'excusez-moi', 'fr'),
        ('정말 안타까워요', '정말 안타까워요', 'ko'),
        ('n importe quoi', "n'importe quoi", 'fr'),
      ]) {
        expect(said(spoken, [answer], lang), isTrue, reason: spoken);
      }
    });

    test('an added negation is refused, a repeated « no » is not', () {
      for (final (spoken, answer, lang) in [
        ('pas non remboursable', 'non remboursable', 'fr'),
        ('non bon', 'bon', 'fr'),
        ('il n\'y a personne', 'personne', 'fr'),
        ('안 안가요', '안 가요', 'ko'),
        ('안안가요', '안가요', 'ko'),
        ('학교에 안가요', '학교에 가요', 'ko'),
        ('i do not want no tea', 'I do not want tea', 'en'),
        ('not able', 'notable', 'en'),
        ('고기 안먹어요', '고기', 'ko'),
        ('가요 안가요', '가요', 'ko'),
      ]) {
        expect(said(spoken, [answer], lang), isFalse, reason: spoken);
      }
      for (final (spoken, answer, lang) in [
        ('No, no', 'no', 'en'),
        ('non non', 'non', 'fr'),
        ('non, pas bon', 'pas bon', 'fr'),
        ('une personne', 'personne', 'fr'),
        ('plus grand', 'plus grand', 'fr'),
        ('non remboursable', 'non remboursable', 'fr'),
        ('No, I have no idea', 'I have no idea', 'en'),
      ]) {
        expect(said(spoken, [answer], lang), isTrue, reason: spoken);
      }
    });

    test('a short word cannot hide in a longer one', () {
      for (final (spoken, answer, lang) in [
        ('rien', 'de rien', 'fr'),
        ('vous plaît', "s'il vous plaît", 'fr'),
        ('pomme terre', 'pomme de terre', 'fr'),
        ('terre de pomme', 'pomme de terre', 'fr'),
        ('revoir', 'au revoir', 'fr'),
        ('bientôt', 'à bientôt', 'fr'),
        ('help', 'to help', 'en'),
        ('drink', 'to drink', 'en'),
        ('nice meet you', 'nice to meet you', 'en'),
        ('morning', 'good morning', 'en'),
        ('to hungry', 'to be hungry', 'en'),
        ('night good', 'good night', 'en'),
        ('understand', 'I understand', 'en'),
        ('bonjour', 'ne', 'fr'),
        ('dix-sept', 'sept', 'fr'),
        ('après-demain', 'demain', 'fr'),
        ('grand-mère', 'mère', 'fr'),
        ('twenty-one', 'one', 'en'),
        ('dix', 'dix-sept', 'fr'),
        ('dix-sept', 'dix', 'fr'),
        ('soixante', 'soixante-dix', 'fr'),
        ('excusez', 'excusez-moi', 'fr'),
        ('grand-père', 'grand-mère', 'fr'),
        ('S-Bahn', 'U-Bahn', 'de'),
        ('dix sept', 'sept', 'fr'),
        ('understands', 'I understand', 'en'),
        ('instants', "à l'instant", 'fr'),
        ('버스 안타요', '버스', 'ko'),
        ('물 안마셔요', '물', 'ko'),
        ('오늘은 안아파요', '오늘은', 'ko'),
        ('들어가지 마십시오', '들어가세요', 'ko'),
        ("j'ai vu personne", "j'ai vu", 'fr'),
        ('personne est d\'accord', "d'accord", 'fr'),
        ('ni bonjour ni merci', 'merci', 'fr'),
        ("je t'aime plus", "je t'aime", 'fr'),
        ("j'en veux plus", "j'en veux", 'fr'),
        ('personne me répond', 'personne', 'fr'),
        ('il est guère content', 'il est content', 'fr'),
        ('I hardly like it', 'I like it', 'en'),
        ('it isn t good', 'it is good', 'en'),
        ('I can t swim', 'I can swim', 'en'),
        ('I won t go', 'I will go', 'en'),
        ('13', 'trois', 'fr'),
        ("j'ai 12 ans", "j'ai deux ans", 'fr'),
        ('sept 10', 'sept', 'fr'),
        ('커피 마시지 마요', '커피', 'ko'),
        ('오늘은 안기다려요', '오늘은', 'ko'),
        ('맛없어요', '맛있어요', 'ko'),
        ('열 하나', '하나', 'ko'),
        ('열일곱', '일곱', 'ko'),
        ('백만', '백', 'ko'),
        ('treinta y uno', 'uno', 'es'),
        ('quatre-vingt sept', 'sept', 'fr'),
        ('two million', 'two', 'en'),
        ('seventy', 'seven', 'en'),
        ('cinquante', 'cinq', 'fr'),
        ('the top buy', 'to buy', 'en'),
        ('one time', 'on time', 'en'),
        ('a car', 'a cat', 'en'),
        ('안녕히 가세요', '안녕히 계세요', 'ko'),
        ('불 마셔요', '물 마셔요', 'ko'),
        ('je peux venir', 'je ne peux venir', 'fr'),
        ('débranchez-le', 'branchez-le', 'fr'),
        ('unlimited-access', 'limited access', 'en'),
        ('12345', '1234', 'fr'),
        ('zweiundzwanzig', 'einundzwanzig', 'de'),
        ('학교에 안다녀요', '학교에 다녀요', 'ko'),
        ('un deux', 'trois', 'fr'),
        ('un un', 'deux', 'fr'),
        ('one two', 'three', 'en'),
        ('하나 둘', '셋', 'ko'),
        ('sept dix', 'dix-sept', 'fr'),
        ('deux et quatre', 'six', 'fr'),
        ('칠', '일곱', 'ko'),
        ('일', '하나', 'ko'),
        ('seven', 'sept', 'fr'),
        ('4', '네', 'ko'),
        ('넷', '네', 'ko'),
        ('1', '일', 'ko'),
        ('personne parle', 'parle', 'fr'),
        ('non-dairy milk', 'milk', 'en'),
        ("j'ai plus d'eau", 'eau', 'fr'),
        ("y a plus d'eau", 'eau', 'fr'),
        ('seven and a half', 'seven', 'en'),
        ('21.5', 'twenty-one', 'en'),
        ('커피 말고 물', '커피', 'ko'),
        ('백만', '백', 'ko'),
        ('맛없어요', '맛있다', 'ko'),
        ('안 마셔요', '마시다', 'ko'),
        ('살습니다', '살다', 'ko'),
        ('배가 안 고파요', '배고프다', 'ko'),
        ('밀어요', '믿다', 'ko'),
        ('one point five', 'five', 'en'),
        ('trois quarts', 'trois', 'fr'),
        ('y a personne', 'personne', 'fr'),
        ("j'ai vu personne", 'personne', 'fr'),
        ('네 개', '네', 'ko'),
        ('un tiers', 'un', 'fr'),
        ('un virgule cinq', 'cinq', 'fr'),
        ('커피는 말고요', '커피', 'ko'),
        ('커피 아녜요', '커피', 'ko'),
        ('네, 알겠습니다', '넷', 'ko'),
        ('네, 살게요', '넷', 'ko'),
        ('y a personne ici', 'personne', 'fr'),
        ("j'ai vu personne hier", 'personne', 'fr'),
        ('two fifths', 'two', 'en'),
        ('three fourths', 'three', 'en'),
        ('trois sur quatre', 'trois', 'fr'),
        ('버스에서 안내려요', '버스', 'ko'),
        ('공부를 안 해요', '공부하다', 'ko'),
        ('personne travaille', 'personne', 'fr'),
        ('personne bouge', 'personne', 'fr'),
        ('trois sur quatre', 'quatre', 'fr'),
        ('두 시간 반', '둘', 'ko'),
        ('eighth', 'eight', 'en'),
        ('seventh', 'seven', 'en'),
        ('2e', 'deux', 'fr'),
        ('4ème', 'quatre', 'fr'),
        ('le 3e', 'trois', 'fr'),
        ('2nd', 'two', 'en'),
        ('twenty-seventh', 'twenty-seven', 'en'),
        ('personne euh vient', 'personne', 'fr'),
        ('coffee? nope.', 'coffee', 'en'),
        ('café ? nan.', 'café', 'fr'),
        ('negative seven', 'seven', 'en'),
        ('가지 마', '가다', 'ko'),
        ('가지 마세요', '가다', 'ko'),
        ('네 인분이요', '네', 'ko'),
        ('빵을 삽니다', '살다', 'ko'),
        ('personne de dispo', 'personne', 'fr'),
        ('personne pour l\'instant', 'personne', 'fr'),
        ('일곱 번째', '일곱', 'ko'),
        ('네 번째요', '네', 'ko'),
        ('deux heures et demie', 'deux', 'fr'),
        ('three out of four', 'four', 'en'),
        ('three out of four', 'three', 'en'),
        ('그만 공부해요', '공부하다', 'ko'),
        ('커피 안주나요', '커피', 'ko'),
        ('the seventh', 'seven', 'en'),
        ('quatrième', 'quatre', 'fr'),
        ('다섯 번째', '다섯', 'ko'),
        ('커피 안주세요', '커피', 'ko'),
        ('커피 빼고요', '커피', 'ko'),
        ('공부를 그만 해요', '공부하다', 'ko'),
        ('책을 사세요', '살다', 'ko'),
        ("j'ai plus mon téléphone portable", 'téléphone portable', 'fr'),
        ('1.5', 'five', 'en'),
        ('nondairy milk', 'milk', 'en'),
        ('un quart', 'un', 'fr'),
        ('sept et quart', 'sept', 'fr'),
        ('못 와요', '오다', 'ko'),
        ('seven and a quarter', 'seven', 'en'),
        ('siete y media', 'siete', 'es'),
        (
          "je peux plus croire que c'est vrai",
          "je peux croire que c'est vrai",
          'fr',
        ),
        ('je travaille plus du tout', 'je travaille', 'fr'),
        ('sept virgule cinq', 'sept', 'fr'),
        ('sept et demi', 'sept', 'fr'),
        ('one point five', 'one', 'en'),
        ('je peux plus venir parce que je suis malade', 'venir', 'fr'),
        ('il y a plus de café parce que j\'ai tout bu', 'café', 'fr'),
        ('je fume plus depuis que j\'ai arrêté', 'je fume', 'fr'),
        ('커피가 아닌데요', '커피', 'ko'),
        ('je ne peux venir sans toi', 'je peux venir sans toi', 'fr'),
        ('le matin personne vient', 'vient', 'fr'),
        ('7,5', 'sept', 'fr'),
        ('1,500', '1,5', 'de'),
        ('1.5', 'one', 'en'),
        ('1,5', '15', 'fr'),
        ('안아 주세요', '안', 'ko'),
        ('non refundable', 'refundable', 'en'),
        ('-1', 'one', 'en'),
        ('−5 degrés', '5 degrés', 'fr'),
        ('moins sept', 'sept', 'fr'),
        ('minus one', 'one', 'en'),
        ('15 kg', '1,5 kg', 'fr'),
        ('four twenty', 'eighty', 'en'),
        ('sixty fifteen', 'seventy-five', 'en'),
        ('one a half', 'one and a half', 'en'),
        ("j'ai vu personne hier", "j'ai vu", 'fr'),
        ('il y a personne ici', 'il y a', 'fr'),
        ("j'habite plus à Paris", "j'habite à Paris", 'fr'),
        ('accord', "d'accord", 'fr'),
        ("j'aime", "je t'aime", 'fr'),
        ('let is go', "let's go", 'en'),
        ('zweihundert', 'dreihundert', 'de'),
        ('dreitausend', 'zweitausend', 'de'),
        ('trentadue', 'trentatre', 'it'),
        ('je peux plus venir', 'je peux venir', 'fr'),
        ('je peux venir sans toi', 'je ne peux venir sans toi', 'fr'),
        ('one hundred and one', 'one hundred', 'en'),
        ('124', 'cent quatre-vingts', 'fr'),
        ('sept', 'seven', 'en'),
        ('네 네', '여덟', 'ko'),
        ('personne parle français', 'parle français', 'fr'),
      ]) {
        expect(said(spoken, [answer], lang), isFalse, reason: spoken);
      }
    });

    test('a prefix that reverses the word is refused', () {
      for (final (spoken, answer, lang) in [
        ('impossible', 'possible', 'fr'),
        ('possible', 'impossible', 'fr'),
        ('inconnu', 'connu', 'fr'),
        ('malheureux', 'heureux', 'fr'),
        ('unhappy', 'happy', 'en'),
        ('unknown', 'known', 'en'),
        ('impossibles', 'possible', 'fr'),
        ('possibles', 'impossible', 'fr'),
        ('impolie', 'poli', 'fr'),
        ('anormal', 'normal', 'fr'),
        ('défaire', 'faire', 'fr'),
        ('mécontent', 'content', 'fr'),
        ('misunderstand', 'understand', 'en'),
        ('inintéressant', 'intéressant', 'fr'),
        ('불가능해요', '가능해요', 'ko'),
        ('비정상', '정상', 'ko'),
        ('무관심', '관심', 'ko'),
        ('sans sucre', 'sucre', 'fr'),
        ('without sugar', 'sugar', 'en'),
      ]) {
        expect(said(spoken, [answer], lang), isFalse, reason: spoken);
      }
    });

    test('Korean: only a particle may follow the word, no hidden negation', () {
      for (final (spoken, answer) in [
        ('사과나무', '사과'),
        ('책상', '책'),
        ('잘못', '잘'),
        ('잘못했어요', '잘했어요'),
        ('가지 마세요', '가세요'),
        ('가지마세요', '가세요'),
      ]) {
        expect(said(spoken, [answer], 'ko'), isFalse, reason: spoken);
      }
      for (final (spoken, answer) in [
        ('사과를', '사과'),
        ('사과예요', '사과'),
        ('사과입니다', '사과'),
        ('물이요', '물'),
        ('학교에서요', '학교'),
        ('학교에서', '학교'),
        ('가지 마세요', '가지 마세요'),
        ('잘못했어요', '잘못했어요'),
      ]) {
        expect(said(spoken, [answer], 'ko'), isTrue, reason: spoken);
      }
    });

    test('the verdict does not hang on the tolerance step', () {
      final previous = AnswerValidator.drivingThreshold;
      try {
        for (final step in [0.55, 0.75, 0.85]) {
          AnswerValidator.drivingThreshold = step;
          expect(
            validate(
              'too buy',
              ['to buy'],
              driving: true,
              langCode: 'en',
            ).isCorrect,
            isTrue,
            reason: 'too buy at $step',
          );
          for (final (spoken, answer, lang) in [
            ('사과', '사과나무', 'ko'),
            ('책', '책상', 'ko'),
            ('dix-sept', 'sept', 'fr'),
            ('the top buy', 'to buy', 'en'),
            ('achtzig', 'acht', 'de'),
          ]) {
            expect(
              validate(
                spoken,
                [answer],
                driving: true,
                langCode: lang,
              ).isCorrect,
              isFalse,
              reason: '$spoken at $step',
            );
          }
        }
      } finally {
        AnswerValidator.drivingThreshold = previous;
      }
    });

    test('a reversed word is not "almost right" at Strict either', () {
      final previous = AnswerValidator.drivingThreshold;
      try {
        AnswerValidator.drivingThreshold = 0.85;
        expect(
          validate('unhappy', ['happy'], driving: true, langCode: 'en').score,
          0,
        );
      } finally {
        AnswerValidator.drivingThreshold = previous;
      }
    });

    test('a long run of nested parentheses is stripped in one pass', () {
      final nested = '${'(' * 5000}x${')' * 5000} chat';
      expect(AnswerValidator.stripAnnotations(nested), 'chat');
      expect(AnswerValidator.stripAnnotations('two (and (not) three)'), 'two');
      // An unclosed parenthesis is text, not an annotation.
      expect(
        AnswerValidator.stripAnnotations('café (au lait'),
        'café (au lait',
      );
    });

    test('every number word has a value', () {
      expect(AnswerValidator.numberWordsWithoutValue, isEmpty);
    });

    test('a long run of Korean particles is graded at once', () {
      final watch = Stopwatch()..start();
      expect(
        validate(
          '사과${'이랑' * 640}',
          ['사과'],
          driving: true,
          langCode: 'ko',
        ).isCorrect,
        isTrue,
      );
      expect(watch.elapsedMilliseconds, lessThan(2000));
    });

    test('a word close to an intensifier is not a negation', () {
      expect(
        validate('intéressante', ['intéressant'], driving: true).isCorrect,
        isTrue,
      );
    });

    test('a negation-only miss is not "almost right"', () {
      expect(validate('pas beau', ['beau'], driving: true).score, 0);
      expect(
        validate(
          'not a good idea',
          ['a good idea', 'a nice idea'],
          driving: true,
          langCode: 'en',
        ).score,
        0,
      );
      for (final (spoken, answer, lang) in [
        ('impossible', 'possible', 'fr'),
        ('unhappy', 'happy', 'en'),
        ('not good idea', 'a good idea', 'en'),
        ('안좋아요', '좋아요', 'ko'),
        ('unfit', 'fit', 'en'),
      ]) {
        expect(
          validate(spoken, [answer], driving: true, langCode: lang).score,
          0,
          reason: spoken,
        );
      }
      expect(
        validate("s'il plaît", ["s'il vous plaît"], driving: true).score,
        greaterThan(0.55),
      );
    });
  });

  group('Korean particle passes (STT appends particles)', () {
    test('prefix pass: transcript = answer + particle → exact', () {
      // User said 사과, STT transcribed 사과를 (object particle appended).
      final r = validate('사과를', ['사과']);
      expect(r.isCorrect, isTrue);
      expect(r.type, ValidationResultType.exact);
      expect(r.score, 1.0);
      expect(r.matchedWord, '사과');
    });

    test(
      'trailing-strip pass: single-char answer + particle → exact '
      '(prefix pass requires ≥ 2 chars, so this exercises the strip loop)',
      () {
        // 물 (water) + 을 → prefix check is skipped (answer < 2 chars), the
        // 1-char strip re-score finds the exact match.
        final r = validate('물을', ['물']);
        expect(r.isCorrect, isTrue);
        expect(r.score, 1.0);
        expect(r.matchedWord, '물');
      },
    );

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
          ('chat', 'est', 0.0),
          ('est', 'chat', 0.0),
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

  group('annotated answers (field bug 2026-07-09)', () {
    // "café" spoken against stored answer "café (boisson)" was rejected
    // dozens of times in one hands-free session — the parenthetical is a
    // disambiguation note, never part of the spoken/typed answer.
    test('spoken form matches an annotated accepted answer exactly', () {
      final r = validate('café', ['café (boisson)']);
      expect(r.isCorrect, isTrue);
      expect(r.type, ValidationResultType.exact);
    });

    test('an annotation said aloud is an extra word', () {
      final r = validate('café (boisson)', ['café (boisson)']);
      expect(r.isCorrect, isFalse);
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
      expect(score('고얀이'), allOf(greaterThan(0.55), lessThan(0.75)));
      expect(score('고양'), allOf(greaterThan(0.75), lessThan(0.85)));
    });

    test('drivingThreshold is tunable: a 0.78 near-miss flips with it', () {
      // "Restourant" vs "restaurant" ≈ 0.78 — accepted at the default
      // (0.75), rejected once the user picks Strict (0.85).
      final prev = AnswerValidator.drivingThreshold;
      try {
        AnswerValidator.drivingThreshold = 0.75;
        expect(
          validate('Restourant', ['restaurant'], driving: true).isCorrect,
          isTrue,
        );
        AnswerValidator.drivingThreshold = 0.85;
        expect(
          validate('Restourant', ['restaurant'], driving: true).isCorrect,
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
      // « j' » reads « je »: a missing « je » is a missing word.
      expect(validate('aime', ["j'aime"], driving: true).isCorrect, isFalse);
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
        ('enchanté', 'enchanté(e)', 'fr'),
        ('enchantée', 'enchanté(e)', 'fr'),
        ('encantada', 'encantado/a', 'es'),
        ('encantado/a', 'encantado/a', 'es'),
        ('to watch', 'to see / watch', 'en'),
        ('to buy', 'to buy', 'en'),
        ('toward', 'to / toward (destination, time)', 'en'),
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
        ('be hungry', 'to be hungry', 'en'),
        ('to watch', 'watch', 'en'),
        ('the cat', 'cat', 'en'),
        ('le chat', 'chat', 'fr'),
        ("l'eau", 'eau', 'fr'),
        ('eau', "l'eau", 'fr'),
        ('café (boisson)', 'café (boisson)', 'fr'),
        ('riz / repas', 'riz / repas', 'fr'),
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
