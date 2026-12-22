import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' as http_testing;
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/client_presence_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/twake_client.dart';

import '../../fake_client.dart';

class _AccountClient extends TwakeClient {
  _AccountClient(http.Client httpClient, {this.loading})
    : super('testclient', database: MockDatabase(), httpClient: httpClient) {
    baseUri = Uri.parse('https://example.org');
    bearerToken = 'token';
  }

  final Future<void>? loading;

  @override
  Future<void>? get accountDataLoading => loading;
}

void _setMasterRule(Client client, {required bool muted}) {
  client.accountData[EventTypes.PushRules] = BasicEvent(
    type: EventTypes.PushRules,
    content: {
      'global': {
        'override': [
          {'rule_id': '.m.rule.master', 'enabled': muted},
        ],
      },
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<Uri> requests;

  http.Client server() => http_testing.MockClient((request) async {
    requests.add(request.url);
    return http.Response(jsonEncode({'next_batch': 's1'}), 200);
  });

  setUp(() {
    requests = [];
    SharedPreferences.setMockInitialValues({});
  });

  String? presenceOfLastSync() => requests.last.queryParameters['set_presence'];

  Future<void> sync(Client client, {PresenceType? requested}) =>
      client.sync(setPresence: requested);

  Future<_AccountClient> account({required bool muted}) async {
    final client = _AccountClient(server());
    _setMasterRule(client, muted: muted);
    return client;
  }

  group('a sync from the foreground', () {
    test('asks for no presence while notifications are on', () async {
      final client = await account(muted: false);

      await sync(client);

      expect(presenceOfLastSync(), isNull);
    });

    test('says unavailable while all notifications are muted', () async {
      final client = await account(muted: true);

      await sync(client);

      expect(presenceOfLastSync(), 'unavailable');
    });
  });

  test('foreground, background, foreground again keep a muted account '
      'unavailable and free a not muted one', () async {
    for (final muted in [true, false]) {
      final client = await account(muted: muted);
      final expected = muted ? 'unavailable' : null;

      await sync(client);
      expect(presenceOfLastSync(), expected);
      await sync(client, requested: PresenceType.unavailable);
      expect(presenceOfLastSync(), 'unavailable');
      await sync(client);
      expect(presenceOfLastSync(), expected);
    }
  });

  test('two accounts follow their own master rule', () async {
    final muted = await account(muted: true);
    final notMuted = await account(muted: false);

    await sync(muted);
    final mutedPresence = presenceOfLastSync();
    await sync(notMuted);
    final notMutedPresence = presenceOfLastSync();

    expect(mutedPresence, 'unavailable');
    expect(notMutedPresence, isNull);
  });

  test('turning the master rule off, here or on the web, frees the next sync '
      'and turning it on mutes it', () async {
    final client = await account(muted: true);
    await sync(client);
    expect(presenceOfLastSync(), 'unavailable');

    _setMasterRule(client, muted: false);
    await sync(client);
    expect(presenceOfLastSync(), isNull);

    _setMasterRule(client, muted: true);
    await sync(client);
    expect(presenceOfLastSync(), 'unavailable');
  });

  test('an account without any push rule is not muted', () async {
    final client = _AccountClient(server());

    await sync(client);

    expect(presenceOfLastSync(), isNull);
  });

  test('a request for offline stays offline', () async {
    final client = await account(muted: true);

    await sync(client, requested: PresenceType.offline);

    expect(presenceOfLastSync(), 'offline');
  });

  test('never writes syncPresence, which the push helper reads as '
      '"in the foreground"', () async {
    final client = await account(muted: true);

    await sync(client);

    expect(client.syncPresence, isNull);
  });

  test('the first sync of a cold start waits for the stored account data '
      'before it chooses the presence', () async {
    final loaded = Completer<void>();
    final client = _AccountClient(server(), loading: loaded.future);

    final firstSync = sync(client);
    await pumpEventQueue();
    expect(requests, isEmpty);

    _setMasterRule(client, muted: true);
    loaded.complete();
    await firstSync;

    expect(presenceOfLastSync(), 'unavailable');
  });

  group('the presence set at launch', () {
    test('is unavailable while all notifications are muted', () async {
      final client = await account(muted: true);

      expect(client.ownPresenceType, PresenceType.unavailable);
    });

    test('is online once they are on again', () async {
      final client = await account(muted: true);
      _setMasterRule(client, muted: false);

      expect(client.ownPresenceType, PresenceType.online);
    });
  });
}
