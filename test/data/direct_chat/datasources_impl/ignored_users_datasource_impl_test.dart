import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:twake_chat/data/direct_chat/datasources_impl/ignored_users_datasource_impl.dart';
import 'package:twake_chat/domain/direct_chat/exceptions/unblock_user_exception.dart';

class _FakeClient extends Fake implements Client {
  @override
  List<String> ignoredUsers = [];

  @override
  final onSync = CachedStreamController<SyncUpdate>();

  @override
  String? get userID => '@me:server';

  final saved = <(String, String)>[];
  Map<String, Object?>? savedContent;
  Object? saveError;

  @override
  Future<void> setAccountData(
    String userId,
    String type,
    Map<String, Object?> body,
  ) async {
    if (saveError case final error?) throw error;
    saved.add((userId, type));
    savedContent = body;
  }
}

SyncUpdate _accountDataSync(String type) => SyncUpdate(
  nextBatch: '',
  accountData: [BasicEvent(type: type, content: const {})],
);

void _unblockTests() {
  group('unblock', () {
    const alice = '@alice:server';
    const bob = '@bob:server';
    late _FakeClient client;

    setUp(() => client = _FakeClient()..ignoredUsers = [alice, bob]);

    Future<void> unblock(String userId) =>
        IgnoredUsersDatasourceImpl(client).unblock(userId);

    test('saves the list without the user and keeps the others', () async {
      await unblock(alice);

      expect(client.saved, [('@me:server', 'm.ignored_user_list')]);
      expect(client.savedContent, {
        'ignored_users': {bob: <String, Object?>{}},
      });
    });

    test('refuses an id that is not a Matrix ID', () async {
      await expectLater(
        unblock('alice'),
        throwsA(isA<UnblockUserInvalidIdException>()),
      );
      expect(client.saved, isEmpty);
    });

    test('refuses a user who is not in the list', () async {
      await expectLater(
        unblock('@eve:server'),
        throwsA(isA<UnblockUserNotBlockedException>()),
      );
      expect(client.saved, isEmpty);
    });

    test('types a missing permission', () async {
      client.saveError = MatrixException.fromJson({'errcode': 'M_FORBIDDEN'});

      await expectLater(
        unblock(alice),
        throwsA(isA<UnblockUserForbiddenException>()),
      );
    });

    test('types any other failure and keeps its cause', () async {
      final error = MatrixException.fromJson({'errcode': 'M_LIMIT_EXCEEDED'});
      client.saveError = error;

      await expectLater(
        unblock(alice),
        throwsA(
          isA<UnblockUserFailedException>().having(
            (e) => e.cause,
            'cause',
            same(error),
          ),
        ),
      );
    });
  });
}

void main() {
  const alice = '@alice:server';
  late _FakeClient client;
  late List<bool> values;

  setUp(() {
    client = _FakeClient();
    values = [];
  });

  Future<StreamSubscription<bool>> watch() async {
    final subscription = IgnoredUsersDatasourceImpl(
      client,
    ).watchIsIgnored(alice).listen(values.add);
    await pumpEventQueue();
    return subscription;
  }

  test('emits the current value first', () async {
    client.ignoredUsers = [alice];
    final subscription = await watch();
    addTearDown(subscription.cancel);

    expect(values, [true]);
  });

  test('re-reads the list when the ignored user list changes', () async {
    final subscription = await watch();
    addTearDown(subscription.cancel);

    client.ignoredUsers = [alice];
    client.onSync.add(_accountDataSync('m.ignored_user_list'));
    await pumpEventQueue();

    expect(values, [false, true]);
  });

  test('ignores other account data', () async {
    final subscription = await watch();
    addTearDown(subscription.cancel);

    client.ignoredUsers = [alice];
    client.onSync.add(_accountDataSync('m.direct'));
    await pumpEventQueue();

    expect(values, [false]);
  });

  test('is not ignored without an active client', () async {
    final values = await const IgnoredUsersDatasourceImpl(
      null,
    ).watchIsIgnored(alice).toList();

    expect(values, [false]);
  });

  _unblockTests();
}
