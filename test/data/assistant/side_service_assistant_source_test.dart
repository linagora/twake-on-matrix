import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/assistant/datasources_impl/side_service_assistant_source.dart';
import 'package:twake_chat/data/gif/datasources_impl/openid_token_cache.dart';
import 'package:twake_chat/domain/assistant/exceptions/assistant_exception.dart';

import '../drive/support/fake_http_adapter.dart';

void main() {
  late FakeHttpAdapter adapter;
  late List<ResponseBody Function(RequestOptions)> answers;
  late int tokensAsked;
  Uri? serviceUrl;
  late bool tokenFails;

  ResponseBody status(int code) => ResponseBody.fromString('', code);

  SideServiceAssistantSource source() => SideServiceAssistantSource(
    dio: Dio()..httpClientAdapter = adapter,
    serviceUrl: () async => serviceUrl,
    tokens: OpenIdTokenCache(
      request: () async {
        if (tokenFails) throw Exception('no token');
        return OpenIdCredentials(
          accessToken: 'openid-${++tokensAsked}',
          tokenType: 'Bearer',
          matrixServerName: 'example.com',
          expiresIn: 3600,
        );
      },
    ),
  );

  setUp(() {
    answers = [];
    tokensAsked = 0;
    tokenFails = false;
    serviceUrl = Uri.parse('https://side.example.com/base/');
    adapter = FakeHttpAdapter((options) => answers.removeAt(0)(options));
  });

  test('asks /assistants/me with the OpenID token', () async {
    answers.add((_) => jsonResponse({'userId': '@bot:example.com'}));

    expect(await source().myAssistantUserId(), '@bot:example.com');

    final request = adapter.requests.single;
    expect(request.method, 'GET');
    expect(
      request.uri.toString(),
      'https://side.example.com/base/assistants/me',
    );
    expect(request.headers[HttpHeaders.authorizationHeader], 'Bearer openid-1');
    expect(request.headers['x-matrix-server-name'], 'example.com');
    expect(request.followRedirects, isFalse);
  });

  test('has no assistant and asks nothing without the service', () async {
    serviceUrl = null;

    expect(await source().myAssistantUserId(), isNull);
    expect(adapter.requests, isEmpty);
    expect(tokensAsked, 0);
  });

  test('has no assistant on a 404', () async {
    answers.add((_) => status(404));

    expect(await source().myAssistantUserId(), isNull);
  });

  test('asks a new token once after a 401', () async {
    answers
      ..add((_) => status(401))
      ..add((_) => jsonResponse({'userId': '@bot:example.com'}));

    expect(await source().myAssistantUserId(), '@bot:example.com');
    expect(
      adapter.requests.last.headers[HttpHeaders.authorizationHeader],
      'Bearer openid-2',
    );
  });

  test('is unavailable on any other answer', () async {
    final failures = <ResponseBody Function(RequestOptions)>[
      (_) => status(500),
      (_) => jsonResponse({'userId': '@bot:example.com'}, 500),
      (_) => status(429),
      (_) => status(409),
      (_) => jsonResponse({'userId': '@without-server'}),
      (_) => jsonResponse({'userId': '!room:example.com'}),
      (_) => jsonResponse({'userId': 12}),
      (_) => jsonResponse(['@bot:example.com']),
      (options) => throw DioException.connectionError(
        requestOptions: options,
        reason: 'offline',
      ),
    ];
    for (final failure in failures) {
      answers.add(failure);

      await expectLater(
        source().myAssistantUserId(),
        throwsA(isA<AssistantUnavailable>()),
      );
    }
  });

  test('is unavailable when the second token is refused too', () async {
    answers
      ..add((_) => status(401))
      ..add((_) => status(401));

    await expectLater(
      source().myAssistantUserId(),
      throwsA(isA<AssistantUnavailable>()),
    );
    expect(adapter.requests, hasLength(2));
  });

  test('is unavailable without an OpenID token', () async {
    tokenFails = true;

    await expectLater(
      source().myAssistantUserId(),
      throwsA(isA<AssistantUnavailable>()),
    );
    expect(adapter.requests, isEmpty);
  });
}
