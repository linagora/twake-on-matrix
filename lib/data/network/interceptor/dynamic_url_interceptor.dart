import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

class DynamicUrlInterceptors extends InterceptorsWrapper {
  final ValueNotifier<String?> _baseUrl = ValueNotifier(null);

  void changeBaseUrl(String? url) {
    _baseUrl.value = url;
  }

  String? get baseUrl => _baseUrl.value;

  ValueListenable<String?> get baseUrlListenable => _baseUrl;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final baseUrl = _baseUrl.value;
    if (baseUrl != null) {
      options.baseUrl = baseUrl;
    } else if (options.baseUrl.isEmpty && !Uri.parse(options.path).hasScheme) {
      // Without a ToM server the request has no host: Dio would fail inside
      // Uri with an error that says nothing about the cause.
      return handler.reject(
        DioException(
          requestOptions: options,
          error: 'No ToM server is configured for this account',
        ),
      );
    }
    super.onRequest(options, handler);
  }
}
