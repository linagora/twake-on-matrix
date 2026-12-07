import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/gif/datasources_impl/openid_token_cache.dart';
import 'package:twake_chat/data/gif/datasources_impl/twake_proxy_gif_source.dart';
import 'package:twake_chat/domain/gif/exceptions/gif_exception.dart';

import '../../drive/support/fake_http_adapter.dart';

void main() {
  late FakeHttpAdapter adapter;
  late List<ResponseBody Function(RequestOptions)> answers;
  late List<Duration> waits;
  late int tokensAsked;
  late TwakeProxyGifSource source;

  final page = {
    'results': [
      {
        'id': 'cat',
        'title': 'Cat',
        'media': [
          {
            'size': 'sm',
            'format': 'gif',
            'url': 'https://proxy.example.com/m/cat.gif',
            'width': 300,
            'height': 200,
          },
        ],
      },
    ],
    'next': 'page-2',
  };

  ResponseBody offline(RequestOptions options) =>
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'offline',
      );

  ResponseBody status(int code, {Map<String, List<String>>? headers}) =>
      ResponseBody.fromString('', code, headers: headers ?? {});

  setUp(() {
    answers = [];
    waits = [];
    tokensAsked = 0;
    adapter = FakeHttpAdapter((options) => answers.removeAt(0)(options));
    final dio = Dio()..httpClientAdapter = adapter;
    source = TwakeProxyGifSource(
      dio: dio,
      baseUrl: Uri.parse('https://proxy.example.com/'),
      tokens: OpenIdTokenCache(
        request: () async => OpenIdCredentials(
          accessToken: 'openid-${++tokensAsked}',
          tokenType: 'Bearer',
          matrixServerName: 'example.com',
          expiresIn: 3600,
        ),
      ),
      wait: (delay) async => waits.add(delay),
    );
  });

  group('trending and search', () {
    test('sends the OpenID token and the server name to the proxy', () async {
      answers.add((_) => jsonResponse(page));

      final result = await source.trending(locale: 'fr');

      final request = adapter.requests.single;
      expect(request.uri.origin, 'https://proxy.example.com');
      expect(request.uri.path, '/v1/gif/trending');
      expect(request.uri.queryParameters, {'limit': '24', 'locale': 'fr'});
      expect(
        request.headers[HttpHeaders.authorizationHeader],
        'Bearer openid-1',
      );
      expect(request.headers['x-matrix-server-name'], 'example.com');
      expect(result.results.single.id, 'cat');
      expect(result.next, 'page-2');
    });

    test('searches the query from the cursor', () async {
      answers.add((_) => jsonResponse(page));

      await source.search('happy cat', cursor: 'page-2', locale: 'en');

      final request = adapter.requests.single;
      expect(request.uri.path, '/v1/gif/search');
      expect(request.uri.queryParameters, {
        'limit': '24',
        'q': 'happy cat',
        'cursor': 'page-2',
        'locale': 'en',
      });
    });

    test('asks a new token once when the proxy refuses it', () async {
      answers
        ..add((_) => status(401))
        ..add((_) => jsonResponse(page));

      await source.trending(locale: 'en');

      expect(
        adapter.requests.map((r) => r.headers[HttpHeaders.authorizationHeader]),
        ['Bearer openid-1', 'Bearer openid-2'],
      );
    });

    test('gives up when the new token is refused too', () async {
      answers
        ..add((_) => status(401))
        ..add((_) => status(401));

      await expectLater(
        source.trending(locale: 'en'),
        throwsA(isA<GifUnavailable>()),
      );
      expect(adapter.requests, hasLength(2));
    });

    test('waits the delay the proxy asks once when rate limited', () async {
      answers
        ..add(
          (_) => status(
            429,
            headers: {
              'retry-after': ['4'],
            },
          ),
        )
        ..add((_) => jsonResponse(page));

      await source.trending(locale: 'en');

      expect(waits, [const Duration(seconds: 4)]);
      expect(adapter.requests, hasLength(2));
    });

    test('caps the wait and stops after a second rate limit', () async {
      answers
        ..add(
          (_) => status(
            429,
            headers: {
              'retry-after': ['600'],
            },
          ),
        )
        ..add((_) => status(429));

      await expectLater(
        source.trending(locale: 'en'),
        throwsA(isA<GifUnavailable>()),
      );
      expect(waits, [const Duration(seconds: 10)]);
    });

    test('waits two seconds when the proxy gives no delay', () async {
      answers
        ..add((_) => status(429))
        ..add((_) => jsonResponse(page));

      await source.trending(locale: 'en');

      expect(waits, [const Duration(seconds: 2)]);
    });

    test('is unavailable on a server error or an unreadable page', () async {
      answers
        ..add((_) => status(502))
        ..add((_) => jsonResponse({'data': []}));

      await expectLater(
        source.trending(locale: 'en'),
        throwsA(isA<GifUnavailable>()),
      );
      await expectLater(
        source.trending(locale: 'en'),
        throwsA(isA<GifUnavailable>()),
      );
    });

    test('is unavailable when the network fails', () async {
      answers.add(offline);

      await expectLater(
        source.trending(locale: 'en'),
        throwsA(isA<GifUnavailable>()),
      );
    });

    test('is unavailable when the token cannot be had', () async {
      final noToken = TwakeProxyGifSource(
        dio: Dio()..httpClientAdapter = adapter,
        baseUrl: Uri.parse('https://proxy.example.com'),
        tokens: OpenIdTokenCache(request: () async => throw Exception('no')),
      );

      await expectLater(
        noToken.trending(locale: 'en'),
        throwsA(isA<GifUnavailable>()),
      );
      expect(adapter.requests, isEmpty);
    });
  });

  group('searchPlaceholder', () {
    test('is what the provider asks the search field to say', () async {
      answers.add(
        (_) => jsonResponse({
          'modules': {
            'gif': {
              'attribution': {'searchPlaceholder': 'Search KLIPY'},
            },
          },
        }),
      );

      expect(await source.searchPlaceholder(), 'Search KLIPY');
      expect(adapter.requests.single.uri.path, '/v1/modules');
    });

    test('falls back to the name of the provider', () async {
      answers.add(
        (_) => jsonResponse({
          'modules': {
            'gif': {
              'attribution': {'name': 'KLIPY'},
            },
          },
        }),
      );

      expect(await source.searchPlaceholder(), 'Search KLIPY');
    });

    test('is null when the proxy has no GIFs or fails', () async {
      answers
        ..add((_) => jsonResponse({'modules': <String, Object?>{}}))
        ..add((_) => status(500));

      expect(await source.searchPlaceholder(), isNull);
      expect(await source.searchPlaceholder(), isNull);
    });
  });

  group('fetchFile', () {
    test('downloads the bytes with no credentials', () async {
      answers.add(
        (_) => ResponseBody.fromBytes(
          [1, 2, 3],
          200,
          headers: {
            Headers.contentTypeHeader: ['image/webp'],
          },
        ),
      );

      final file = await source.fetchFile('https://proxy.example.com/m/a');

      expect(file.bytes, Uint8List.fromList([1, 2, 3]));
      expect(file.mimeType, 'image/webp');
      expect(
        adapter.requests.single.headers,
        isNot(contains(HttpHeaders.authorizationHeader)),
      );
    });

    test('calls a file that is not an image a GIF', () async {
      answers.add(
        (_) => ResponseBody.fromBytes(
          [1],
          200,
          headers: {
            Headers.contentTypeHeader: ['application/octet-stream'],
          },
        ),
      );

      final file = await source.fetchFile('https://proxy.example.com/m/a');

      expect(file.mimeType, 'image/gif');
    });

    test('fails when the link expired', () async {
      answers.add((_) => status(403));

      await expectLater(
        source.fetchFile('https://proxy.example.com/m/a'),
        throwsA(isA<GifDownloadFailed>()),
      );
    });

    test('says the download failed when the network fails', () async {
      answers.add(offline);

      await expectLater(
        source.fetchFile('https://proxy.example.com/m/a'),
        throwsA(isA<GifDownloadFailed>()),
      );
    });

    test('says the download failed on another error', () async {
      answers.add((_) => status(500));

      await expectLater(
        source.fetchFile('https://proxy.example.com/m/a'),
        throwsA(isA<GifDownloadFailed>()),
      );
    });
  });
}
