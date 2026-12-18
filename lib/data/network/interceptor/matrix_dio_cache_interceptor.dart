import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:flutter/foundation.dart';
import 'package:matrix/matrix.dart';

class MatrixDioCacheInterceptor extends DioCacheInterceptor {
  MatrixDioCacheInterceptor({required super.options});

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

  // dio_cache_interceptor cannot serialize a stream body.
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
    super.onRequest(options, handler);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    if (!_cacheSupported(response.requestOptions)) {
      handler.next(response);
      return;
    }
    super.onResponse(response, handler);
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
