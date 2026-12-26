// #1590 and iPhone feedback: every attachment can be saved on a phone, without
// going through More.
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/pages/chat/events/message/message_content_with_timestamp_builder.dart';
import 'package:twake_chat/pages/chat/events/message/message_context_menu_action.dart';
import 'package:twake_chat/utils/platform_infos.dart';

import '../../../../lenient_database.dart';

late Room _room;

Event _attachment(
  String msgtype, {
  bool uploaded = true,
  bool encrypted = false,
}) => Event(
  senderId: '@bob:example.com',
  type: EventTypes.Message,
  room: _room,
  eventId: '\$$msgtype',
  status: EventStatus.synced,
  content: {
    'msgtype': msgtype,
    'body': 'a',
    if (uploaded && !encrypted) 'url': 'mxc://example.com/a',
    if (uploaded && encrypted) 'file': {'url': 'mxc://example.com/a'},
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

const _saveActions = [
  MessageContextMenuAction.saveToDownload,
  MessageContextMenuAction.saveToGallery,
];

/// The menu must hold [expected] as its only save entry, on the first page.
void _expectSaveRightAfterForward(
  Event event,
  MessageContextMenuAction expected,
) {
  final menu = _menuOf(event);
  expect(menu.where(_saveActions.contains), [expected]);

  final firstPage = MessageContextMenuAction.pagesOf(menu).first;
  expect(
    firstPage.skipWhile((a) => a != MessageContextMenuAction.forward).take(2),
    [MessageContextMenuAction.forward, expected],
  );
}

void main() {
  setUpAll(() async => _room = await getLenientRoom('!save:example.com'));

  tearDown(() {
    PlatformInfos.isTestingForIOS = false;
    PlatformInfos.isTestingForAndroid = false;
  });

  final platforms = <String, void Function()>{
    'iOS': () => PlatformInfos.isTestingForIOS = true,
    'Android': () => PlatformInfos.isTestingForAndroid = true,
  };

  for (final MapEntry(key: platform, value: usePlatform) in platforms.entries) {
    group('on $platform', () {
      setUp(usePlatform);

      for (final msgtype in [MessageTypes.Image, MessageTypes.Video]) {
        test('$msgtype is saved to the gallery from the first page', () {
          _expectSaveRightAfterForward(
            _attachment(msgtype),
            MessageContextMenuAction.saveToGallery,
          );
        });
      }

      for (final msgtype in [MessageTypes.File, MessageTypes.Audio]) {
        test('$msgtype is saved as a file from the first page', () {
          _expectSaveRightAfterForward(
            _attachment(msgtype),
            MessageContextMenuAction.saveToDownload,
          );
        });

        test('$msgtype still uploading does not offer to be saved', () {
          expect(
            _menuOf(_attachment(msgtype, uploaded: false)),
            isNot(contains(MessageContextMenuAction.saveToDownload)),
          );
        });
      }

      test('an encrypted file is saved from the first page', () {
        _expectSaveRightAfterForward(
          _attachment(MessageTypes.File, encrypted: true),
          MessageContextMenuAction.saveToDownload,
        );
      });

      test('a text message offers no save entry', () {
        final menu = _menuOf(_attachment(MessageTypes.Text, uploaded: false));

        expect(menu.where(_saveActions.contains), isEmpty);
      });
    });
  }
}
