import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/scribe/entities/scribe_room.dart';
import 'package:twake_chat/pages/chat/events/message/message_content_with_timestamp_builder.dart';
import 'package:twake_chat/pages/chat/events/message/message_context_menu_action.dart';
import 'package:twake_chat/utils/platform_infos.dart';

import '../../../../lenient_database.dart';

late Room _room;

const _clearRoom = ScribeRoom(
  isEncrypted: false,
  isDirect: false,
  scribeEnabled: false,
);

const _encryptedDirectRoom = ScribeRoom(
  isEncrypted: true,
  isDirect: true,
  scribeEnabled: true,
);

Event _text({String senderId = '@bob:example.com'}) => Event(
  senderId: senderId,
  type: EventTypes.Message,
  room: _room,
  eventId: r'$text',
  status: EventStatus.synced,
  content: {'msgtype': MessageTypes.Text, 'body': 'Hola'},
  originServerTs: DateTime.utc(2026, 12, 1),
);

void _setOwnPowerLevel(int ownLevel) => _room.setState(
  Event(
    senderId: '@bob:example.com',
    type: EventTypes.RoomPowerLevels,
    room: _room,
    eventId: 'power-levels',
    stateKey: '',
    content: {
      'redact': 50,
      'events_default': 0,
      'users_default': 0,
      'users': {_room.client.userID!: ownLevel},
    },
    originServerTs: DateTime.utc(2026, 12, 1),
  ),
);

bool _canTranslate(
  Event event, {
  bool isDriveConfigured = true,
  ScribeRoom? scribeRoom = _clearRoom,
}) => MessageContentWithTimestampBuilder.canTranslateOf(
  event,
  isDriveConfigured: isDriveConfigured,
  scribeRoom: scribeRoom,
);

List<MessageContextMenuAction> _menuOf(
  Event event, {
  required bool canTranslate,
}) => MessageContentWithTimestampBuilder.singleMessageContextMenuOf(
  event,
  canReply: true,
  canStartThread: true,
  canMoveToThread: false,
  canEdit: false,
  canSeeEditHistory: false,
  isSaved: false,
  canSeeSeenBy: false,
  canTranslate: canTranslate,
);

void main() {
  setUpAll(() async => _room = await getLenientRoom('!translate:example.com'));

  setUp(() => _setOwnPowerLevel(100));

  test('a text of someone else in a clear room offers Translate', () {
    final event = _text();

    expect(
      _menuOf(event, canTranslate: _canTranslate(event)),
      contains(MessageContextMenuAction.translate),
    );
  });

  test('Translate comes right after Copy', () {
    final event = _text();
    final menu = _menuOf(event, canTranslate: _canTranslate(event));

    expect(
      menu.indexOf(MessageContextMenuAction.translate),
      menu.indexOf(MessageContextMenuAction.copy) +
          (PlatformInfos.isMobile ? 2 : 1),
    );
  });

  test('an encrypted direct room offers no Translate', () {
    final event = _text();

    expect(_canTranslate(event, scribeRoom: _encryptedDirectRoom), isFalse);
  });

  test('a room not loaded yet offers no Translate', () {
    final event = _text();

    expect(_canTranslate(event, scribeRoom: null), isFalse);
  });

  test('an own message offers no Translate', () {
    final event = _text(senderId: _room.client.userID!);

    expect(_canTranslate(event), isFalse);
  });

  test('without Drive configured there is no Translate', () {
    final event = _text();

    expect(_canTranslate(event, isDriveConfigured: false), isFalse);
  });

  test('a message that cannot be translated keeps its menu unchanged', () {
    final event = _text();

    expect(_menuOf(event, canTranslate: false), [
      MessageContextMenuAction.reply,
      MessageContextMenuAction.startThread,
      MessageContextMenuAction.forward,
      MessageContextMenuAction.copy,
      if (PlatformInfos.isMobile) MessageContextMenuAction.copyLink,
      MessageContextMenuAction.report,
      MessageContextMenuAction.select,
      MessageContextMenuAction.pin,
      MessageContextMenuAction.save,
      MessageContextMenuAction.delete,
    ]);
  });

  test('Translate sits on the first page of the menu', () {
    final pages = MessageContextMenuAction.pagesOf(const [
      MessageContextMenuAction.reply,
      MessageContextMenuAction.forward,
      MessageContextMenuAction.copy,
      MessageContextMenuAction.copyLink,
      MessageContextMenuAction.translate,
      MessageContextMenuAction.delete,
    ]);

    expect(pages.first, contains(MessageContextMenuAction.translate));
    expect(pages.last, isNot(contains(MessageContextMenuAction.translate)));
  });
}
