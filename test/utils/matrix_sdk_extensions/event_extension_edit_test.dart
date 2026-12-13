import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/widgets/matrix.dart';

import '../../fake_client.dart';

const _peer = '@alice:fakeServer';

class _FakeMatrixState extends Fake implements MatrixState {
  _FakeMatrixState(this.client);

  @override
  final Client client;

  @override
  List<Client?> get currentClients => [client];

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeMatrixState';
}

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
      content: {'membership': gone ? 'leave' : 'join', 'displayname': 'Alice'},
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

Event _ownQuoteReply(Room room) => Event(
  type: EventTypes.Message,
  content: {
    'msgtype': MessageTypes.Text,
    'body': 'Sure',
    'm.relates_to': {
      'm.in_reply_to': {'event_id': r'$original'},
    },
  },
  eventId: '\$reply${room.id}',
  senderId: room.client.userID!,
  originServerTs: DateTime(2026),
  room: room,
);

void main() {
  late Client client;

  setUpAll(() async {
    client = await getClient();
  });

  test('canEditEvents_ownQuoteReplyInALiveChat_isTrue', () {
    final room = _directChat(client, id: '!live', gone: false);

    expect(
      _ownQuoteReply(room).canEditEvents(_FakeMatrixState(client)),
      isTrue,
    );
  });

  test('canEditEvents_ownQuoteReplyInAChatThePeerLeft_isFalse', () {
    final room = _directChat(client, id: '!gone', gone: true);

    expect(
      _ownQuoteReply(room).canEditEvents(_FakeMatrixState(client)),
      isFalse,
    );
  });
}
