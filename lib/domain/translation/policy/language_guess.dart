import 'package:twake_chat/domain/translation/entities/translation_language.dart';

class LanguageGuess {
  const LanguageGuess();

  static const minWords = 4;
  static const minHits = 2;

  static const Set<String> _french = {
    'le',
    'la',
    'les',
    'de',
    'des',
    'du',
    'un',
    'une',
    'et',
    'est',
    'pas',
    'que',
    'qui',
    'pour',
    'dans',
    'sur',
    'avec',
    'ce',
    'je',
    'tu',
    'nous',
    'vous',
    'il',
    'elle',
    'on',
    'mais',
    'ou',
    'ça',
    "c'est",
  };

  static const Set<String> _english = {
    'the',
    'a',
    'an',
    'and',
    'is',
    'are',
    'not',
    'that',
    'which',
    'for',
    'in',
    'on',
    'with',
    'this',
    'i',
    'you',
    'we',
    'he',
    'she',
    'it',
    'but',
    'or',
    'to',
    'of',
  };

  static const Set<String> _german = {
    'der',
    'die',
    'das',
    'den',
    'dem',
    'und',
    'ist',
    'sind',
    'nicht',
    'ein',
    'eine',
    'einen',
    'ich',
    'du',
    'er',
    'wir',
    'ihr',
    'mit',
    'zu',
    'von',
    'auf',
    'für',
    'im',
    'dass',
    'aber',
    'oder',
    'auch',
    'noch',
    'wie',
    'bei',
    'uns',
  };

  static const Set<String> _spanish = {
    'el',
    'la',
    'los',
    'las',
    'de',
    'del',
    'al',
    'que',
    'y',
    'en',
    'un',
    'una',
    'es',
    'por',
    'con',
    'no',
    'se',
    'lo',
    'le',
    'para',
    'su',
    'como',
    'pero',
    'más',
    'muy',
    'yo',
    'nosotros',
    'está',
    'son',
    'hay',
    'este',
    'esta',
  };

  static const Set<String> _italian = {
    'il',
    'lo',
    'la',
    'gli',
    'le',
    'di',
    'del',
    'della',
    'che',
    'e',
    'è',
    'un',
    'una',
    'per',
    'con',
    'non',
    'sono',
    'si',
    'mi',
    'ma',
    'come',
    'anche',
    'questo',
    'questa',
    'ho',
    'ha',
    'io',
    'noi',
    'voi',
  };

  static const Map<String, Set<String>> _stopwords = {
    'fr': _french,
    'en': _english,
    'de': _german,
    'es': _spanish,
    'it': _italian,
  };

  static final RegExp _vietnamese = RegExp(
    '[ơưăđạảấầẩẫậắằẳẵặẹẻẽếềểễệỉịọỏốồổỗộớờởỡợụủứừửữựỳỵỷỹ]',
    unicode: true,
  );

  static final RegExp _mongolian = RegExp('[өү]', unicode: true);

  static final RegExp _letter = RegExp(r'\p{L}', unicode: true);

  static final RegExp _cyrillic = RegExp(r'\p{Script=Cyrillic}', unicode: true);

  static final RegExp _link = RegExp(r'https?:\/\/\S+', unicode: true);

  static final RegExp _rightQuote = RegExp('’', unicode: true);

  static final RegExp _latinWord = RegExp(
    r"[\p{Script=Latin}']+",
    unicode: true,
  );

  bool? isLikelyIn(String text, TranslationLanguage language) {
    final guess = _guessLanguage(text);
    if (guess == null) return null;
    return guess == language.languageCode;
  }

  String? _guessLanguage(String text) {
    final lower = text.toLowerCase();
    final letters = _letter
        .allMatches(lower)
        .map((match) => match[0]!)
        .toList();
    final cyrillicCount = letters.where(_cyrillic.hasMatch).length;
    if (letters.isNotEmpty && cyrillicCount * 2 > letters.length) {
      return _mongolian.hasMatch(lower) ? 'mn' : 'ru';
    }
    if (_vietnamese.hasMatch(lower)) return 'vi';
    return _guessByStopwords(lower);
  }

  String? _guessByStopwords(String text) {
    final words = _latinWord
        .allMatches(text.replaceAll(_link, ' ').replaceAll(_rightQuote, "'"))
        .map((match) => match[0]!)
        .toList();
    if (words.length < minWords) return null;
    final ranked =
        _stopwords.entries
            .map(
              (entry) => (entry.key, words.where(entry.value.contains).length),
            )
            .toList()
          ..sort((a, b) => b.$2.compareTo(a.$2));
    final (best, bestHits) = ranked.first;
    if (bestHits < minHits) return null;
    return bestHits > ranked[1].$2 ? best : null;
  }
}
