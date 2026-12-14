import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:twake_chat/domain/presence/entities/person_presence.dart';
import 'package:twake_chat/domain/presence/repositories/presence_repository.dart';
import 'package:twake_chat/domain/presence/usecases/publish_do_not_disturb_usecase.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/do_not_disturb_publisher.dart';

class _Repository implements PresenceRepository {
  final published = <bool>[];
  Exception? error;

  @override
  Stream<PersonPresence?> watchPresence(
    String userId, {
    required bool readFromServer,
  }) => const Stream.empty();

  @override
  Future<void> publishDoNotDisturb({required bool isOn}) async {
    published.add(isOn);
    final error = this.error;
    if (error != null) throw error;
  }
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
  late _Repository repository;
  late DoNotDisturbPublisher publisher;

  setUp(() {
    client = _Client();
    repository = _Repository();
    publisher = DoNotDisturbPublisher(
      client,
      PublishDoNotDisturbUseCase(repository),
    );
    addTearDown(publisher.cancel);
  });

  test('publishes the rule of the account at start', () async {
    client.allPushNotificationsMuted = true;

    publisher.start();
    await pumpEventQueue();

    expect(repository.published, [true]);
  });

  test('waits for the stored account data before the first publish', () async {
    final loaded = Completer<void>();
    client.accountDataLoading = loaded.future;

    publisher.start();
    await pumpEventQueue();
    expect(repository.published, isEmpty);

    loaded.complete();
    await pumpEventQueue();

    expect(repository.published, [false]);
  });

  test('publishes each change of the rule', () async {
    publisher.start();
    await pumpEventQueue();

    client.setMuted(muted: true);
    await pumpEventQueue();
    client.setMuted(muted: false);
    await pumpEventQueue();

    expect(repository.published, [false, true, false]);
  });

  test('publishes again after a failure', () async {
    repository.error = Exception('no network');
    publisher.start();
    await pumpEventQueue();

    repository.error = null;
    client.setMuted(muted: false);
    await pumpEventQueue();

    expect(repository.published, [false, false]);
  });

  test('publishes nothing once cancelled', () async {
    publisher.start();
    await pumpEventQueue();
    await publisher.cancel();

    client.setMuted(muted: true);
    await pumpEventQueue();

    expect(repository.published, [false]);
  });

  test('publishes nothing for a logged out account', () async {
    client.isLoggedIn = false;

    publisher.start();
    await pumpEventQueue();

    expect(repository.published, isEmpty);
  });
}
