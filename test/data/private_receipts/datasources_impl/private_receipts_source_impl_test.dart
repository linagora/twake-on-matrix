import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' as http_testing;
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/private_receipts/datasources_impl/private_receipts_source.provider.dart';
import 'package:twake_chat/data/private_receipts/datasources_impl/private_receipts_source_impl.dart';
import 'package:twake_chat/domain/private_receipts/exceptions/private_receipts_exception.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_security/providers/private_receipts_controller.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/twake_client.dart';

import '../../../fake_client.dart';

const _type = 'app.twake.chat.private_receipts';

class _SyncedClient extends TwakeClient {
  _SyncedClient({required super.httpClient})
    : super('testclient', database: MockDatabase());

  String? since = 's0';
  Future<void>? loading;
  Object? echoError;
  Future<void> Function()? beforeEchoError;

  @override
  Future<void>? get accountDataLoading => loading;

  @override
  String? get prevBatch => since;

  @override
  String? get userID => '@me:example.org';

  @override
  Future<void> handleSync(SyncUpdate sync, {Direction? direction}) async {
    if (sync.nextBatch.isEmpty && echoError != null) {
      await beforeEchoError?.call();
      throw echoError!;
    }
    return super.handleSync(sync, direction: direction);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<http.Request> requests;
  late int status;
  late Future<http.Response> Function()? answerSave;
  late Map<String, Object?>? stored;
  late int readStatus;
  late Future<void> Function()? beforeRead;
  late _SyncedClient client;
  late PrivateReceiptsSourceImpl source;

  setUp(() {
    requests = [];
    status = 200;
    answerSave = null;
    stored = null;
    readStatus = 200;
    beforeRead = null;
    client = _SyncedClient(
      httpClient: http_testing.MockClient((request) async {
        requests.add(request);
        if (request.url.path.contains('account_data')) {
          if (request.method == 'GET') {
            final read = stored;
            await beforeRead?.call();
            return read != null && readStatus == 200
                ? http.Response(jsonEncode(read), 200)
                : http.Response('{"errcode":"M_UNKNOWN","error":"no"}', 500);
          }
          stored = jsonDecode(request.body) as Map<String, Object?>;
        }
        if (request.url.path.contains('account_data') && answerSave != null) {
          return answerSave!();
        }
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

  test('watch gives the stored value, then each one synced', () async {
    final values = <bool>[];
    final watching = source.watch().listen(values.add);
    await pumpEventQueue();

    await sync(true);
    await pumpEventQueue();
    await sync(true);
    await pumpEventQueue();
    await sync(false);
    await pumpEventQueue();

    expect(values, [false, true, true, false]);
    await watching.cancel();
  });

  test('watch gives nothing without an account', () async {
    expect(await PrivateReceiptsSourceImpl(null).watch().toList(), []);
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

  Future<Map<String, Object?>> markRead() async {
    await client.setReadMarker('!room:example.org', mRead: r'$event');
    return jsonDecode(requests.last.body) as Map<String, Object?>;
  }

  test(
    'a receipt stays private when the local echo fails after save',
    () async {
      await sync(false);
      client.echoError = Exception('db');

      await source.save(enabled: true);

      expect(await markRead(), {'m.read.private': r'$event'});
    },
  );

  test('watch gives a saved value when its local echo fails', () async {
    final values = <bool>[];
    final watching = source.watch().listen(values.add);
    await pumpEventQueue();
    client.echoError = Exception('db');

    await source.save(enabled: true);
    await pumpEventQueue();
    await sync(false);
    await pumpEventQueue();

    expect(values, [false, true, false]);
    await watching.cancel();
  });

  test('watch stays off when stored account data cannot load', () async {
    final loading = Completer<void>();
    client.loading = loading.future;
    final values = <bool>[];
    final watching = source.watch().listen(values.add);
    loading.completeError(Exception('db'));
    await pumpEventQueue();

    expect(values, [false]);
    await watching.cancel();
  });

  test('watch waits for the stored account data to load', () async {
    final loading = Completer<void>();
    client.loading = loading.future;
    final values = <bool>[];
    final watching = source.watch().listen(values.add);
    await pumpEventQueue();
    expect(values, isEmpty);

    client.accountData[_type] = BasicEvent(
      type: _type,
      content: {'enabled': true},
    );
    loading.complete();
    await pumpEventQueue();

    expect(values, [true]);
    await watching.cancel();
  });

  test('a turn off in flight changes nothing early', () async {
    await sync(false);
    final answer = Completer<http.Response>();
    answerSave = () => answer.future;
    final saving = source.save(enabled: false);

    expect(await markRead(), {'m.read': r'$event'});

    answer.complete(http.Response('{}', 200));
    await saving;
  });

  for (final MapEntry(key: name, value: echoError) in <String, Exception?>{
    'its echo': null,
    'its failed echo': Exception('db'),
  }.entries) {
    test(
      'a late turn off answer and $name keep a newer synced turn on',
      () async {
        await sync(false);
        client.echoError = echoError;
        final answer = Completer<http.Response>();
        answerSave = () => answer.future;
        final saving = source.save(enabled: false);
        await pumpEventQueue();

        await sync(true);
        answer.complete(http.Response('{}', 200));
        await saving;

        expect(await markRead(), {'m.read.private': r'$event'});
      },
    );
  }

  test(
    'a turn on stays private when a stale turn off echo lands during its save',
    () async {
      await sync(false);
      final answer = Completer<http.Response>();
      answerSave = () => answer.future;
      final saving = source.save(enabled: true);
      await pumpEventQueue();

      await sync(false);
      answer.complete(http.Response('{}', 200));
      await saving;

      expect(await markRead(), {'m.read.private': r'$event'});
    },
  );

  test(
    'a turn on answered after a newer synced turn off keeps it off',
    () async {
      await sync(false);
      final answer = Completer<http.Response>();
      answerSave = () => answer.future;
      final saving = source.save(enabled: true);
      await pumpEventQueue();

      stored = {'enabled': false};
      await sync(false);
      answer.complete(http.Response('{}', 200));
      await saving;

      expect(await markRead(), {'m.read': r'$event'});
    },
  );

  for (final MapEntry(key: name, value: status) in <String, int>{
    're-read': 200,
    'failed re-read': 500,
  }.entries) {
    test(
      'a turn on $name keeps a turn off synced while the read runs',
      () async {
        await sync(false);
        readStatus = status;
        final answer = Completer<http.Response>();
        answerSave = () => answer.future;
        final readStarted = Completer<void>();
        final read = Completer<void>();
        beforeRead = () {
          readStarted.complete();
          return read.future;
        };
        final saving = source.save(enabled: true);
        await pumpEventQueue();

        await sync(false);
        answer.complete(http.Response('{}', 200));
        await readStarted.future;
        stored = {'enabled': false};
        await sync(false);
        read.complete();
        await saving;

        expect(await markRead(), {'m.read': r'$event'});
      },
    );
  }

  test(
    'the switch shows a turn off synced while the turn on re-read runs',
    () async {
      await sync(false);
      final container = ProviderContainer.test(
        retry: (_, _) => null,
        overrides: [privateReceiptsSourceProvider.overrideWithValue(source)],
      );
      container.listen(privateReceiptsControllerProvider, (_, _) {});
      await pumpEventQueue();
      final answer = Completer<http.Response>();
      answerSave = () => answer.future;
      final readStarted = Completer<void>();
      final read = Completer<void>();
      beforeRead = () {
        readStarted.complete();
        return read.future;
      };
      final saving = container
          .read(privateReceiptsControllerProvider.notifier)
          .save(enabled: true);
      await pumpEventQueue();

      await sync(false);
      answer.complete(http.Response('{}', 200));
      await readStarted.future;
      stored = {'enabled': false};
      await sync(false);
      read.complete();
      await saving;

      expect(container.read(privateReceiptsControllerProvider).enabled, false);
    },
  );

  test(
    'a turn on stays private when its late answer cannot be checked',
    () async {
      await sync(false);
      readStatus = 500;
      final answer = Completer<http.Response>();
      answerSave = () => answer.future;
      final saving = source.save(enabled: true);
      await pumpEventQueue();

      await sync(false);
      answer.complete(http.Response('{}', 200));
      await saving;

      expect(await markRead(), {'m.read.private': r'$event'});
    },
  );

  test('a failed echo keeps a turn off synced while the echo runs', () async {
    await sync(false);
    final values = <bool>[];
    final watching = source.watch().listen(values.add);
    await pumpEventQueue();
    client.echoError = Exception('db');
    client.beforeEchoError = () => sync(false);

    await source.save(enabled: true);
    await pumpEventQueue();

    expect(await markRead(), {'m.read': r'$event'});
    expect(values, [false, false]);
    await watching.cancel();
  });

  for (final MapEntry(key: name, value: failure)
      in <String, Future<http.Response> Function()>{
        'a rate limit': () async => http.Response(
          '{"errcode":"M_LIMIT_EXCEEDED","retry_after_ms":1000}',
          429,
        ),
        'a timeout': () async => throw TimeoutException('slow'),
        'no network': () async => throw const SocketException('offline'),
      }.entries) {
    test('a turn on failed by $name goes back to public', () async {
      await sync(false);
      answerSave = failure;

      await expectLater(
        source.save(enabled: true),
        throwsA(isA<PrivateReceiptsSaveFailed>()),
      );

      expect(await markRead(), {'m.read': r'$event'});
    });
  }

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
      PrivateReceiptsSourceImpl(null).save(enabled: true),
      throwsA(isA<PrivateReceiptsSaveFailed>()),
    );
  });
}
