import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:twake_chat/data/presence/datasources/own_presence_datasource.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/do_not_disturb_publisher.dart';

class _OwnPresence implements OwnPresenceDatasource {
  _OwnPresence(this._client);

  final _Client _client;
  final published = <bool>[];
  Object? error;

  @override
  Future<void> publishDoNotDisturb() async {
    published.add(_client.allPushNotificationsMuted);
    final error = this.error;
    if (error != null) throw error;
  }

  @override
  Future<void> publishStatusMessage(String statusMessage) =>
      throw UnimplementedError();
}

class _Client extends Fake implements Client {
  @override
  final CachedStreamController<BasicEvent> onAccountData =
      CachedStreamController();

  @override
  Future<void>? accountDataLoading = Future.value();

  bool isLoggedIn = true;

  @override
  bool isLogged() => isLoggedIn;

  @override
  bool allPushNotificationsMuted = false;

  void setMuted({required bool muted}) {
    allPushNotificationsMuted = muted;
    onAccountData.add(BasicEvent(type: EventTypes.PushRules, content: {}));
  }
}

void main() {
  late _Client client;
  late _OwnPresence ownPresence;
  late DoNotDisturbPublisher publisher;

  setUp(() {
    client = _Client();
    ownPresence = _OwnPresence(client);
    publisher = DoNotDisturbPublisher(client, ownPresence);
    addTearDown(publisher.cancel);
  });

  test('publishes the rule of the account at start', () async {
    client.allPushNotificationsMuted = true;

    publisher.start();
    await pumpEventQueue();

    expect(ownPresence.published, [true]);
  });

  test('waits for the stored account data before the first publish', () async {
    final loaded = Completer<void>();
    client.accountDataLoading = loaded.future;

    publisher.start();
    await pumpEventQueue();
    expect(ownPresence.published, isEmpty);

    loaded.complete();
    await pumpEventQueue();

    expect(ownPresence.published, [false]);
  });

  test('publishes each change of the rule', () async {
    publisher.start();
    await pumpEventQueue();

    client.setMuted(muted: true);
    await pumpEventQueue();
    client.setMuted(muted: false);
    await pumpEventQueue();

    expect(ownPresence.published, [false, true, false]);
  });

  test('ignores the other account data', () async {
    publisher.start();
    await pumpEventQueue();

    client.onAccountData.add(BasicEvent(type: 'm.direct', content: {}));
    await pumpEventQueue();

    expect(ownPresence.published, [false]);
  });

  test('publishes again after a failure', () async {
    ownPresence.error = Exception('no network');
    publisher.start();
    await pumpEventQueue();

    ownPresence.error = null;
    client.setMuted(muted: false);
    await pumpEventQueue();

    expect(ownPresence.published, [false, false]);
  });

  test('lets a programming error through', () async {
    ownPresence.error = StateError('bug');
    final errors = <Object>[];

    await runZonedGuarded(() async {
      publisher.start();
      await pumpEventQueue();
    }, (error, _) => errors.add(error));

    expect(errors, [isA<StateError>()]);
  });

  test('publishes nothing once cancelled', () async {
    publisher.start();
    await pumpEventQueue();
    await publisher.cancel();

    client.setMuted(muted: true);
    await pumpEventQueue();

    expect(ownPresence.published, [false]);
  });

  test(
    'publishes nothing when cancelled while the account data loads',
    () async {
      final loaded = Completer<void>();
      client.accountDataLoading = loaded.future;
      publisher.start();
      await pumpEventQueue();

      await publisher.cancel();
      loaded.complete();
      await pumpEventQueue();

      expect(ownPresence.published, isEmpty);
    },
  );

  test('publishes nothing for a logged out account', () async {
    client.isLoggedIn = false;

    publisher.start();
    await pumpEventQueue();

    expect(ownPresence.published, isEmpty);
  });
}
