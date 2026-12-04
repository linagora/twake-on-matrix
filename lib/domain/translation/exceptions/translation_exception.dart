sealed class TranslationException implements Exception {
  const TranslationException();
}

final class TranslationNotAllowed extends TranslationException {
  const TranslationNotAllowed();
}

final class TranslationSignInRequired extends TranslationException {
  const TranslationSignInRequired();
}

final class AutoTranslateSaveFailed extends TranslationException {
  const AutoTranslateSaveFailed();
}
