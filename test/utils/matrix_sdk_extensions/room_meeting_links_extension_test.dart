import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/meeting/entities/meeting.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/room_meeting_links_extension.dart';

import '../../fake_client.dart';

void main() {
  late Room room;

  void link(String key, Map<String, Object?> content) => room.setState(
    StrippedStateEvent(
      type: Meeting.contentKey,
      stateKey: key,
      content: content,
      senderId: '@alice:example.com',
    ),
  );

  setUp(() async {
    room = Room(
      client: await getClient(),
      id: '!room:example.com',
      membership: Membership.join,
    );
  });

  test('a room without meeting has no meeting link', () {
    expect(room.meetingLinks, isEmpty);
  });

  test('a room whose meetings were all removed has no meeting link', () {
    link('a', const {});

    expect(room.meetingLinks, isEmpty);
  });

  test('a room with a linked meeting has a meeting link', () {
    link('a', const {});
    link('b', const {'event_id': r'$card'});

    expect(room.meetingLinks.keys, ['b']);
  });
}
