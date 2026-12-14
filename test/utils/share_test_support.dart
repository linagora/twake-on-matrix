import 'dart:typed_data';

import 'package:matrix/matrix.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:twake_chat/event/twake_event_types.dart';
import 'package:twake_chat/presentation/model/chat/chat_router_input_argument.dart';
import 'package:twake_chat/utils/share_to_target.dart';
import 'package:twake_chat/widgets/set_active_client_state.dart';

import '../fake_client.dart';

/// The day the share specs live on.
final testNow = DateTime.utc(2026, 12, 11, 12);

/// A signed-in account that never syncs: only its user id and rooms matter.
class FakeAccount extends Client {
  FakeAccount(this._id) : super('account-$_id', database: MockDatabase());
  final String _id;

  @override
  String? get userID => _id;
}

/// A joined room that records the events sent to it.
class RecordingRoom extends Room {
  RecordingRoom(String id, Client client)
    : super(id: id, client: client, membership: Membership.join);

  final sent = <Map<String, dynamic>>[];

  @override
  Future<String?> sendEvent(
    Map<String, dynamic> content, {
    String type = EventTypes.Message,
    String? txid,
    Event? inReplyTo,
    String? editEventId,
    String? threadRootEventId,
    String? threadLastEventId,
    bool displayPendingEvent = true,
  }) async {
    sent.add(content);
    return 'event';
  }
}

/// A joined [RecordingRoom] of [client].
RecordingRoom addRecordingRoom(Client client, String id) {
  final room = RecordingRoom(id, client);
  client.rooms.add(room);
  return room;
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
  String name = 'A room',
  DateTime? lastActivity,
  Membership membership = Membership.join,
  bool isSpace = false,
  bool favourite = false,
  Uri? avatar,
}) {
  final room = Room(
    id: id,
    client: client,
    membership: membership,
    roomAccountData: favourite
        ? {
            'm.tag': BasicEvent(
              type: 'm.tag',
              content: {
                'tags': {'m.favourite': <String, Object?>{}},
              },
            ),
          }
        : null,
  );
  setRoomState(room, EventTypes.RoomName, {'name': name});
  if (isSpace) setRoomState(room, EventTypes.RoomCreate, {'type': 'm.space'});
  if (avatar != null) {
    setRoomState(room, EventTypes.RoomAvatar, {'url': avatar.toString()});
  }
  if (lastActivity != null) {
    room.lastEvent = Event(
      eventId: '\$msg$id',
      type: EventTypes.Message,
      content: {'msgtype': 'm.text', 'body': 'hi'},
      room: room,
      senderId: '@x:example.org',
      originServerTs: lastActivity,
    );
  }
  client.rooms.add(room);
  return room;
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
