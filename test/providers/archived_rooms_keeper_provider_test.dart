import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/archived_rooms_keeper_provider.dart';

import '../fixtures/fake_archive_client.dart';

class _Accounts extends AccountClients {
  _Accounts(this.clients);

  final List<Client> clients;

  @override
  List<Client> build() => clients;
}

SyncUpdate _left(String roomId) => SyncUpdate(
  nextBatch: 'n',
  rooms: RoomsUpdate(
    leave: {
      roomId: LeftRoomUpdate(
        timeline: TimelineUpdate(events: [memberEvent('leave')]),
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
}
