import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/pages/chat/events/message/message_content_with_timestamp_builder.dart';
import 'package:twake_chat/pages/chat/events/message/message_context_menu_action.dart';

import '../../../../lenient_database.dart';

late Room _room;

Event _ownReply() => Event(
  senderId: _room.client.userID!,
  type: EventTypes.Message,
  room: _room,
  eventId: r'$reply',
  status: EventStatus.synced,
  content: {'msgtype': MessageTypes.Text, 'body': 'Bring the notes'},
  originServerTs: DateTime.utc(2026, 12, 4),
);

List<MessageContextMenuAction> _menuOf({required bool canMoveToThread}) =>
    MessageContentWithTimestampBuilder.singleMessageContextMenuOf(
      _ownReply(),
      canReply: true,
      canStartThread: true,
      canMoveToThread: canMoveToThread,
      canEdit: false,
      canSeeEditHistory: false,
      isSaved: false,
      canSeeSeenBy: false,
      canTranslate: false,
    );

void main() {
  setUpAll(() async => _room = await getLenientRoom('!move:example.com'));

  test('a movable message offers Move to thread right after Start thread', () {
    final menu = _menuOf(canMoveToThread: true);

    expect(
      menu.indexOf(MessageContextMenuAction.moveToThread),
      menu.indexOf(MessageContextMenuAction.startThread) + 1,
    );
  });

  test('a message that cannot move offers no Move to thread', () {
    expect(
      _menuOf(canMoveToThread: false),
      isNot(contains(MessageContextMenuAction.moveToThread)),
    );
  });
}
