import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/archived_rooms/datasources_impl/archived_rooms_datasource_impl.dart';
import 'package:twake_chat/data/archived_rooms/datasources_impl/archived_rooms_datasource_impl.provider.dart';
import 'package:twake_chat/data/archived_rooms/datasources_impl/signed_out_archived_rooms.dart';
import 'package:twake_chat/domain/archived_rooms/entities/archive_snapshot.dart';
import 'package:twake_chat/domain/archived_rooms/exceptions/archived_rooms_exception.dart';
import 'package:twake_chat/domain/archived_rooms/usecases/forget_archived_room_usecase.provider.dart';
import 'package:twake_chat/domain/archived_rooms/usecases/rejoin_archived_room_usecase.provider.dart';
import 'package:twake_chat/domain/archived_rooms/usecases/watch_archived_rooms_usecase.provider.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

import '../../fixtures/fake_archive_client.dart';

void main() {
  ProviderContainer containerFor(Client? client) => ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [activeMatrixClientProvider.overrideWithValue(client)],
  );

  List<Object?> portsOf(ProviderContainer container) => [
    container.read(archivedRoomsReaderProvider),
    container.read(archivedRoomsWatcherProvider),
    container.read(archivedRoomJoinerProvider),
    container.read(archivedRoomForgetterProvider),
  ];

  test('the archive follows the source of the active account', () async {
    final client = FakeArchiveClient();
    final container = containerFor(client);
    final snapshots = <ArchiveSnapshot>[];

    expect(
      portsOf(container),
      everyElement(isA<ArchivedRoomsDatasourceImpl>()),
    );
    final subscription = container
        .read(watchArchivedRoomsUseCaseProvider)
        .execute()
        .listen(snapshots.add);
    addTearDown(subscription.cancel);
    await pumpEventQueue();
    final shown = snapshots.length;
    client.rooms.add(FakeArchiveRoom('!a', client));
    client.onSync.add(SyncUpdate(nextBatch: '1'));
    await pumpEventQueue();

    expect(snapshots.first.accountId, myUserId);
    expect(snapshots, hasLength(shown + 1));
  });

  test('with nobody signed in the archive says so', () async {
    final container = containerFor(null);

    expect(portsOf(container), everyElement(isA<SignedOutArchivedRooms>()));
    await expectLater(
      container.read(watchArchivedRoomsUseCaseProvider).execute(),
      emitsError(isA<ArchivedRoomsNoAccountException>()),
    );
  });

  test(
    'a switch of account moves the archive to the new account',
    _accountSwitchTest,
  );
}

Future<void> _accountSwitchTest() async {
  final first = FakeArchiveClient();
  final second = FakeArchiveClient()..userID = '@other:example.org';
  Client? active = first;
  final container = ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [activeMatrixClientProvider.overrideWith((ref) => active)],
  );
  final watch = container.listen(watchArchivedRoomsUseCaseProvider, (_, _) {});
  final rejoin = container.listen(rejoinArchivedRoomUseCaseProvider, (_, _) {});
  final forget = container.listen(forgetArchivedRoomUseCaseProvider, (_, _) {});

  active = second;
  container.invalidate(activeMatrixClientProvider);
  await rejoin.read().execute('!a');
  await forget.read().execute('!b');
  final snapshot = await watch.read().execute().first;

  expect(snapshot.accountId, '@other:example.org');
  expect(second.calls.where((call) => call != 'loadArchive'), [
    'join !a',
    'wait !a',
    'forget !b',
  ]);
  expect(first.calls, isEmpty);
}
