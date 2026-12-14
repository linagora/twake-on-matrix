import 'dart:typed_data';

import 'package:matrix/matrix.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:twake_chat/event/twake_event_types.dart';
import 'package:twake_chat/presentation/model/chat/chat_router_input_argument.dart';
import 'package:twake_chat/utils/share_to_target.dart';
import 'package:twake_chat/widgets/set_active_client_state.dart';

import '../fake_client.dart';
import 'share_recording_room.dart';

export 'share_recording_room.dart';

/// The day the share specs live on.
final testNow = DateTime.utc(2026, 12, 11, 12);

/// A signed-in account that never syncs: only its user id and rooms matter.
class FakeAccount extends Client {
  FakeAccount(this._id) : super('account-$_id', database: MockDatabase());
  final String _id;

  @override
  String? get userID => _id;
}

void setRoomState(Room room, String type, Map<String, Object?> content) =>
    room.setState(
      Event(
        eventId: '\$$type${room.id}',
        stateKey: '',
        type: type,
        content: content,
        room: room,
        senderId: '@x:example.org',
        originServerTs: testNow,
      ),
    );

/// Only moderators post in [room] (a read-only announcement room).
void makeReadOnly(Room room) =>
    setRoomState(room, EventTypes.RoomPowerLevels, {'events_default': 50});

/// [room] was upgraded: it points at its successor.
void makeUpgraded(Room room) => setRoomState(room, EventTypes.RoomTombstone, {
  'body': 'upgraded',
  'replacement_room': '!new:example.org',
});

/// Adds a room to [client]; [lastActivity] null = no message at all.
Room addTestRoom(
  Client client,
  String id, {
  DateTime? lastActivity,
  Membership membership = Membership.join,
}) {
  final room = Room(id: id, client: client, membership: membership);
  setName(room, 'A room');
  if (lastActivity != null) setLastActivity(room, lastActivity);
  client.rooms.add(room);
  return room;
}

void setName(Room room, String name) =>
    setRoomState(room, EventTypes.RoomName, {'name': name});

void setAvatar(Room room, Uri avatar) =>
    setRoomState(room, EventTypes.RoomAvatar, {'url': avatar.toString()});

/// [room] is a space, not a chat.
void makeSpace(Room room) =>
    setRoomState(room, EventTypes.RoomCreate, {'type': 'm.space'});

void makeFavourite(Room room) {
  room.roomAccountData['m.tag'] = BasicEvent(
    type: 'm.tag',
    content: {
      'tags': {'m.favourite': <String, Object?>{}},
    },
  );
}

void setLastActivity(Room room, DateTime at) {
  room.lastEvent = Event(
    eventId: '\$msg${room.id}',
    type: EventTypes.Message,
    content: {'msgtype': 'm.text', 'body': 'hi'},
    room: room,
    senderId: '@x:example.org',
    originServerTs: at,
  );
}

PendingShare text(String body) =>
    PendingShare(content: {'msgtype': 'm.text', 'body': body});

PendingShare file(String name) => PendingShare(
  files: [
    {
      'msgtype': TwakeEventTypes.shareFileEventType,
      'file': MatrixFile(bytes: Uint8List(1), name: name),
    },
  ],
);

Future<SetActiveClientState> never(Client _) =>
    throw StateError('no account switch expected');

List<String?> fileNames(RoomRoute? route) =>
    ((route?.$extra as ChatRouterInputArgument).data as List)
        .map((f) => (f as MatrixFile).name)
        .toList();

List<Object?> bodies(RecordingRoom room) =>
    room.sent.map((c) => c['body']).toList();
