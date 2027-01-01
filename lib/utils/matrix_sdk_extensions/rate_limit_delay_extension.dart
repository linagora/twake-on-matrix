import 'package:matrix/matrix.dart';

extension RateLimitDelayExtension on MatrixException {
  /// The wait a rate limit (`M_LIMIT_EXCEEDED`) asked for: the `Retry-After`
  /// header in seconds, else the deprecated `retry_after_ms` of the body.
  /// Null for any other error, or when the server gave none.
  Duration? get rateLimitDelay {
    if (error != MatrixError.M_LIMIT_EXCEEDED) return null;
    final seconds = int.tryParse(
      response?.headers['retry-after']?.trim() ?? '',
    );
    if (seconds != null && seconds >= 0) return Duration(seconds: seconds);
    final millis = retryAfterMs;
    return millis == null || millis < 0 ? null : Duration(milliseconds: millis);
  }
}
