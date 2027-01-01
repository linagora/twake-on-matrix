import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:matrix/matrix.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/data/account/datasources_impl/client_manager_account_data_source.provider.dart';
import 'package:twake_chat/data/assistant/datasources_impl/assistant_source.provider.dart';
import 'package:twake_chat/domain/account/entities/account.dart';
import 'package:twake_chat/domain/account/entities/account_boot_snapshot.dart';
import 'package:twake_chat/domain/account/entities/account_id.dart';
import 'package:twake_chat/domain/account/entities/accounts_state.dart';
import 'package:twake_chat/domain/assistant/exceptions/assistant_exception.dart';
import 'package:twake_chat/domain/assistant/sources/assistant_source.dart';
import 'package:twake_chat/pages/assistant/providers/my_assistant_user_id_provider.dart';
import 'package:twake_chat/providers/account_boot_snapshot_provider.dart';
import 'package:twake_chat/providers/accounts_provider.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/boot_clients_provider.dart';

import '../account/fakes.dart';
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

  void signedIn(List<Client> next) => state = next;
}

http.Response _wellKnown(String? sideService) => http.Response(
  jsonEncode({
    'm.homeserver': {'base_url': 'https://matrix.example.com'},
    if (sideService != null)
      'app.twake.chat': {
        'side_service': {'base_url': sideService},
      },
  }),
  200,
);

class _Account extends Fake implements Client {
  _Account(this.name, {Map<String, http.Response>? wellKnowns, this.gate})
    : wellKnowns =
          wellKnowns ??
          {'example.com': _wellKnown('https://side.$name.example.com')};

  final String name;
  final Map<String, http.Response> wellKnowns;
  final Future<void>? gate;
  final asked = <Uri>[];
  var tokenRequests = 0;

  @override
  String? get userID => '@$name:example.com';

  @override
  Uri get homeserver => Uri.parse('https://$name.example.com');

  @override
  http.Client get httpClient => MockClient((request) async {
    asked.add(request.url);
    await gate;
    return wellKnowns[request.url.host] ?? http.Response('', 404);
  });

  @override
  Future<OpenIdCredentials> requestOpenIdToken(
    String userId,
    Map<String, Object?> body,
  ) async {
    tokenRequests++;
    return OpenIdCredentials(
      accessToken: 'token-of-$name-for-$userId',
      tokenType: 'Bearer',
      matrixServerName: 'example.com',
      expiresIn: 3600,
    );
  }
}

/// A client the SDK logs in and out in place, with no signal to the app.
class _ReusedAccount extends _Account {
  _ReusedAccount(super.name);

  var signedIn = true;

  @override
  String get clientName => name;

  @override
  String? get userID => signedIn ? super.userID : null;

  @override
  bool isLogged() => signedIn;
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

  test('keeps an answer without an assistant', () async {
    final source = _Source([null, '@bot:example.com']);
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [assistantSourceProvider(alice).overrideWithValue(source)],
    );

    await lookUp(container, alice);

    expect(await lookUp(container, alice), isNull);
    expect(source.calls, 1);
  });

  test('asks again after the assistant service was unavailable', () async {
    final source = _Source([const AssistantUnavailable(), '@bot:example.com']);
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [assistantSourceProvider(alice).overrideWithValue(source)],
    );

    await expectLater(lookUp(container, alice), throwsA(anything));
    expect(await lookUp(container, alice), '@bot:example.com');
    expect(source.calls, 2);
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

  group('with the accounts of the app', () {
    late FakeHttpAdapter adapter;
    late _Accounts accounts;

    ProviderContainer containerOf(
      List<Client> clients, {
      List<int> statuses = const [],
    }) {
      final pending = [...statuses];
      adapter = FakeHttpAdapter(
        (_) => jsonResponse({
          'userId': '@bot:example.com',
        }, pending.isEmpty ? 200 : pending.removeAt(0)),
      );
      accounts = _Accounts(clients);
      return ProviderContainer.test(
        retry: (_, _) => null,
        overrides: [
          accountClientsProvider.overrideWith(() => accounts),
          accountsProvider.overrideWithBuild(
            (ref, _) => AccountsState.active(
              accounts: [
                for (final client in ref.watch(accountClientsProvider))
                  Account(
                    id: client.userID!,
                    userId: client.userID,
                    status: AccountStatus.loggedIn,
                  ),
              ],
              activeId: bob,
            ),
          ),
          assistantDioProvider.overrideWithValue(
            Dio()..httpClientAdapter = adapter,
          ),
        ],
      );
    }

    test('asks the side service of the account, with its own token', () async {
      final container = containerOf([_Account('alice'), _Account('bob')]);

      await lookUp(container, bob);

      final request = adapter.requests.single;
      expect(request.uri.host, 'side.bob.example.com');
      expect(
        request.headers[HttpHeaders.authorizationHeader],
        'Bearer token-of-bob-for-$bob',
      );
    });

    test('keeps the token of the account when it asks again', () async {
      final account = _Account('bob');
      final container = containerOf([account], statuses: [500]);

      await expectLater(lookUp(container, bob), throwsA(anything));

      expect(await lookUp(container, bob), '@bot:example.com');
      expect(adapter.requests, hasLength(2));
      expect(account.tokenRequests, 1);
    });

    test('reads the well-known of the server name first', () async {
      final account = _Account(
        'bob',
        wellKnowns: {
          'example.com': _wellKnown('https://side.server-name.example.com'),
          'bob.example.com': _wellKnown('https://side.host.example.com'),
        },
      );

      await lookUp(containerOf([account]), bob);

      expect(account.asked, [
        Uri.parse('https://example.com/.well-known/matrix/client'),
      ]);
      expect(adapter.requests.single.uri.host, 'side.server-name.example.com');
    });

    for (final (reason, serverName) in [
      ('names no service', _wellKnown(null)),
      ('is missing', http.Response('', 404)),
      (
        'fails',
        http.Response(_wellKnown('https://side.failed.example.com').body, 500),
      ),
    ]) {
      test('reads the homeserver host when the server name $reason', () async {
        final account = _Account(
          'bob',
          wellKnowns: {
            'example.com': serverName,
            'bob.example.com': _wellKnown('https://side.host.example.com'),
          },
        );

        await lookUp(containerOf([account]), bob);

        expect(account.asked.map((url) => url.host), [
          'example.com',
          'bob.example.com',
        ]);
        expect(adapter.requests.single.uri.host, 'side.host.example.com');
      });
    }

    for (final (reason, host) in [
      ('has none', http.Response('', 404)),
      ('is not an object', http.Response('[]', 200)),
    ]) {
      test('has no assistant when the host well-known $reason', () async {
        final account = _Account(
          'bob',
          wellKnowns: {
            'example.com': _wellKnown(null),
            'bob.example.com': host,
          },
        );

        expect(await lookUp(containerOf([account]), bob), isNull);
        expect(adapter.requests, isEmpty);
      });
    }

    for (final (reason, wellKnowns) in [
      (
        'both fail',
        {
          'example.com': http.Response('', 500),
          'bob.example.com': http.Response('', 500),
        },
      ),
      (
        'the server name fails and the host names no service',
        {
          'example.com': http.Response('', 500),
          'bob.example.com': _wellKnown(null),
        },
      ),
      (
        'the host answers no JSON',
        {'bob.example.com': http.Response('<html>', 200)},
      ),
    ]) {
      test('is unavailable when $reason', () async {
        final account = _Account('bob', wellKnowns: wellKnowns);

        await expectLater(
          lookUp(containerOf([account]), bob),
          throwsA(
            predicate((error) => '$error'.contains('AssistantUnavailable')),
          ),
        );
        expect(adapter.requests, isEmpty);
      });
    }

    test('drops the answer of an account removed during the lookup', () async {
      final gate = Completer<void>();
      final container = containerOf([_Account('bob', gate: gate.future)]);
      final provider = myAssistantUserIdProvider(bob);
      final subscription = container.listen(provider, (_, _) {});
      await Future<void>.delayed(Duration.zero);

      accounts.signedIn([]);
      await Future<void>.delayed(Duration.zero);
      gate.complete();
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(subscription.read().isLoading, isFalse);
      expect(subscription.read().value, isNull);
    });

    test('keeps the lookup going when another account is added', () async {
      final gate = Completer<void>();
      final account = _Account('bob', gate: gate.future);
      final container = containerOf([account]);
      final looked = lookUp(container, bob);
      await Future<void>.delayed(Duration.zero);

      accounts.signedIn([account, _Account('alice')]);
      await Future<void>.delayed(Duration.zero);
      gate.complete();

      expect(await looked, '@bot:example.com');
      expect(account.asked, hasLength(1));
      expect(adapter.requests, hasLength(1));
    });

    test('looks up an account added after a first empty answer', () async {
      final container = containerOf([]);
      final subscription = container.listen(
        myAssistantUserIdProvider(bob),
        (_, _) {},
      );
      await Future<void>.delayed(Duration.zero);
      expect(subscription.read().value, isNull);

      accounts.signedIn([_Account('bob')]);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(subscription.read().value, '@bot:example.com');
    });
  });

  group('when a client logs out and in again in place', () {
    late List<String> assistants;
    late FakeHttpAdapter adapter;

    ProviderContainer boot(List<_ReusedAccount> clients) {
      SharedPreferences.setMockInitialValues({});
      assistants = ['@first-bot:example.com', '@second-bot:example.com'];
      adapter = FakeHttpAdapter(
        (_) => jsonResponse({'userId': assistants.removeAt(0)}, 200),
      );
      return ProviderContainer.test(
        retry: (_, _) => null,
        overrides: [
          accountClientDataSourceProvider.overrideWithValue(
            FakeAccountClientDataSource(),
          ),
          bootClientsProvider.overrideWithValue(clients),
          bootAccountSnapshotProvider.overrideWithValue(
            const AccountBootSnapshot(),
          ),
          assistantDioProvider.overrideWithValue(
            Dio()..httpClientAdapter = adapter,
          ),
        ],
      );
    }

    Future<void> logOutLast(
      ProviderContainer container,
      _ReusedAccount account,
    ) async {
      account.signedIn = false;
      await container.read(accountsProvider.notifier).logoutLast();
    }

    Future<void> logIn(
      ProviderContainer container,
      _ReusedAccount account,
    ) async {
      account.signedIn = true;
      await container
          .read(accountsProvider.notifier)
          .addAccount(AccountId(account.clientName));
    }

    test('drops the assistant at the last logout', () async {
      final account = _ReusedAccount('bob');
      final container = boot([account]);
      expect(await lookUp(container, bob), '@first-bot:example.com');

      await logOutLast(container, account);

      expect(await lookUp(container, bob), isNull);
    });

    for (final readLoggedOut in [false, true]) {
      test('looks up again for the next session, '
          '${readLoggedOut ? 'also' : 'not'} read while logged out', () async {
        final account = _ReusedAccount('bob');
        final container = boot([account]);
        await lookUp(container, bob);

        await logOutLast(container, account);
        if (readLoggedOut) await lookUp(container, bob);
        await logIn(container, account);

        expect(await lookUp(container, bob), '@second-bot:example.com');
        expect(account.tokenRequests, 2);
      });
    }

    test('keeps the assistant of the other account', () async {
      final leaving = _ReusedAccount('alice');
      final container = boot([leaving, _ReusedAccount('bob')]);
      expect(await lookUp(container, bob), '@first-bot:example.com');

      leaving.signedIn = false;
      await container
          .read(accountsProvider.notifier)
          .removeAccount(const AccountId('alice'));

      expect(await lookUp(container, bob), '@first-bot:example.com');
      expect(adapter.requests, hasLength(1));
    });
  });
}
