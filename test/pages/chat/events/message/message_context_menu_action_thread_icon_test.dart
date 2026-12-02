import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/pages/chat/events/message/message_context_menu_action.dart';

import '../../../../fake_client.dart';

/// Need (Clément, 2026-11-29): the thread icon of the app is the one of the
/// web (twake-space-chat `Thread` in src/ds/icons.tsx, Figma « lin_thread »),
/// in the message menu too.
void main() {
  final client = Client(
    'thread-icon-menu-test',
    httpClient: FakeMatrixApi(),
    database: MockDatabase(),
  );
  final event = Event(
    content: {'msgtype': 'm.text', 'body': 'hello'},
    type: EventTypes.Message,
    eventId: r'$root',
    senderId: '@ana:example.org',
    originServerTs: DateTime(2026, 11, 29),
    room: Room(id: '!room:example.org', client: client),
  );

  test('« Start a thread » shows the web thread icon, not a Material one', () {
    expect(
      MessageContextMenuAction.startThread.imagePath(event),
      Assets.images.icThread.path,
    );
    expect(MessageContextMenuAction.startThread.getIcon(event), isNull);
  });
}
