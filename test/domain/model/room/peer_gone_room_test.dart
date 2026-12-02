import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/matrix_locals.dart';

import '../../../fake_client.dart';

const _peer = '@alice:fakeServer';

Room _directChat(
  Client client, {
  required String id,
  Membership? peerMembership,
  int joined = 1,
}) {
  final room = Room(
    id: id,
    client: client,
    membership: Membership.join,
    summary: RoomSummary.fromJson({
      'm.heroes': [_peer],
      'm.joined_member_count': joined,
      'm.invited_member_count': 0,
    }),
  );
  if (peerMembership != null) {
    room.setState(
      Event(
        type: EventTypes.RoomMember,
        content: {'membership': peerMembership.name, 'displayname': 'Alice'},
        stateKey: _peer,
        eventId: '\$member$id',
        senderId: _peer,
        originServerTs: DateTime(2026),
        room: room,
      ),
    );
  }
  client.accountData['m.direct'] = BasicEvent(
    type: 'm.direct',
    content: {
      _peer: [id],
    },
  );
  return room;
}

void main() {
  late Client client;

  setUpAll(() async {
    client = await getClient();
  });

  group('a direct chat the other person left', () {
    late Room room;

    setUp(() {
      room = _directChat(client, id: '!gone', peerMembership: Membership.leave);
    });

    test('isGone', () {
      expect(room.isAbandonedDMRoom, isTrue);
    });

    test('takesNoMessageNorReaction', () {
      expect(room.canPostMessages, isFalse);
      expect(room.canSendReactions, isFalse);
    });

    test('isCalledDiscussionWithTheLastKnownName', () {
      final l10n = lookupL10n(const Locale('en'));

      expect(
        room.getLocalizedDisplayname(MatrixLocals(l10n)),
        'Discussion with Alice',
      );
    });
  });

  group('a live direct chat', () {
    test('takesMessagesAndReactions', () {
      final room = _directChat(
        client,
        id: '!live',
        peerMembership: Membership.join,
        joined: 2,
      );

      expect(room.isAbandonedDMRoom, isFalse);
      expect(room.canPostMessages, isTrue);
      expect(room.canSendReactions, isTrue);
    });
  });

  group('a direct chat whose other member is not loaded yet', () {
    test('isNotGone', () {
      final room = _directChat(client, id: '!unloaded');

      expect(room.isAbandonedDMRoom, isFalse);
    });
  });
}
