import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/saved_messages/datasources_impl/saved_message_items_datasource_impl.dart';
import 'package:twake_chat/domain/model/activity/activity_item.dart';
import 'package:twake_chat/domain/saved_messages/entities/saved_message_ref.dart';

const _roomId = '!room:example.org';
const _eventId = r'$saved';
const _rootId = r'$root';
const _bob = '@bob:example.org';

class _FakeClient extends Fake implements Client {
  final Map<String, Room> known = {};

  @override
  Room? getRoomById(String id) => known[id];

  @override
  bool get encryptionEnabled => false;

  @override
  bool get formatLocalpart => true;

  @override
  bool get mxidLocalPartFallback => true;
}

class _FakeRoom extends Fake implements Room {
  _FakeRoom(this.client);

  @override
  final Client client;

  Future<Event?> Function(String eventId) answer = (_) async => null;

  final List<String> asked = [];

  @override
  String get id => _roomId;

  @override
  String getLocalizedDisplayname([
    MatrixLocalizations i18n = const MatrixDefaultLocalizations(),
  ]) => 'Team';

  @override
  Future<Event?> getEventById(String eventID) {
    asked.add(eventID);
    return answer(eventID);
  }

  @override
  User unsafeGetUserFromMemoryOrFallback(String mxID) => User(
    mxID,
    room: this,
    displayName: 'Bob',
    avatarUrl: 'mxc://example.org/bob',
  );
}

void main() {
  final savedAt = DateTime.fromMillisecondsSinceEpoch(1764000000000);
  final ref = SavedMessageRef(
    roomId: _roomId,
    eventId: _eventId,
    savedAt: savedAt,
  );
  late _FakeClient client;
  late _FakeRoom room;

  Event message({Map<String, Object?> relatesTo = const {}}) => Event(
    type: EventTypes.Message,
    content: {
      'msgtype': 'm.text',
      'body': 'hello',
      if (relatesTo.isNotEmpty) 'm.relates_to': relatesTo,
    },
    eventId: _eventId,
    senderId: _bob,
    originServerTs: DateTime.utc(2026, 11, 9),
    room: room,
  );

  ActivityItem notLoaded({required String roomName}) => ActivityItem(
    kind: ActivityKind.saved,
    roomId: _roomId,
    roomName: roomName,
    time: savedAt,
    authorName: '',
    eventId: _eventId,
    isInLoadedHistory: false,
  );

  setUp(() {
    client = _FakeClient();
    room = _FakeRoom(client);
    client.known[_roomId] = room;
  });

  test(
    'a saved message reads as an item of that message, at its save time',
    () async {
      room.answer = (_) async => message();

      final item = await SavedMessageItemsDatasourceImpl(
        client,
      ).activityItemOf(ref);

      expect(
        item,
        ActivityItem(
          kind: ActivityKind.saved,
          roomId: _roomId,
          roomName: 'Team',
          time: savedAt,
          authorName: 'Bob',
          authorAvatarUrl: Uri.parse('mxc://example.org/bob'),
          quote: 'hello',
          eventId: _eventId,
        ),
      );
      expect(room.asked, [_eventId]);
    },
  );

  test('a saved reply in a thread carries the root of its thread', () async {
    room.answer = (_) async => message(
      relatesTo: {
        'rel_type': RelationshipTypes.thread,
        'event_id': _rootId,
        'is_falling_back': true,
      },
    );

    final item = await SavedMessageItemsDatasourceImpl(
      client,
    ).activityItemOf(ref);

    expect(item.threadRootId, _rootId);
    expect(item.isInLoadedHistory, isTrue);
  });

  test(
    'a message the server does not find reads as not loaded, in its room',
    () async {
      room.answer = (_) async => null;

      final item = await SavedMessageItemsDatasourceImpl(
        client,
      ).activityItemOf(ref);

      expect(item, notLoaded(roomName: 'Team'));
    },
  );

  test(
    'a message the server fails to give reads as not loaded, in its room',
    () async {
      room.answer = (_) async => throw MatrixException.fromJson({
        'errcode': 'M_FORBIDDEN',
        'error': 'Not allowed',
      });

      final item = await SavedMessageItemsDatasourceImpl(
        client,
      ).activityItemOf(ref);

      expect(item, notLoaded(roomName: 'Team'));
    },
  );

  test(
    'a room this account does not know reads as not loaded, unnamed',
    () async {
      client.known.clear();

      final item = await SavedMessageItemsDatasourceImpl(
        client,
      ).activityItemOf(ref);

      expect(item, notLoaded(roomName: ''));
      expect(room.asked, isEmpty);
    },
  );

  test(
    'without an account a saved message reads as not loaded, unnamed',
    () async {
      final item = await const SavedMessageItemsDatasourceImpl(
        null,
      ).activityItemOf(ref);

      expect(item, notLoaded(roomName: ''));
    },
  );
}
