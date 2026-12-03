import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/presentation/extensions/client_extension.dart';

import '../../fake_client.dart';

class _FakeRoom extends Fake implements Room {
  _FakeRoom(this.id, this.membership);

  @override
  final String id;

  @override
  final Membership membership;
}

const _peer = '@alice:fakeServer';

Room _directChat(Client client, {required String id, required bool gone}) {
  final room = Room(
    id: id,
    client: client,
    membership: Membership.join,
    summary: RoomSummary.fromJson({
      'm.heroes': [_peer],
      'm.joined_member_count': gone ? 1 : 2,
      'm.invited_member_count': 0,
    }),
  );
  room.setState(
    Event(
      type: EventTypes.RoomMember,
      content: {'membership': gone ? 'leave' : 'join'},
      stateKey: _peer,
      eventId: '\$member$id',
      senderId: _peer,
      originServerTs: DateTime(2026),
      room: room,
    ),
  );
  client.accountData['m.direct'] = BasicEvent(
    type: 'm.direct',
    content: {
      _peer: [id],
    },
  );
  client.rooms.add(room);
  return room;
}

class _FakeClient extends Fake implements Client {
  _FakeClient(this.rooms);

  @override
  final List<Room> rooms;
}

void main() {
  group('ClientExtension.joinedOrInvitedRooms', () {
    test('keeps joined and invited rooms only', () {
      final client = _FakeClient([
        _FakeRoom('!joined:example.org', Membership.join),
        _FakeRoom('!invited:example.org', Membership.invite),
        _FakeRoom('!left:example.org', Membership.leave),
        _FakeRoom('!banned:example.org', Membership.ban),
        _FakeRoom('!knocked:example.org', Membership.knock),
      ]);

      expect(client.joinedOrInvitedRooms.map((room) => room.id), [
        '!joined:example.org',
        '!invited:example.org',
      ]);
    });

    test('returns an empty list when there are no rooms', () {
      expect(_FakeClient([]).joinedOrInvitedRooms, isEmpty);
    });
  });

  group('ClientExtension.directChatToOpen', () {
    late Client client;

    setUp(() async {
      client = await getClient();
    });

    test('opens a live direct chat', () {
      _directChat(client, id: '!dmLive', gone: false);

      expect(client.directChatToOpen(_peer), '!dmLive');
    });

    test('starts a draft when the other person left the direct chat', () {
      _directChat(client, id: '!dmGone', gone: true);

      expect(client.getDirectChatFromUserId(_peer), '!dmGone');
      expect(client.directChatToOpen(_peer), isNull);
    });

    test('starts a draft when there is no direct chat', () {
      expect(client.directChatToOpen('@nobody:fakeServer'), isNull);
    });
  });
}
