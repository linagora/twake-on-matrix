import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:matrix/matrix.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/assistant/datasources_impl/assistant_source.provider.dart';
import 'package:twake_chat/domain/assistant/exceptions/assistant_exception.dart';
import 'package:twake_chat/domain/assistant/sources/assistant_source.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

import '../drive/support/fake_http_adapter.dart';

class _Source implements AssistantSource {
  _Source(this.answers);

  final List<Object?> answers;
  var calls = 0;

  @override
  Future<String?> myAssistantUserId() async {
    final answer = answers[calls++];
    if (answer is Exception) throw answer;
    return answer as String?;
  }
}

class _HeldSource implements AssistantSource {
  final answer = Completer<String?>();

  @override
  Future<String?> myAssistantUserId() => answer.future;
}

class _Accounts extends AccountClients {
  _Accounts(this.clients);

  final List<Client> clients;

  @override
  List<Client> build() => clients;
}

class _Account extends Fake implements Client {
  _Account(this.name);

  final String name;

  @override
  String get userID => '@$name:example.com';

  @override
  Uri get homeserver => Uri.parse('https://$name.example.com');

  @override
  http.Client get httpClient => MockClient(
    (request) async => http.Response(
      jsonEncode({
        'm.homeserver': {'base_url': '$homeserver'},
        'app.twake.chat': {
          'side_service': {'base_url': 'https://side.$name.example.com'},
        },
      }),
      200,
    ),
  );

  @override
  bool isLogged() => false;

  @override
  Future<OpenIdCredentials> requestOpenIdToken(
    String userId,
    Map<String, Object?> body,
  ) async => OpenIdCredentials(
    accessToken: 'token-of-$name-for-$userId',
    tokenType: 'Bearer',
    matrixServerName: 'example.com',
    expiresIn: 3600,
  );
}

void main() {
  const alice = '@alice:example.com';
  const bob = '@bob:example.com';

  Future<String?> lookUp(ProviderContainer container, String userId) async {
    final subscription = container.listen(
      myAssistantUserIdProvider(userId).future,
      (_, _) {},
    );
    try {
      return await subscription.read();
    } finally {
      subscription.close();
      await Future<void>.delayed(Duration.zero);
    }
  }

  test('each account asks its own source', () async {
    final sources = {
      alice: _Source(['@alice-bot:example.com']),
      bob: _Source(['@bob-bot:example.com']),
    };
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        for (final MapEntry(:key, :value) in sources.entries)
          assistantSourceProvider(key).overrideWithValue(value),
      ],
    );

    expect(await lookUp(container, alice), '@alice-bot:example.com');
    expect(await lookUp(container, bob), '@bob-bot:example.com');
  });

  test('keeps a found assistant', () async {
    final source = _Source(['@bot:example.com']);
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [assistantSourceProvider(alice).overrideWithValue(source)],
    );

    await lookUp(container, alice);

    expect(await lookUp(container, alice), '@bot:example.com');
    expect(source.calls, 1);
  });

  test('asks again later without an assistant or after a failure', () async {
    final source = _Source([
      const AssistantUnavailable(),
      null,
      '@bot:example.com',
    ]);
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [assistantSourceProvider(alice).overrideWithValue(source)],
    );

    await expectLater(lookUp(container, alice), throwsA(anything));
    expect(await lookUp(container, alice), isNull);
    expect(await lookUp(container, alice), '@bot:example.com');
  });

  test('survives an answer that comes after the screen left', () async {
    final source = _HeldSource();
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [assistantSourceProvider(alice).overrideWithValue(source)],
    );
    final subscription = container.listen(
      myAssistantUserIdProvider(alice).future,
      (_, _) {},
    );
    final looked = subscription.read();
    subscription.close();
    await Future<void>.delayed(Duration.zero);

    source.answer.complete('@bot:example.com');

    expect(await looked, '@bot:example.com');
  });

  test('asks the side service of the account, with its own token', () async {
    final adapter = FakeHttpAdapter(
      (_) => jsonResponse({'userId': '@bot:example.com'}),
    );
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        accountClientsProvider.overrideWith(
          () => _Accounts([_Account('alice'), _Account('bob')]),
        ),
        assistantDioProvider.overrideWithValue(
          Dio()..httpClientAdapter = adapter,
        ),
      ],
    );

    await lookUp(container, bob);

    final request = adapter.requests.single;
    expect(request.uri.host, 'side.bob.example.com');
    expect(
      request.headers[HttpHeaders.authorizationHeader],
      'Bearer token-of-bob-for-$bob',
    );
  });

  test('has no source for an account the app does not list', () {
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        accountClientsProvider.overrideWith(() => _Accounts([_Account('bob')])),
      ],
    );

    expect(container.read(assistantSourceProvider(alice)), isNull);
  });
}
