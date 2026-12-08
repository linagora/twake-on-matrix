import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/deleted_chats/sources/deleted_chats_account_data.dart';
import 'package:twake_chat/presentation/extensions/client_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/client_room_list_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/filtered_timeline_extension.dart';

import '../../fake_client.dart';

Event _event(Room room, int ts, {String type = EventTypes.Message}) => Event(
  content: {'body': 'Hello', 'msgtype': MessageTypes.Text},
  type: type,
  eventId: '\$${room.id}$ts',
  senderId: '@bob:example.org',
  originServerTs: DateTime.fromMillisecondsSinceEpoch(ts),
  room: room,
);

void main() {
  late Client client;

  Room addRoom(String id, int lastEventTs) {
    final room = Room(id: id, client: client);
    room.lastEvent = _event(room, lastEventTs);
    client.rooms.add(room);
    return room;
  }

  setUp(() {
    client = Client(
      'deleted-chat-visibility-test',
      httpClient: FakeMatrixApi(),
      database: MockDatabase(),
    );
    client.accountData[deletedChatsAccountDataType] = BasicEvent(
      type: deletedChatsAccountDataType,
      content: {
        '!deleted:example.org': {'before_ts': 1000},
        '!revived:example.org': {'before_ts': 1000},
      },
    );
  });

  test('the chat list and the pickers leave out a deleted chat only', () {
    addRoom('!deleted:example.org', 1000);
    addRoom('!revived:example.org', 1001);
    addRoom('!other:example.org', 500);

    final shown = ['!revived:example.org', '!other:example.org'];
    expect(client.listedRooms.map((room) => room.id), shown);
    expect(client.acceptedRooms.map((room) => room.id), shown);
  });

  for (final type in [EventTypes.Message, EventTypes.Encrypted]) {
    test('the timeline hides a deleted $type event only', () {
      final room = addRoom('!revived:example.org', 1001);

      expect(_event(room, 1000, type: type).isVisibleInGui, isFalse);
      expect(_event(room, 1001, type: type).isVisibleInGui, isTrue);
    });
  }

  test('a deleted message stays hidden once redacted', () {
    final room = addRoom('!revived:example.org', 1001);
    final redacted = _event(room, 1000)
      ..setRedactionEvent(_event(room, 2000, type: EventTypes.Redaction));

    expect(redacted.isVisibleInGui, isFalse);
  });
}
