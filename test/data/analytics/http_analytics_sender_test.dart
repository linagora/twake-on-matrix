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
    await sender.send(events);

    final request = adapter.requests.single;
    expect(request.method, 'POST');
    expect(request.uri.toString(), 'https://side.example.com/analytics/events');
    expect(request.headers[HttpHeaders.authorizationHeader], 'Bearer openid-1');
    expect(request.headers['x-matrix-server-name'], 'example.com');
  });

  test('the body is the app, version, platform and every event', () async {
    await sender.send(events);

    final body = jsonDecode(
      adapter.requests.single.data is String
          ? adapter.requests.single.data as String
          : jsonEncode(adapter.requests.single.data),
    );
    expect(body, {
      'app': 'chat',
      'version': '2.28.1',
      'platform': 'mobile',
      'events': [
        {
          'name': 'settings_snapshot',
          'properties': {'searchStyle': 'collapsing'},
          'at': '2026-12-10T09:00:01.000Z',
        },
        {
          'name': 'analytics_consent_given',
          'properties': <String, Object?>{},
          'at': '2026-12-10T09:00:02.000Z',
        },
      ],
    });
  });

  // The bridge keeps web, desktop and mobile only; the precise system stays
  // in the properties of the events (`os`).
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

        await other.send(events);

        final data = adapter.requests.single.data;
        final body = jsonDecode(data is String ? data : jsonEncode(data));
        expect(body['platform'], entry.value);
      },
    );
  }

  for (final status in [429, 401, 500]) {
    test('a $status answer is no exception', () async {
      answer = (_) => ResponseBody.fromString('', status);

      await expectLater(sender.send(events), completes);
    });
  }

  test('an offline phone is no exception', () async {
    answer = (options) => throw DioException.connectionError(
      requestOptions: options,
      reason: 'offline',
    );

    await expectLater(sender.send(events), completes);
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

      await expectLater(failing.send(events), completes);
      expect(adapter.requests, isEmpty);
    },
  );
}
