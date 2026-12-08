import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' as http_testing;
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/private_receipts/datasources_impl/private_receipts_source_impl.dart';
import 'package:twake_chat/domain/private_receipts/exceptions/private_receipts_exception.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/twake_client.dart';

import '../../../fake_client.dart';

const _type = 'app.twake.chat.private_receipts';

class _SyncedClient extends TwakeClient {
  _SyncedClient({required super.httpClient})
    : super('testclient', database: MockDatabase());

  String? since = 's0';

  @override
  String? get prevBatch => since;

  @override
  String? get userID => '@me:example.org';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<http.Request> requests;
  late int status;
  late _SyncedClient client;
  late PrivateReceiptsSourceImpl source;

  setUp(() {
    requests = [];
    status = 200;
    client = _SyncedClient(
      httpClient: http_testing.MockClient((request) async {
        requests.add(request);
        return status == 200
            ? http.Response('{}', 200)
            : http.Response('{"errcode":"M_UNKNOWN","error":"no"}', status);
      }),
    );
    client.baseUri = Uri.parse('https://example.org');
    client.bearerToken = 'token';
    source = PrivateReceiptsSourceImpl(client);
  });

  Future<void> sync(bool enabled) => client.handleSync(
    SyncUpdate(
      nextBatch: 's1',
      accountData: [
        BasicEvent(type: _type, content: {'enabled': enabled}),
      ],
    ),
  );

  test('watch gives the stored value, then each change', () async {
    final values = <bool>[];
    final watching = source.watch().listen(values.add);
    await pumpEventQueue();

    await sync(true);
    await pumpEventQueue();
    await sync(true);
    await pumpEventQueue();
    await sync(false);
    await pumpEventQueue();

    expect(values, [false, true, false]);
    await watching.cancel();
  });

  test('watch gives nothing without an account', () async {
    expect(await const PrivateReceiptsSourceImpl(null).watch().toList(), []);
  });

  test('save writes the account data of this account', () async {
    await source.save(enabled: true);

    expect(
      requests.single.url.path,
      '/_matrix/client/v3/user/%40me%3Aexample.org/account_data/$_type',
    );
    expect(jsonDecode(requests.single.body), {'enabled': true});
  });

  test('a receipt after turning on is private before any echo', () async {
    await sync(false);
    await pumpEventQueue();

    await source.save(enabled: true);
    await client.setReadMarker('!room:example.org', mRead: r'$event');

    expect(jsonDecode(requests.last.body), {'m.read.private': r'$event'});
  });

  test('a refused save keeps the value and throws', () async {
    status = 500;

    await expectLater(
      source.save(enabled: true),
      throwsA(isA<PrivateReceiptsSaveFailed>()),
    );

    expect(client.accountData[_type], isNull);
  });

  test('save is refused before the first sync', () async {
    client.since = null;

    await expectLater(
      source.save(enabled: true),
      throwsA(isA<PrivateReceiptsSaveFailed>()),
    );

    expect(requests, isEmpty);
  });

  test('save is refused without an account', () async {
    await expectLater(
      const PrivateReceiptsSourceImpl(null).save(enabled: true),
      throwsA(isA<PrivateReceiptsSaveFailed>()),
    );
  });
}
