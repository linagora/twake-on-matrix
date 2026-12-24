import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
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

Map<String, Object> _transientFailures() => {
  'SocketException': const SocketException('offline'),
  'HandshakeException': const HandshakeException('tls'),
  'HttpException': const HttpException('Connection closed'),
  'HandshakeException, connection cut': const HandshakeException(
    'Connection terminated during handshake',
  ),
  'http.ClientException': http.ClientException('offline'),
  'TimeoutException': TimeoutException('slow'),
  'SyncConnectionException': SyncConnectionException(
    const HandshakeException('tls'),
  ),
  'OSError connection refused': const OSError('x', 111),
  'MatrixException 503': _matrix(503),
  'MatrixException 429': _matrix(429),
  'MatrixException rate limited, without response': _sdkMatrix(
    'M_LIMIT_EXCEEDED',
  ),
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
    message: 'SERVICE_NOT_AVAILABLE',
    details: {
      'exceptionType': 'java.io.IOException',
      'message': 'SERVICE_NOT_AVAILABLE',
    },
  ),
  'HttpExceptionWithStatus 503': const HttpExceptionWithStatus(503, 'x'),
  'SDK non-JSON error page': Exception('http error response'),
};

MatrixException _sdkMatrix(String errcode) =>
    MatrixException.fromJson({'errcode': errcode});

const _unverified =
    'CERTIFICATE_VERIFY_FAILED: unable to get local issuer certificate';

const _rejected = HandshakeException(
  'Handshake error in client',
  OSError(_unverified, 1),
);

Map<String, Object> _rejectedCertificates() => {
  'HandshakeException, certificate not verified': _rejected,
  'HandshakeException, certificate not verified, message only':
      const HandshakeException(_unverified),
  'SyncConnectionException wrapping a rejected certificate':
      SyncConnectionException(_rejected),
  'Dio unknown wrapping a rejected certificate': _dio(
    DioExceptionType.unknown,
    error: _rejected,
  ),
  'CertificateException': const CertificateException('invalid'),
};

Map<String, Object> _bugsAndDefinitiveAnswers() => {
  'StateError': StateError('bug'),
  'FormatException': const FormatException('bad'),
  'MatrixException 400': _matrix(400),
  'MatrixException 401': _matrix(401),
  'MatrixException 404': _matrix(404),
  'MatrixException forbidden, without response': _sdkMatrix('M_FORBIDDEN'),
  'MatrixException unknown, without response': _sdkMatrix('M_UNKNOWN'),
  'Dio badResponse 404': _dio(DioExceptionType.badResponse, status: 404),
  'OSError unknown errno': const OSError('x', 2),
  'PlatformException Error 2003': PlatformException(code: 'Error 2003'),
  'plain Exception': Exception('other'),
  'HttpExceptionWithStatus 404': const HttpExceptionWithStatus(404, 'x'),
  'OSError errno 7': const OSError('x', 7),
  'OSError errno 8': const OSError('x', 8),
  'OSError errno 9': const OSError('x', 9),
  'java IOException, no space left': PlatformException(
    code: 'error',
    message: 'java.io.IOException: No space left on device',
  ),
  'java IOException, local file': PlatformException(
    code: 'error',
    message:
        'java.io.IOException: open failed: ENOENT (No such file or '
        'directory)',
  ),
};

void main() {
  group('a network or server-down failure is transient', () {
    _transientFailures().forEach((name, error) {
      test(name, () => expect(isTransientNetworkError(error), isTrue));
    });
  });

  group('a bug or a definitive answer is not transient', () {
    final bugs = {..._rejectedCertificates(), ..._bugsAndDefinitiveAnswers()};
    bugs.forEach((name, error) {
      test(name, () => expect(isTransientNetworkError(error), isFalse));
    });
  });
}
