import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/translation/entities/translation_language.dart';
import 'package:twake_chat/domain/translation/policy/language_guess.dart';

void main() {
  const guess = LanguageGuess();

  const french = 'Je pense que la réunion de demain est pour nous';
  const english = 'I think that the meeting of tomorrow is for you';
  const russian = 'Всем привет, увидимся завтра на встрече?';
  const vietnamese = 'Chúng ta sẽ gặp nhau vào ngày mai nhé';
  const german = 'Ich denke, dass das Treffen morgen für uns ist';
  const spanish = 'Creo que la reunión de mañana es para nosotros';
  const italian = 'Penso che la riunione di domani sia per noi';
  const mongolian = 'Маргааш өглөө бид хурал дээр уулзах уу?';

  void expectCannotTell(String text) {
    for (final language in TranslationLanguage.values) {
      expect(guess.isLikelyIn(text, language), isNull, reason: language.name);
    }
  }

  final messages = <(String, String, TranslationLanguage?)>[
    ('Cyrillic', russian, TranslationLanguage.russian),
    ('Vietnamese', vietnamese, TranslationLanguage.vietnamese),
    ('French', french, TranslationLanguage.french),
    ('English', english, TranslationLanguage.english),
    ('German', german, null),
    ('Spanish', spanish, null),
    ('Italian', italian, null),
    ('Mongolian', mongolian, null),
  ];

  for (final (label, text, own) in messages) {
    group('a $label message', () {
      if (own != null) {
        test('is already in its own language: nothing to translate', () {
          expect(guess.isLikelyIn(text, own), isTrue);
        });
      }

      for (final other in TranslationLanguage.values.where((l) => l != own)) {
        test('is clearly not in the language of ${other.wireName}', () {
          expect(guess.isLikelyIn(text, other), isFalse);
        });
      }
    });
  }

  group('the letters of a script', () {
    test(
      'reads a Russian message of one word as Russian: its script says it',
      () {
        expect(
          guess.isLikelyIn('Спасибо!', TranslationLanguage.russian),
          isTrue,
        );
        expect(
          guess.isLikelyIn('Спасибо!', TranslationLanguage.english),
          isFalse,
        );
      },
    );

    test(
      'reads a few Cyrillic words in an English sentence as English, not Russian',
      () {
        const text = 'We will meet the team of Привет in the office';
        expect(guess.isLikelyIn(text, TranslationLanguage.russian), isFalse);
        expect(guess.isLikelyIn(text, TranslationLanguage.english), isTrue);
      },
    );

    test('reads ơ, ư, ă, đ as Vietnamese, however short', () {
      expect(
        guess.isLikelyIn('Cảm ơn bạn', TranslationLanguage.vietnamese),
        isTrue,
      );
      expect(
        guess.isLikelyIn('Đúng rồi', TranslationLanguage.vietnamese),
        isTrue,
      );
      expect(
        guess.isLikelyIn('Cảm ơn bạn', TranslationLanguage.french),
        isFalse,
      );
    });

    test('reads ө or ү as Mongolian, however short', () {
      expect(
        guess.isLikelyIn('Бүгдэд нь баярлалаа', TranslationLanguage.russian),
        isFalse,
      );
    });

    test(
      'reads Mongolian without ө nor ү as Russian: nothing else tells them apart',
      () {
        expect(
          guess.isLikelyIn('Сайн байна уу', TranslationLanguage.russian),
          isTrue,
        );
      },
    );

    test('never takes the accents of French (é è à ê ç) for Vietnamese', () {
      const text = 'Le café est très bon et ça me plaît à la fenêtre';
      expect(guess.isLikelyIn(text, TranslationLanguage.vietnamese), isFalse);
      expect(guess.isLikelyIn(text, TranslationLanguage.french), isTrue);
    });
  });

  group('the languages of the Latin script, by their common words', () {
    test(
      'needs a clear winner: more common words of one language, two at least',
      () {
        const text = 'Le planning de the sprint est prêt pour lundi';
        expect(guess.isLikelyIn(text, TranslationLanguage.french), isTrue);
      },
    );

    test('tells Spanish from French, though they share de, la, que', () {
      expect(guess.isLikelyIn(spanish, TranslationLanguage.french), isFalse);
    });

    test('cannot tell on a tie', () {
      expectCannotTell('le chat la maison the dog a house');
    });

    test('cannot tell on a single common word', () {
      expectCannotTell('Merci Paul, réunion demain matin au bureau le');
    });
  });

  group('what cannot be told: the Scribe is not asked', () {
    final cases = <(String, String)>[
      ('a message of fewer than four words', 'Merci pour tout'),
      ('a message of fewer than four English words', 'Thanks for that'),
      ('emoji only', '😀 🎉 👍 🔥 🙏'),
      (
        'links only, whatever words their addresses hold',
        'https://the.example/and https://a.example/is https://to.example/of https://le.example/la',
      ),
      ('names and numbers', 'Paul Marie 42 2026 Lyon Paris'),
      ('an empty text', ''),
      ('spaces only', '   '),
    ];

    for (final (name, text) in cases) {
      test(name, () => expectCannotTell(text));
    }
  });

  group('the thresholds of a guess', () {
    test('tells a message of exactly four words', () {
      expect(
        guess.isLikelyIn('Je pense que oui', TranslationLanguage.french),
        isTrue,
      );
    });

    test('cannot tell three words, even two of them common', () {
      expectCannotTell('je sais que');
    });

    test('takes two common words as enough for French', () {
      const text = 'Paul pense que je viendrai demain';
      expect(guess.isLikelyIn(text, TranslationLanguage.french), isTrue);
      expect(guess.isLikelyIn(text, TranslationLanguage.english), isFalse);
    });

    test('takes two common words as enough for English', () {
      const text = 'Paul thinks that you will come tomorrow';
      expect(guess.isLikelyIn(text, TranslationLanguage.english), isTrue);
      expect(guess.isLikelyIn(text, TranslationLanguage.french), isFalse);
    });

    test('reads a single Cyrillic letter as Russian', () {
      expect(guess.isLikelyIn('Я', TranslationLanguage.russian), isTrue);
      expect(guess.isLikelyIn('Я', TranslationLanguage.english), isFalse);
    });

    test('needs more Cyrillic letters than others: half is not Russian', () {
      expect(
        guess.isLikelyIn('Привет friend', TranslationLanguage.russian),
        isNull,
      );
      expect(
        guess.isLikelyIn('Привет friends', TranslationLanguage.russian),
        isNull,
      );
      expect(
        guess.isLikelyIn('Привет frien', TranslationLanguage.russian),
        isTrue,
      );
    });
  });

  group('the messages of a chat', () {
    test('reads a French question as French, not English', () {
      const text = 'Bonjour, est-ce que tu viens ce soir avec nous ?';
      expect(guess.isLikelyIn(text, TranslationLanguage.english), isFalse);
      expect(guess.isLikelyIn(text, TranslationLanguage.french), isTrue);
    });

    test('reads an English question as English', () {
      expect(
        guess.isLikelyIn(
          'Are you coming with us tonight or not?',
          TranslationLanguage.english,
        ),
        isTrue,
      );
    });

    test('reads a Russian question as Russian, not English', () {
      const text = 'Привет, ты придёшь сегодня вечером?';
      expect(guess.isLikelyIn(text, TranslationLanguage.english), isFalse);
      expect(guess.isLikelyIn(text, TranslationLanguage.russian), isTrue);
    });

    test('reads a Vietnamese question as Vietnamese', () {
      expect(
        guess.isLikelyIn(
          'Bạn có đến tối nay không?',
          TranslationLanguage.vietnamese,
        ),
        isTrue,
      );
    });

    test('reads a German question as not English', () {
      expect(
        guess.isLikelyIn(
          'Kommst du heute Abend mit uns ins Kino?',
          TranslationLanguage.english,
        ),
        isFalse,
      );
    });

    test('cannot tell a word, emoji or a link', () {
      expectCannotTell('ok');
      expectCannotTell('👍👍');
      expectCannotTell('https://example.com');
    });
  });
}
