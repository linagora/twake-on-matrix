import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
// ignore: depend_on_referenced_packages
import 'package:vodozemac/vodozemac.dart' as vod;
import 'package:twake_chat/data/meeting/datasources_impl/room_meetings_datasource_impl.dart';
import 'package:twake_chat/domain/meeting/entities/meeting.dart';
import 'package:twake_chat/domain/meeting/entities/room_meeting.dart';

import '../../../fake_client.dart';

const _roomId = '!team:example.org';
const _pointedId = r'$card';
const _encryption = {'algorithm': AlgorithmTypes.megolmV1AesSha2};

const _content = <String, Object?>{
  'msgtype': 'm.text',
  'body': 'Roadmap review',
  Meeting.contentKey: {
    'title': 'Roadmap review',
    'start': '2026-12-15T09:00:00Z',
    'end': '2026-12-15T10:00:00Z',
    'all_day': false,
  },
};

StrippedStateEvent _state(
  String type,
  String key,
  Map<String, Object?> content,
) => StrippedStateEvent(
  type: type,
  stateKey: key,
  content: content,
  senderId: '@other:example.org',
);

Map<String, Object?> _message(String type, Map<String, Object?> content) => {
  'type': type,
  'event_id': _pointedId,
  'sender': '@other:example.org',
  'origin_server_ts': 2,
  'room_id': _roomId,
  'content': content,
};

const _senderKey = 'aliceCurve25519SenderKey';

class _EncryptedCard {
  _EncryptedCard(this.client);

  final Client client;
  final _session = vod.GroupSession();
  late final String _sessionKey;

  static Future<_EncryptedCard> stored() async {
    final client = await getClient(
      database: await MatrixSdkDatabase.init(
        'room_meetings_datasource_test',
        database: await databaseFactoryFfi.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(singleInstance: false),
        ),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
    final card = _EncryptedCard(client);
    await card._store();
    return card;
  }

  Future<void> _store() async {
    _sessionKey = _session.sessionKey;
    final room = Room(id: _roomId, client: client, membership: Membership.join);
    room
      ..partial = false
      ..setState(_state(EventTypes.Encryption, '', _encryption))
      ..setState(_state(Meeting.contentKey, 'a', {'event_id': _pointedId}));
    client.rooms.add(room);
    await client.database.storeEventUpdate(
      _roomId,
      MatrixEvent.fromJson(_message(EventTypes.Encrypted, _ciphered())),
      EventUpdateType.timeline,
      client,
    );
  }

  Map<String, Object?> _ciphered() => {
    'algorithm': AlgorithmTypes.megolmV1AesSha2,
    'ciphertext': _session.encrypt(
      jsonEncode({
        'type': EventTypes.Message,
        'content': _content,
        'room_id': _roomId,
      }),
    ),
    'device_id': 'ALICEDEVICE',
    'sender_key': _senderKey,
    'session_id': _session.sessionId,
  };

  Future<void> receiveKey() => client.encryption!.keyManager
      .setInboundGroupSession(_roomId, _session.sessionId, _senderKey, {
        'algorithm': AlgorithmTypes.megolmV1AesSha2,
        'room_id': _roomId,
        'session_id': _session.sessionId,
        'session_key': _sessionKey,
      });

  Stream<List<RoomMeeting>> watch() =>
      RoomMeetingsDatasourceImpl(client).watchRoomMeetings(_roomId);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  group('with a pointed event stored encrypted', () {
    test('reads the card once its key is on the device', () async {
      final card = await _EncryptedCard.stored();
      await card.receiveKey();

      final result = await card.watch().first;

      expect(result.single.meeting?.title, 'Roadmap review');
    });

    test('reads again when the key arrives', () async {
      final card = await _EncryptedCard.stored();
      final emissions = card.watch().take(2).toList();
      await pumpEventQueue();

      await card.receiveKey();

      final result = await emissions;
      expect(result.first.single.meeting, isNull);
      expect(result.last.single.meeting?.title, 'Roadmap review');
    });
  });
}
