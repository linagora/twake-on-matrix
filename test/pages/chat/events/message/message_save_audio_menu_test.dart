// #1590: an audio is saved from its menu on iOS, as it already is on Android.
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/pages/chat/events/message/message_content_with_timestamp_builder.dart';
import 'package:twake_chat/pages/chat/events/message/message_context_menu_action.dart';
import 'package:twake_chat/utils/platform_infos.dart';

import '../../../../lenient_database.dart';

late Room _room;

Event _attachment(String msgtype, {bool uploaded = true}) => Event(
  senderId: '@bob:example.com',
  type: EventTypes.Message,
  room: _room,
  eventId: '\$$msgtype',
  status: EventStatus.synced,
  content: {
    'msgtype': msgtype,
    'body': 'a.mp3',
    if (uploaded) 'url': 'mxc://example.com/a',
  },
  originServerTs: DateTime.utc(2026, 12, 9),
);

List<MessageContextMenuAction> _menuOf(Event event) =>
    MessageContentWithTimestampBuilder.singleMessageContextMenuOf(
      event,
      canReply: true,
      canStartThread: true,
      canMoveToThread: false,
      canEdit: false,
      canSeeEditHistory: false,
      isSaved: false,
      canSeeSeenBy: false,
      canTranslate: false,
    );

void main() {
  setUpAll(() async => _room = await getLenientRoom('!save:example.com'));

  setUp(() => PlatformInfos.isTestingForIOS = true);

  tearDown(() => PlatformInfos.isTestingForIOS = false);

  test('an audio offers to be saved on iOS', () {
    expect(
      _menuOf(_attachment(MessageTypes.Audio)),
      contains(MessageContextMenuAction.saveToDownload),
    );
  });

  test('an audio still uploading does not offer to be saved on iOS', () {
    expect(
      _menuOf(_attachment(MessageTypes.Audio, uploaded: false)),
      isNot(contains(MessageContextMenuAction.saveToDownload)),
    );
  });

  test('another file still opens to be saved on iOS', () {
    expect(
      _menuOf(_attachment(MessageTypes.File)),
      isNot(contains(MessageContextMenuAction.saveToDownload)),
    );
  });
}
