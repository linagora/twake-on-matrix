import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/pages/chat/chat_actions.dart';

void main() {
  group('ChatAppBarActions.normalMode', () {
    test('inARoom_offersBothJumpsAboveLeave', () {
      expect(
        ChatAppBarActions.normalMode(isSupportChat: false, isThread: false),
        [
          ChatAppBarActions.jumpToDate,
          ChatAppBarActions.jumpToStart,
          ChatAppBarActions.leaveGroup,
        ],
      );
    });

    test('inTheSupportChat_offersNothing', () {
      expect(
        ChatAppBarActions.normalMode(isSupportChat: true, isThread: false),
        isEmpty,
      );
    });

    test('inAThread_offersNoJump', () {
      final actions = ChatAppBarActions.normalMode(
        isSupportChat: false,
        isThread: true,
      );

      expect(actions, isNot(contains(ChatAppBarActions.jumpToDate)));
      expect(actions, isNot(contains(ChatAppBarActions.jumpToStart)));
    });
  });
}
