import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';

import '../../fake_client.dart';

class _StoredStates extends MockDatabase {
  final states = <Event>[];

  @override
  Future<List<Event>> getUnimportantRoomEventStatesForRoom(
    List<String> events,
    Room room,
  ) async => states;
}

typedef StateWrite = ({
  String roomId,
  String type,
  String stateKey,
  Map<String, Object?> content,
});

class _RecordingClient extends Client {
  _RecordingClient({
    required this.encryptionEnabled,
    required this.onWrite,
    required super.database,
  }) : super('direct chat');

  @override
  final bool encryptionEnabled;

  final Future<String> Function(StateWrite write) onWrite;

  @override
  Future<String> setRoomStateWithKey(
    String roomId,
    String eventType,
    String stateKey,
    Map<String, Object?> body,
  ) => onWrite((
    roomId: roomId,
    type: eventType,
    stateKey: stateKey,
    content: body,
  ));
}

class DirectChatFixture {
  DirectChatFixture({
    int ownLevel = 100,
    bool hasCrypto = true,
    Membership membership = Membership.join,
  }) {
    client = _RecordingClient(
      encryptionEnabled: hasCrypto,
      onWrite: _answer,
      database: _database,
    )..setUserId(_me);
    room = Room(id: roomId, client: client, membership: membership);
    client.rooms.add(room);
    setPowerLevels(ownLevel: ownLevel);
  }

  static const roomId = '!dm:hs.test';
  static const _me = '@me:hs.test';

  final _database = _StoredStates();

  late final Client client;
  late final Room room;

  final writes = <StateWrite>[];

  Completer<void>? hold;
  MatrixException? refusal;

  Future<String> _answer(StateWrite write) async {
    writes.add(write);
    await hold?.future;
    if (refusal case final refusal?) throw refusal;
    return r'$encryption';
  }

  void refuse(int status, String errcode) => refusal = MatrixException(
    http.Response(jsonEncode({'errcode': errcode, 'error': 'refused'}), status),
  );

  StrippedStateEvent _state(String type, Map<String, Object?> content) =>
      StrippedStateEvent(
        type: type,
        senderId: _me,
        stateKey: '',
        content: content,
      );

  void setPowerLevels({required int ownLevel}) => room.setState(
    _state(EventTypes.RoomPowerLevels, {
      'state_default': 50,
      'events': {EventTypes.Encryption: 100},
      'users': {_me: ownLevel},
    }),
  );

  void setJoinRule(String rule) =>
      room.setState(_state(EventTypes.RoomJoinRules, {'join_rule': rule}));

  void storeHistoryVisibility(String visibility) => _database.states.add(
    Event(
      type: EventTypes.HistoryVisibility,
      content: {'history_visibility': visibility},
      eventId: r'$visibility',
      senderId: _me,
      stateKey: '',
      originServerTs: DateTime.utc(2026),
      room: room,
    ),
  );

  void encrypt() => room.setState(
    _state(EventTypes.Encryption, {
      'algorithm': AlgorithmTypes.megolmV1AesSha2,
    }),
  );

  void sync() => client.onSync.add(SyncUpdate(nextBatch: 'next'));
}
