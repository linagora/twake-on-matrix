import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/analytics/http_analytics_sender.dart';
import 'package:twake_chat/data/gif/datasources_impl/openid_token_cache.dart';
import 'package:twake_chat/domain/analytics/analytics_event.dart';

import '../drive/support/fake_http_adapter.dart';

void main() {
  late FakeHttpAdapter adapter;
  late ResponseBody Function(RequestOptions) answer;
  late int tokensAsked;
  late HttpAnalyticsSender sender;

  const visit = '3f2b8c1e-5a4d-4e6f-9b7a-1c2d3e4f5a6b';
  final events = [
    AnalyticsEvent(
      name: 'settings_snapshot',
      properties: {'searchStyle': 'collapsing'},
      at: DateTime.utc(2026, 12, 10, 9, 0, 1),
    ),
    AnalyticsEvent(
      name: 'analytics_consent_given',
      at: DateTime.utc(2026, 12, 10, 9, 0, 2),
    ),
  ];

  Future<void> sendBatch([bool Function()? isStillAllowed]) => sender.send(
    events,
    visit: visit,
    isStillAllowed: isStillAllowed ?? () => true,
  );

  setUp(() {
    tokensAsked = 0;
    answer = (_) => ResponseBody.fromString('', 204);
    adapter = FakeHttpAdapter((options) => answer(options));
    sender = HttpAnalyticsSender(
      dio: Dio()..httpClientAdapter = adapter,
      baseUrl: Uri.parse('https://side.example.com/'),
      tokens: OpenIdTokenCache(
        request: () async => OpenIdCredentials(
          accessToken: 'openid-${++tokensAsked}',
          tokenType: 'Bearer',
          matrixServerName: 'example.com',
          expiresIn: 3600,
        ),
      ),
      version: '2.28.1',
      os: 'ios',
    );
  });

  test('posts the batch to /analytics/events with the OpenID token', () async {
    await sendBatch();

    final request = adapter.requests.single;
    expect(request.method, 'POST');
    expect(request.uri.toString(), 'https://side.example.com/analytics/events');
    expect(request.headers[HttpHeaders.authorizationHeader], 'Bearer openid-1');
    expect(request.headers['x-matrix-server-name'], 'example.com');
  });

  test(
    'the body is the app, version, visit, platform and every event',
    () async {
      await sendBatch();

      final body = jsonDecode(
        adapter.requests.single.data is String
            ? adapter.requests.single.data as String
            : jsonEncode(adapter.requests.single.data),
      );
      expect(body, {
        'app': 'twake-chat',
        'version': '2.28.1',
        'visit': visit,
        'platform': 'mobile',
        'events': [
          {
            'name': 'settings_snapshot',
            'properties': {'searchStyle': 'collapsing', 'client': 'flutter'},
            'at': '2026-12-10T09:00:01.000Z',
          },
          {
            'name': 'analytics_consent_given',
            'properties': {'client': 'flutter'},
            'at': '2026-12-10T09:00:02.000Z',
          },
        ],
      });
    },
  );

  Map<String, dynamic> postedBody() {
    final data = adapter.requests.single.data;
    return jsonDecode(data is String ? data : jsonEncode(data))
        as Map<String, dynamic>;
  }

  test('every event carries the property client: flutter', () async {
    await sendBatch();

    final posted = postedBody()['events'] as List;
    expect(posted, hasLength(2));
    for (final event in posted) {
      expect((event as Map)['properties']['client'], 'flutter');
    }
  });

  test('client: flutter comes with the properties the event had', () async {
    await sendBatch();

    final first = (postedBody()['events'] as List).first as Map;
    expect(first['properties'], {
      'searchStyle': 'collapsing',
      'client': 'flutter',
    });
  });

  test('an event property named client does not override the sender', () async {
    await sender.send(
      [
        AnalyticsEvent(
          name: 'spoof',
          properties: {'client': 'react', 'kept': 1},
          at: DateTime.utc(2026, 12, 10, 9, 0, 3),
        ),
      ],
      visit: visit,
      isStillAllowed: () => true,
    );

    final event = (postedBody()['events'] as List).single as Map;
    expect(event['properties'], {'client': 'flutter', 'kept': 1});
  });

  for (final entry in {
    'ios': 'mobile',
    'android': 'mobile',
    'macos': 'desktop',
    'windows': 'desktop',
    'linux': 'desktop',
    'web': 'web',
  }.entries) {
    test(
      'on ${entry.key} the platform of the body is ${entry.value}',
      () async {
        final other = HttpAnalyticsSender(
          dio: Dio()..httpClientAdapter = adapter,
          baseUrl: Uri.parse('https://side.example.com/'),
          tokens: OpenIdTokenCache(
            request: () async => OpenIdCredentials(
              accessToken: 'openid',
              tokenType: 'Bearer',
              matrixServerName: 'example.com',
              expiresIn: 3600,
            ),
          ),
          version: '2.28.1',
          os: entry.key,
        );

        await other.send(events, visit: visit, isStillAllowed: () => true);

        final data = adapter.requests.single.data;
        final body = jsonDecode(data is String ? data : jsonEncode(data));
        expect(body['platform'], entry.value);
      },
    );
  }

  for (final status in [429, 401, 500]) {
    test('a $status answer is no exception', () async {
      answer = (_) => ResponseBody.fromString('', status);

      await expectLater(sendBatch(), completes);
    });
  }

  test(
    'a 401 drops the cached token: the next batch asks for a new one',
    () async {
      answer = (_) => ResponseBody.fromString('', 401);
      await sendBatch();
      answer = (_) => ResponseBody.fromString('', 204);

      await sendBatch();

      expect(tokensAsked, 2);
      expect(
        adapter.requests.last.headers[HttpHeaders.authorizationHeader],
        'Bearer openid-2',
      );
    },
  );

  for (final status in [204, 429, 500]) {
    test('a $status keeps the cached token for the next batch', () async {
      answer = (_) => ResponseBody.fromString('', status);
      await sendBatch();

      await sendBatch();

      expect(tokensAsked, 1);
      expect(
        adapter.requests.last.headers[HttpHeaders.authorizationHeader],
        'Bearer openid-1',
      );
    });
  }

  test('an offline phone is no exception', () async {
    answer = (options) => throw DioException.connectionError(
      requestOptions: options,
      reason: 'offline',
    );

    await expectLater(sendBatch(), completes);
  });

  test(
    'a token that cannot be had is no exception, nothing is posted',
    () async {
      final failing = HttpAnalyticsSender(
        dio: Dio()..httpClientAdapter = adapter,
        baseUrl: Uri.parse('https://side.example.com/'),
        tokens: OpenIdTokenCache(
          request: () async => throw Exception('no token'),
        ),
        version: '2.28.1',
        os: 'android',
      );

      await expectLater(
        failing.send(events, visit: visit, isStillAllowed: () => true),
        completes,
      );
      expect(adapter.requests, isEmpty);
    },
  );

  group('consent revoked while the token is awaited', () {
    late Completer<OpenIdCredentials> token;
    late HttpAnalyticsSender waiting;

    setUp(() {
      token = Completer<OpenIdCredentials>();
      waiting = HttpAnalyticsSender(
        dio: Dio()..httpClientAdapter = adapter,
        baseUrl: Uri.parse('https://side.example.com/'),
        tokens: OpenIdTokenCache(request: () => token.future),
        version: '2.28.1',
        os: 'ios',
      );
    });

    final credentials = OpenIdCredentials(
      accessToken: 'openid',
      tokenType: 'Bearer',
      matrixServerName: 'example.com',
      expiresIn: 3600,
    );

    test('nothing is posted once it is no longer allowed', () async {
      var allowed = true;
      final sending = waiting.send(
        events,
        visit: visit,
        isStillAllowed: () => allowed,
      );
      await pumpEventQueue();

      allowed = false;
      token.complete(credentials);
      await expectLater(sending, completes);

      expect(adapter.requests, isEmpty);
    });

    test('it is posted when the consent still holds', () async {
      final sending = waiting.send(
        events,
        visit: visit,
        isStillAllowed: () => true,
      );
      await pumpEventQueue();

      token.complete(credentials);
      await sending;

      expect(adapter.requests, hasLength(1));
    });
  });
}
