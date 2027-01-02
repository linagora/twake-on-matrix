import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/network/dio_client.dart';
import 'package:twake_chat/data/network/interceptor/account_request_interceptor.dart';
import 'package:twake_chat/data/network/interceptor/authorization_interceptor.provider.dart';
import 'package:twake_chat/data/network/interceptor/dynamic_url_interceptor.provider.dart';
import 'package:twake_chat/data/network/interceptor/matrix_dio_cache_interceptor.provider.dart';

part 'dio_client.provider.g.dart';

@Riverpod(keepAlive: true)
DioClient tomDioClient(Ref ref) {
  final dio = Dio(
    BaseOptions(
      headers: {
        HttpHeaders.acceptHeader: Headers.jsonContentType,
        HttpHeaders.contentTypeHeader: Headers.jsonContentType,
      },
    ),
  );
  dio.interceptors.addAll([
    AccountRequestInterceptor(
      server: ref.watch(tomServerUrlInterceptorProvider),
      authorization: ref.watch(authorizationInterceptorProvider),
    ),
    if (kDebugMode) LogInterceptor(requestBody: true, responseBody: true),
    ref.watch(memCacheDioInterceptorProvider),
  ]);
  ref.onDispose(dio.close);
  return DioClient(dio);
}
