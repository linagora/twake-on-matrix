sealed class TranslationException implements Exception {
  const TranslationException();
}

final class TranslationNotAllowed extends TranslationException {
  const TranslationNotAllowed();
}
