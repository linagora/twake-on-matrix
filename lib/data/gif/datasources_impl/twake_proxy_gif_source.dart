import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/gif/datasources_impl/gif_page_parser.dart';
import 'package:twake_chat/data/gif/datasources_impl/openid_token_cache.dart';
import 'package:twake_chat/domain/gif/entities/gif_file.dart';
import 'package:twake_chat/domain/gif/entities/gif_page.dart';
import 'package:twake_chat/domain/gif/exceptions/gif_exception.dart';
import 'package:twake_chat/domain/gif/sources/gif_source.dart';

class TwakeProxyGifSource implements GifSource {
  TwakeProxyGifSource({
    required Dio dio,
    required Uri baseUrl,
    required OpenIdTokenCache tokens,
    Future<void> Function(Duration delay)? wait,
  }) : _dio = dio,
       _baseUrl = baseUrl,
       _basePath = baseUrl.path.replaceAll(RegExp(r'/+$'), ''),
       _tokens = tokens,
       _wait = wait ?? Future<void>.delayed;

  static const _pageSize = 24;
  static const _defaultRetryAfter = Duration(seconds: 2);
  static const _maxRetryAfter = Duration(seconds: 10);
  static const _serverNameHeader = 'x-matrix-server-name';
  static const _gifMimeType = 'image/gif';

  final Dio _dio;
  final Uri _baseUrl;
  final String _basePath;
  final OpenIdTokenCache _tokens;
  final Future<void> Function(Duration delay) _wait;
  final _parser = const GifPageParser();
  final _anyStatus = Options(validateStatus: (_) => true);

  @override
  Future<String?> searchPlaceholder() async {
    final Object? body;
    try {
      body = await _get('/v1/modules');
    } on GifUnavailable {
      return null;
    }
    return switch (body) {
      {
        'modules': {
          'gif': {
            'attribution': {'searchPlaceholder': final String placeholder},
          },
        },
      } =>
        placeholder,
      {'modules': {'gif': {'attribution': {'name': final String name}}}} =>
        'Search $name',
      _ => null,
    };
  }

  @override
  Future<GifPage> trending({String? cursor, required String locale}) =>
      _page('/v1/gif/trending', {'cursor': ?cursor, 'locale': locale});

  @override
  Future<GifPage> search(
    String query, {
    String? cursor,
    required String locale,
  }) => _page('/v1/gif/search', {
    'q': query,
    'cursor': ?cursor,
    'locale': locale,
  });

  @override
  Future<GifFile> fetchFile(String url) async {
    final Response<List<int>> response;
    try {
      response = await _dio.get<List<int>>(
        url,
        options: _anyStatus.copyWith(responseType: ResponseType.bytes),
      );
    } on DioException catch (e) {
      Logs().w('TwakeProxyGifSource::fetchFile: ${e.type.name}');
      throw const GifDownloadFailed();
    }
    final status = response.statusCode ?? 0;
    final data = response.data;
    if (!_isSuccess(status) || data == null) {
      Logs().w('TwakeProxyGifSource::fetchFile: status $status');
      throw const GifDownloadFailed();
    }
    final type = response.headers.value(Headers.contentTypeHeader) ?? '';
    return GifFile(
      bytes: Uint8List.fromList(data),
      mimeType: type.startsWith('image/') ? type : _gifMimeType,
    );
  }

  Future<GifPage> _page(String path, Map<String, String> query) async {
    final body = await _get(path, {'limit': '$_pageSize', ...query});
    final page = _parser.parse(body, _baseUrl);
    if (page == null) {
      Logs().w('TwakeProxyGifSource::_page: unreadable page from $path');
      throw const GifUnavailable();
    }
    return page;
  }

  Future<Object?> _get(String path, [Map<String, String>? query]) async {
    final uri = _baseUrl.replace(
      path: '$_basePath$path',
      queryParameters: query,
    );
    var renewedToken = false;
    var waited = false;
    while (true) {
      final credentials = await _credentials();
      final response = await _send(uri, credentials);
      final status = response.statusCode ?? 0;
      if (status == HttpStatus.unauthorized && !renewedToken) {
        _tokens.invalidate(credentials);
        renewedToken = true;
        continue;
      }
      if (status == HttpStatus.tooManyRequests && !waited) {
        await _wait(_retryAfterOf(response));
        waited = true;
        continue;
      }
      if (!_isSuccess(status)) {
        Logs().w('TwakeProxyGifSource::_get: $path answered $status');
        throw const GifUnavailable();
      }
      return response.data;
    }
  }

  Future<OpenIdCredentials> _credentials() async {
    try {
      return await _tokens.token();
    } on Exception {
      Logs().w('TwakeProxyGifSource::_credentials: no OpenID token');
      throw const GifUnavailable();
    }
  }

  Future<Response<Object?>> _send(
    Uri uri,
    OpenIdCredentials credentials,
  ) async {
    try {
      return await _dio.getUri<Object?>(
        uri,
        options: _anyStatus.copyWith(
          headers: {
            HttpHeaders.authorizationHeader:
                'Bearer ${credentials.accessToken}',
            _serverNameHeader: credentials.matrixServerName,
          },
        ),
      );
    } on DioException catch (e) {
      Logs().w('TwakeProxyGifSource::_send: ${e.type.name}');
      throw const GifUnavailable();
    }
  }

  Duration _retryAfterOf(Response<Object?> response) {
    final seconds = int.tryParse(response.headers.value('retry-after') ?? '');
    if (seconds == null || seconds < 0) return _defaultRetryAfter;
    final delay = Duration(seconds: seconds);
    return delay > _maxRetryAfter ? _maxRetryAfter : delay;
  }

  bool _isSuccess(int status) => status >= 200 && status < 300;
}
