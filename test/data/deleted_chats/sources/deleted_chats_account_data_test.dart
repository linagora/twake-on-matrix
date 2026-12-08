import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:twake_chat/data/deleted_chats/sources/deleted_chats_account_data.dart';
import 'package:twake_chat/domain/matrix_events/poll_event_types.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/twake_client.dart';

import '../../../fake_client.dart';

const _roomId = '!room:example.org';
const _beforeTs = 1000;

Client _client(Map<String, Object?>? content) {
  final client = Client(
    'deleted-chats-test',
    httpClient: FakeMatrixApi(),
    database: MockDatabase(),
  );
  if (content != null) {
    client.accountData[deletedChatsAccountDataType] = BasicEvent(
      type: deletedChatsAccountDataType,
      content: content,
    );
  }
  return client;
}

const _deleted = {
  _roomId: {'before_ts': _beforeTs},
};

Event _message(Room room, int ts, {EventStatus status = EventStatus.synced}) =>
    Event(
      status: status,
      content: {'body': 'Hello', 'msgtype': MessageTypes.Text},
      type: EventTypes.Message,
      eventId: '\$$ts',
      senderId: '@bob:example.org',
      originServerTs: DateTime.fromMillisecondsSinceEpoch(ts),
      room: room,
    );

Room _room(
  Client client, {
  int? lastEventTs,
  Membership membership = Membership.join,
}) {
  final room = Room(id: _roomId, client: client, membership: membership);
  if (lastEventTs != null) room.lastEvent = _message(room, lastEventTs);
  return room;
}

SyncUpdate _timeline(String id, String type, int ts) => SyncUpdate(
  nextBatch: id,
  rooms: RoomsUpdate(
    join: {
      _roomId: JoinedRoomUpdate(
        timeline: TimelineUpdate(
          events: [
            MatrixEvent(
              type: type,
              content: {'msgtype': MessageTypes.Text, 'body': id},
              eventId: id,
              senderId: '@bob:example.org',
              originServerTs: DateTime.fromMillisecondsSinceEpoch(ts),
            ),
          ],
        ),
      ),
    },
  ),
);

void main() {
  setUpAll(sqfliteFfiInit);

  for (final type in PollEventTypes.starts) {
    test('a newer $type brings a deleted chat back', () async {
      final database = await MatrixSdkDatabase.init(
        'deleted-chats-$type',
        database: await databaseFactoryFfi.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(singleInstance: false),
        ),
        sqfliteFactory: databaseFactoryFfi,
      );
      addTearDown(database.close);
      final client = TwakeClient('deleted-chats-poll', database: database);
      await client.handleSync(_timeline(r'$a', EventTypes.Message, 500));
      client.accountData[deletedChatsAccountDataType] = BasicEvent(
        type: deletedChatsAccountDataType,
        content: _deleted,
      );
      final room = client.getRoomById(_roomId)!;
      expect(client.hidesDeletedChat(room), isTrue);

      await client.handleSync(_timeline(r'$b', type, _beforeTs + 1));

      expect(client.hidesDeletedChat(room), isFalse);
    });
  }

  for (final status in [
    EventStatus.error,
    EventStatus.sending,
    EventStatus.sent,
  ]) {
    test(
      'a ${status.name} message dated before the deletion is not hidden',
      () {
        final room = _room(_client(_deleted));
        final unsynced = _message(room, _beforeTs, status: status);
        room.lastEvent = unsynced;

        expect(unsynced.isDeletedByUser, isFalse);
        expect(room.client.hidesDeletedChat(room), isFalse);
      },
    );
  }

  group('hidesDeletedChat', () {
    test('a room with nothing newer than its deletion is hidden', () {
      final room = _room(_client(_deleted), lastEventTs: _beforeTs);

      expect(room.client.hidesDeletedChat(room), isTrue);
    });

    test('a newer message brings the room back', () {
      final room = _room(_client(_deleted), lastEventTs: _beforeTs + 1);

      expect(room.client.hidesDeletedChat(room), isFalse);
    });

    test('the deletion of one account does not hide the room of another', () {
      final other = _room(_client(null), lastEventTs: _beforeTs);

      expect(other.client.hidesDeletedChat(other), isFalse);
    });

    test('an invitation to a deleted chat is shown', () {
      final room = _room(
        _client(_deleted),
        lastEventTs: _beforeTs,
        membership: Membership.invite,
      );

      expect(room.client.hidesDeletedChat(room), isFalse);
    });

    test('the refreshing placeholder is no activity', () {
      final room = _room(_client(_deleted));
      room.setState(
        Event(
          content: {},
          type: EventTypes.RoomCreate,
          eventId: r'$create',
          senderId: '@bob:example.org',
          originServerTs: DateTime.fromMillisecondsSinceEpoch(1),
          stateKey: '',
          room: room,
        ),
      );
      room.lastEvent = Event(
        content: {},
        type: EventTypes.refreshingLastEvent,
        eventId: r'$refreshing',
        senderId: '@bob:example.org',
        originServerTs: DateTime.fromMillisecondsSinceEpoch(_beforeTs + 1),
        room: room,
      );

      expect(room.client.hidesDeletedChat(room), isTrue);
    });

    final malformed = <String, Object?>{
      'not a map': 'x',
      'without before_ts': <String, Object?>{},
      'with a text before_ts': {'before_ts': '1000'},
      'with an infinite before_ts': {'before_ts': double.infinity},
      'with a null entry': null,
    };
    for (final MapEntry(key: name, value: entry) in malformed.entries) {
      test('an entry $name is ignored', () {
        final room = _room(_client({_roomId: entry}), lastEventTs: 1);

        expect(room.client.hidesDeletedChat(room), isFalse);
      });
    }

    test('a decimal before_ts is read', () {
      final client = _client({
        _roomId: {'before_ts': 1000.0},
      });

      final room = _room(client, lastEventTs: 1000);

      expect(client.hidesDeletedChat(room), isTrue);
    });
  });

  test('an event is deleted up to before_ts, not after', () {
    final room = _room(_client(_deleted));

    expect(_message(room, _beforeTs).isDeletedByUser, isTrue);
    expect(_message(room, _beforeTs + 1).isDeletedByUser, isFalse);
  });

  test('only a sync with the deletions changes them', () {
    SyncUpdate sync(String type) => SyncUpdate(
      nextBatch: '',
      accountData: [BasicEvent(type: type, content: {})],
    );

    expect(sync(deletedChatsAccountDataType).changesDeletedChats, isTrue);
    expect(sync('m.direct').changesDeletedChats, isFalse);
    expect(SyncUpdate(nextBatch: '').changesDeletedChats, isFalse);
  });
}
