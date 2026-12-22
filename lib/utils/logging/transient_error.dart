import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/offline_failure.dart';

const _networkErrnos = {32, 54, 60, 61, 101, 103, 104, 110, 111, 113};

const _sdkHttpErrorMessage = 'Exception: http error response';

bool _isRetryableStatus(int? status) =>
    status != null && (status >= 500 || status == 429);

bool _isFcmUnavailable(String text) =>
    text.contains('java.io.IOException') &&
    text.contains('SERVICE_NOT_AVAILABLE');

bool isTransientNetworkError(Object error) => switch (error) {
  SyncConnectionException(:final originalException) => isTransientNetworkError(
    originalException,
  ),
  _ when isOfflineFailure(error) => true,
  CertificateException() => false,
  TlsException() => !error.toString().contains('CERTIFICATE_VERIFY_FAILED'),
  HttpExceptionWithStatus(:final statusCode) => _isRetryableStatus(statusCode),
  HttpException() => true,
  OSError(:final errorCode) => _networkErrnos.contains(errorCode),
  MatrixException(:final response, :final error) =>
    error == MatrixError.M_LIMIT_EXCEEDED ||
        _isRetryableStatus(response?.statusCode),
  DioException(:final type, :final response, :final error) =>
    const {
          DioExceptionType.connectionError,
          DioExceptionType.connectionTimeout,
          DioExceptionType.receiveTimeout,
          DioExceptionType.sendTimeout,
        }.contains(type) ||
        _isRetryableStatus(response?.statusCode) ||
        (error != null && isTransientNetworkError(error)),
  PlatformException(:final message, :final details) => _isFcmUnavailable(
    '$message $details',
  ),
  _ => error.toString() == _sdkHttpErrorMessage,
};
