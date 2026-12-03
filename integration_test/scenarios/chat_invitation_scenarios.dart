import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/pages/chat/chat_invitation_body.dart';
import 'package:twake_chat/pages/chat/input_bar/input_bar.dart';

import '../base/base_test_scenario.dart';
import '../base/throwaway_group.dart';
import '../base/throwaway_room.dart';
import '../robots/chat_list_robot.dart';

const _timeout = Duration(seconds: 30);

/// Open a chat someone invited us to and accept: the composer replaces the
/// invitation.
class AcceptInvitationScenario extends BaseTestScenario {
  AcceptInvitationScenario(super.$, super.robots);

  @override
  Future<void> runTestLogic() => runInReceiverInvitation(
    this,
    titlePrefix: 'Invite accept',
    body: (room) async {
      await ChatListRobot($).openChatByTitle(room.name);
      await $(InvitationAcceptButton).waitUntilVisible(timeout: _timeout);

      await $(InvitationAcceptButton).tap();
      await waitForSync(
        this,
        () => room.membership == Membership.join,
        'the invitation to be accepted',
      );
      await $(InputBar).waitUntilVisible(timeout: _timeout);
      expect($(ChatInvitationBody).exists, isFalse);
    },
  );
}

/// Open a chat someone invited us to and decline: back on the chat list,
/// without the chat.
class RejectInvitationScenario extends BaseTestScenario {
  RejectInvitationScenario(super.$, super.robots);

  @override
  Future<void> runTestLogic() => runInReceiverInvitation(
    this,
    titlePrefix: 'Invite reject',
    body: (room) async {
      final list = ChatListRobot($);
      await list.openChatByTitle(room.name);
      await $(InvitationRejectButton).waitUntilVisible(timeout: _timeout);

      await $(InvitationRejectButton).tap();
      await $('Decline and remove').tap();
      await $('Leave').tap();
      await waitForSync(
        this,
        // The client may drop a declined invite instead of keeping it as left.
        () => room.client.getRoomById(room.id)?.membership != Membership.invite,
        'the invitation to be declined',
      );
      await list.waitUntilAbsent($, list.getChatGroupByTitle(room.name).root);
    },
  );
}
