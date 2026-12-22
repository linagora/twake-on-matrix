import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/pages/chat/send_menu_action.dart';
import 'package:twake_chat/utils/platform_infos.dart';

List<SendMenuAction> _offered({
  bool isThreadReply = false,
  bool isEditing = false,
  bool isCommand = false,
  bool canSchedule = false,
}) => SendMenuAction.offeredFor(
  isThreadReply: isThreadReply,
  isEditing: isEditing,
  isCommand: isCommand,
  canSchedule: canSchedule,
);

void main() {
  setUp(() {
    PlatformInfos.isTestingForIOS = true;
    addTearDown(() => PlatformInfos.isTestingForIOS = false);
  });

  group('SendMenuAction.offeredFor', () {
    test('offers Schedule message after Send without sound when allowed', () {
      expect(_offered(canSchedule: true), [
        SendMenuAction.sendWithoutSound,
        SendMenuAction.scheduleMessage,
      ]);
    });

    test('hides Schedule message when the room or server cannot', () {
      expect(_offered(), [SendMenuAction.sendWithoutSound]);
    });

    test('offers nothing for a thread reply, an edit or a command', () {
      expect(_offered(isThreadReply: true, canSchedule: true), isEmpty);
      expect(_offered(isEditing: true, canSchedule: true), isEmpty);
      expect(_offered(isCommand: true, canSchedule: true), isEmpty);
    });

    test('offers nothing outside Android and iOS', () {
      PlatformInfos.isTestingForIOS = false;

      expect(_offered(canSchedule: true), isEmpty);
    });
  });
}
