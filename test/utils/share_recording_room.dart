import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';

class RecordingRoom extends Fake implements Room {
  RecordingRoom(String id, Client client)
    : _room = Room(id: id, client: client, membership: Membership.join);

  final Room _room;
  final sent = <Map<String, dynamic>>[];

  @override
  String get id => _room.id;

  @override
  Client get client => _room.client;

  @override
  Membership get membership => _room.membership;

  @override
  bool get isAbandonedDMRoom => _room.isAbandonedDMRoom;

  @override
  bool get canSendDefaultMessages => _room.canSendDefaultMessages;

  @override
  StrippedStateEvent? getState(String type, [String stateKey = '']) =>
      _room.getState(type, stateKey);

  @override
  void setState(StrippedStateEvent state) => _room.setState(state);

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName != #sendEvent) {
      return super.noSuchMethod(invocation);
    }
    sent.add(invocation.positionalArguments.first as Map<String, dynamic>);
    return Future<String?>.value('event');
  }
}

RecordingRoom addRecordingRoom(Client client, String id) {
  final room = RecordingRoom(id, client);
  client.rooms.add(room);
  return room;
}
