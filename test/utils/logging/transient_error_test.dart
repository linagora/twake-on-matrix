import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/logging/transient_error.dart';

DioException _dio(DioExceptionType type, {Object? error, int? status}) =>
    DioException(
      requestOptions: RequestOptions(path: '/x'),
      type: type,
      error: error,
      response: status == null
          ? null
          : Response(
              requestOptions: RequestOptions(path: '/x'),
              statusCode: status,
            ),
    );

MatrixException _matrix(int status) =>
    MatrixException(http.Response('{"errcode":"M_UNKNOWN"}', status));

void main() {
  final transient = <String, Object>{
    'SocketException': const SocketException('offline'),
    'HandshakeException': const HandshakeException('tls'),
    'HttpException': const HttpException('Connection closed'),
    'http.ClientException': http.ClientException('offline'),
    'TimeoutException': TimeoutException('slow'),
    'SyncConnectionException': SyncConnectionException(
      const HandshakeException('tls'),
    ),
    'OSError bad file descriptor': const OSError('x', 9),
    'MatrixException 503': _matrix(503),
    'MatrixException 429': _matrix(429),
    'Dio connectionError': _dio(DioExceptionType.connectionError),
    'Dio connectionTimeout': _dio(DioExceptionType.connectionTimeout),
    'Dio receiveTimeout': _dio(DioExceptionType.receiveTimeout),
    'Dio sendTimeout': _dio(DioExceptionType.sendTimeout),
    'Dio unknown wrapping SocketException': _dio(
      DioExceptionType.unknown,
      error: const SocketException('offline'),
    ),
    'Dio badResponse 502': _dio(DioExceptionType.badResponse, status: 502),
    'FCM token IOException': PlatformException(
      code: 'fcm_get_token_failed',
      details: {'exceptionType': 'java.io.IOException'},
    ),
    'SDK non-JSON error page': Exception('http error response'),
  };
  final bugs = <String, Object>{
    'StateError': StateError('bug'),
    'FormatException': const FormatException('bad'),
    'MatrixException 400': _matrix(400),
    'MatrixException 401': _matrix(401),
    'MatrixException 404': _matrix(404),
    'Dio badResponse 404': _dio(DioExceptionType.badResponse, status: 404),
    'OSError unknown errno': const OSError('x', 2),
    'PlatformException Error 2003': PlatformException(code: 'Error 2003'),
    'plain Exception': Exception('other'),
  };

  group('a network or server-down failure is transient', () {
    transient.forEach((name, error) {
      test(name, () => expect(isTransientNetworkError(error), isTrue));
    });
  });

  group('a bug or a definitive answer is not transient', () {
    bugs.forEach((name, error) {
      test(name, () => expect(isTransientNetworkError(error), isFalse));
    });
  });
}
