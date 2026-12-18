import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/offline_failure.dart';

// Linux/macOS/Android errnos of a dead or unreachable connection, for an
// OSError that reaches us without its SocketException.
const _networkErrnos = {7, 8, 9, 32, 54, 60, 61, 101, 103, 104, 110, 111, 113};

// The SDK throws this bare Exception when a server answers with a non-JSON
// error page (proxy, wrong homeserver URL).
const _sdkHttpErrorMessage = 'Exception: http error response';

bool _isRetryableStatus(int? status) =>
    status != null && (status >= 500 || status == 429);

/// A failure caused by the network or by a server that is down or throttling,
/// not by a bug in the app. Judged on the object, never on its class name,
/// because release builds obfuscate names.
bool isTransientNetworkError(Object error) => switch (error) {
  SyncConnectionException(:final originalException) => isTransientNetworkError(
    originalException,
  ),
  _ when isOfflineFailure(error) => true,
  TlsException() || HttpException() => true,
  OSError(:final errorCode) => _networkErrnos.contains(errorCode),
  MatrixException(:final response) => _isRetryableStatus(response?.statusCode),
  DioException(:final type, :final response, :final error) =>
    const {
          DioExceptionType.connectionError,
          DioExceptionType.connectionTimeout,
          DioExceptionType.receiveTimeout,
          DioExceptionType.sendTimeout,
        }.contains(type) ||
        _isRetryableStatus(response?.statusCode) ||
        (error != null && isTransientNetworkError(error)),
  PlatformException(:final message, :final details) =>
    '$message $details'.contains('java.io.IOException'),
  _ => error.toString() == _sdkHttpErrorMessage,
};
