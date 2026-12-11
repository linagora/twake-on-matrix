import 'dart:io';

import 'package:dio/dio.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/gif/datasources_impl/openid_token_cache.dart';
import 'package:twake_chat/domain/assistant/exceptions/assistant_exception.dart';
import 'package:twake_chat/domain/assistant/sources/assistant_source.dart';

class SideServiceAssistantSource implements AssistantSource {
  SideServiceAssistantSource({
    required Dio dio,
    required Future<Uri?> Function() serviceUrl,
    required OpenIdTokenCache tokens,
  }) : _dio = dio,
       _serviceUrl = serviceUrl,
       _tokens = tokens;

  static const _serverNameHeader = 'x-matrix-server-name';

  final Dio _dio;
  final Future<Uri?> Function() _serviceUrl;
  final OpenIdTokenCache _tokens;

  @override
  Future<String?> myAssistantUserId() async {
    final base = await _serviceUrl();
    if (base == null) return null;
    final response = await _getWithFreshToken(_assistantUrl(base));
    if (response.statusCode == HttpStatus.notFound) return null;
    return _userIdOf(response);
  }

  Uri _assistantUrl(Uri base) {
    final path = base.path.replaceAll(RegExp(r'/+$'), '');
    return base.replace(path: '$path/assistants/me');
  }

  Future<Response<Object?>> _getWithFreshToken(Uri url) async {
    final credentials = await _credentials();
    final response = await _get(url, credentials);
    if (response.statusCode != HttpStatus.unauthorized) return response;
    _tokens.invalidate(credentials);
    return _get(url, await _credentials());
  }

  String _userIdOf(Response<Object?> response) {
    if ((response.statusCode, response.data) case (
      HttpStatus.ok,
      {'userId': final String userId},
    ) when userId.isValidMatrixId && userId.startsWith('@')) {
      return userId;
    }
    Logs().w('SideServiceAssistantSource: answered ${response.statusCode}');
    throw const AssistantUnavailable();
  }

  Future<OpenIdCredentials> _credentials() async {
    try {
      return await _tokens.token();
    } on Exception {
      Logs().w('SideServiceAssistantSource: no OpenID token');
      throw const AssistantUnavailable();
    }
  }

  Future<Response<Object?>> _get(Uri url, OpenIdCredentials credentials) async {
    try {
      return await _dio.getUri<Object?>(
        url,
        options: Options(
          followRedirects: false,
          validateStatus: (_) => true,
          headers: {
            HttpHeaders.authorizationHeader:
                'Bearer ${credentials.accessToken}',
            _serverNameHeader: credentials.matrixServerName,
          },
        ),
      );
    } on DioException catch (e) {
      Logs().w('SideServiceAssistantSource: ${e.type.name}');
      throw const AssistantUnavailable();
    }
  }
}
