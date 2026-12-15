import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/client_manager.dart';

void main() {
  test(
    'a room not fully loaded keeps the assistant request and the answers',
    () {
      expect(
        ClientManager.importantStateEvents,
        containsAll(<String>[
          'app.twake.chat.assistant_request',
          'app.twake.chat.assistant_consent',
        ]),
      );
    },
  );

  test('the state events kept before stay important', () {
    expect(
      ClientManager.importantStateEvents,
      containsAll(<String>[
        'im.ponies.room_emotes',
        EventTypes.RoomPowerLevels,
        EventTypes.RoomJoinRules,
      ]),
    );
  });

  test('the client can add its own types to the set', () {
    expect(
      () => ClientManager.importantStateEvents.add(EventTypes.RoomName),
      returnsNormally,
    );
  });
}
