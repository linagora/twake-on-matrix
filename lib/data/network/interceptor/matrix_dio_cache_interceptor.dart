import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:flutter/foundation.dart';
import 'package:matrix/matrix.dart';

class MatrixDioCacheInterceptor extends DioCacheInterceptor {
  MatrixDioCacheInterceptor({required super.options}) : _options = options;

  final CacheOptions _options;

  /// Requests are numbered as they leave; for each cache key, the number of
  /// the newest one that was answered.
  int _requests = 0;
  final Map<String, int> _newestAnswered = {};
  late final String _requestNumber = 'requestNumber#${identityHashCode(this)}';

  final List<String> _uriSupportsCache = [];

  /// Expose URI cache list for testing purposes only
  @visibleForTesting
  List<String> get uriSupportsCacheForTesting => _uriSupportsCache;

  void addUriSupportsCache(List<String> uriSupportsCache) {
    Logs().d(
      'DioCacheCustomInterceptor::setPathSupportsCache() Add uriSupportsCache: $uriSupportsCache',
    );
    for (final uri in uriSupportsCache) {
      if (!_uriSupportsCache.contains(uri)) {
        _uriSupportsCache.add(uri);
      }
    }
    Logs().d(
      'DioCacheCustomInterceptor::setPathSupportsCache() _pathSupportsCache: $_uriSupportsCache',
    );
  }

  bool _cacheSupported(RequestOptions options) {
    return options.responseType != ResponseType.stream &&
        _uriSupportsCache.contains(options.path);
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (!_cacheSupported(options)) {
      handler.next(options);
      return;
    }
    options.extra[_requestNumber] = ++_requests;
    super.onRequest(options, handler);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    if (!_cacheSupported(response.requestOptions)) {
      handler.next(response);
      return;
    }
    if (_isSuperseded(response)) {
      handler.next(response);
      return;
    }
    super.onResponse(response, handler);
  }

  /// Whether a request sent after this one was already answered: its answer is
  /// in the cache and must stay there. An answer read from the cache says
  /// nothing about the order.
  bool _isSuperseded(Response response) {
    final request = response.requestOptions;
    final number = request.extra[_requestNumber];
    if (number is! int || response.extra[CacheResponse.cacheKey] != null) {
      return false;
    }
    final key = (CacheOptions.fromExtra(request) ?? _options).keyBuilder(
      request,
    );
    if (number < (_newestAnswered[key] ?? 0)) return true;
    _newestAnswered[key] = number;
    return false;
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (!_cacheSupported(err.requestOptions)) {
      handler.next(err);
      return;
    }
    super.onError(err, handler);
  }
}
