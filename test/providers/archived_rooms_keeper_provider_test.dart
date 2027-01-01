import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/archived_rooms/datasources_impl/archived_rooms_datasource_impl.dart';
import 'package:twake_chat/data/archived_rooms/sources/archived_rooms_keeper.dart';
import 'package:twake_chat/data/archived_rooms/sources/archived_rooms_sessions.dart';
import 'package:twake_chat/data/datasource_impl/new_group/new_group_datasource.provider.dart';
import 'package:twake_chat/data/datasource_impl/new_group/new_group_datasource_impl.dart';
import 'package:twake_chat/data/datasource_impl/spaces/space_datasource.provider.dart';
import 'package:twake_chat/data/datasource_impl/spaces/space_datasource_impl.dart';
import 'package:twake_chat/data/delete_group/datasources_impl/delete_group_datasource_impl.dart';
import 'package:twake_chat/data/delete_group/datasources_impl/delete_group_datasource_impl.provider.dart';
import 'package:twake_chat/data/direct_chat/datasources_impl/direct_chat_datasource_impl.dart';
import 'package:twake_chat/data/direct_chat/datasources_impl/direct_chat_datasource_impl.provider.dart';
import 'package:twake_chat/data/saved_messages_room/datasources_impl/saved_messages_room_datasource.provider.dart';
import 'package:twake_chat/data/saved_messages_room/datasources_impl/saved_messages_room_datasource_impl.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/archived_rooms_keeper_provider.dart';

import '../fixtures/fake_archive_client.dart';
import '../fixtures/fake_retry_time.dart';

class _Accounts extends AccountClients {
  _Accounts(this.clients);

  final List<Client> clients;

  @override
  List<Client> build() => clients;
}

SyncUpdate _left(String roomId, {String? previous}) => SyncUpdate(
  nextBatch: 'n',
  rooms: RoomsUpdate(
    leave: {
      roomId: LeftRoomUpdate(
        timeline: TimelineUpdate(
          events: [
            memberEvent('leave')
              ..unsigned = {
                'prev_content': {'membership': previous},
              },
          ],
        ),
      ),
    },
  ),
);

void main() {
  late FakeArchiveClient client;
  late ProviderContainer container;

  setUp(() {
    client = FakeArchiveClient();
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        accountClientsProvider.overrideWith(() => _Accounts([client])),
      ],
    );
  });

  test('the keeper watches the accounts already signed in', () async {
    final room = FakeArchiveRoom('!a', client);
    client.rooms.add(room);
    container.read(archivedRoomsKeeperProvider);
    await pumpEventQueue();

    room.membership = Membership.leave;
    client.onSync.add(_left('!a'));
    await pumpEventQueue();

    expect(client.serverContent?['rooms'], [containsPair('roomId', '!a')]);
  });

  test('a departure synced before the keeper starts is recorded', () async {
    client.rooms.add(
      FakeArchiveRoom('!a', client, membership: Membership.leave),
    );
    client.onSync.add(_left('!a', previous: 'join'));

    container.read(archivedRoomsKeeperProvider);
    await pumpEventQueue();

    expect(client.serverContent?['rooms'], [containsPair('roomId', '!a')]);
  });

  test(
    'the old departures of an account added later are not recorded',
    () async {
      final added = FakeArchiveClient();
      added.rooms.add(
        FakeArchiveRoom('!a', added, membership: Membership.leave),
      );
      added.onSync.add(_left('!a', previous: 'join'));
      container.read(archivedRoomsKeeperProvider);

      container.read(accountClientsProvider.notifier).state = [client, added];
      await pumpEventQueue();

      expect(added.serverContent, isNull);
    },
  );

  test('a disposed keeper stops watching the accounts', () async {
    final room = FakeArchiveRoom('!a', client);
    client.rooms.add(room);
    container.read(archivedRoomsKeeperProvider);
    await pumpEventQueue();

    container.dispose();
    await pumpEventQueue();
    room.membership = Membership.leave;
    client.onSync.add(_left('!a'));
    await pumpEventQueue();

    expect(client.serverContent, isNull);
  });

  test('every datasource that forgets a room drops it through the keeper', () {
    final keeper = ArchivedRoomsKeeper(
      (client) => ArchivedRoomsDatasourceImpl(
        client,
        ArchivedRoomsSessions(),
        FakeRetryTime().retry,
      ),
    );
    final wired = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        activeMatrixClientProvider.overrideWithValue(client),
        archivedRoomsKeeperProvider.overrideWithValue(keeper),
      ],
    );

    expect([
      (wired.read(deleteGroupDatasourceProvider) as DeleteGroupDatasourceImpl)
          .onForgotten,
      (wired.read(directChatDatasourceProvider) as DirectChatDatasourceImpl)
          .onForgotten,
      (wired.read(savedMessagesRoomDatasourceProvider)
              as SavedMessagesRoomDatasourceImpl)
          .onForgotten,
      (wired.read(newGroupDatasourceProvider) as NewGroupDatasourceImpl)
          .onForgotten,
      (wired.read(spaceDatasourceProvider) as SpaceDatasourceImpl).onForgotten,
    ], everyElement(keeper.dropForgotten));
  });
}
