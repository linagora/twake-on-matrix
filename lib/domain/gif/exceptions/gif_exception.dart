sealed class GifException implements Exception {
  const GifException();
}

final class GifUnavailable extends GifException {
  const GifUnavailable();
}

final class GifDownloadFailed extends GifException {
  const GifDownloadFailed();
}
