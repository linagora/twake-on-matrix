import 'package:matrix/matrix.dart';

import '../base/base_test_scenario.dart';
import '../base/throwaway_group.dart';
import '../robots/group_information_robot.dart';

const _timeout = Duration(seconds: 30);
const _member = String.fromEnvironment('MemberMatrixID');
const _invitee = String.fromEnvironment('SearchByMatrixAddress');

/// Edit the group name and description, then see both in Group info.
class RoomDetailsEditInfoScenario extends BaseTestScenario {
  RoomDetailsEditInfoScenario(super.$, super.robots);

  @override
  Future<void> runTestLogic() => runInThrowawayGroup(
    this,
    titlePrefix: 'Details edit',
    invite: const [_member],
    body: (room) async {
      final groupInfo = GroupInformationRobot($);
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final name = 'Renamed $stamp';
      final description = 'Topic $stamp';

      await groupInfo.openEdit();
      await groupInfo.saveGroupInfo(name: name, description: description);
      await groupInfo.closeEdit();

      await $.waitUntilVisible(groupInfo.headerTitle(name), timeout: _timeout);
      await $.waitUntilVisible(
        groupInfo.description(description),
        timeout: _timeout,
      );
      await waitForSync(
        this,
        () => room.name == name && room.topic == description,
        'the new name and topic',
      );
    },
  );
}

/// Invite a contact from Group info, then remove them from the group.
class RoomMembersInviteAndRemoveScenario extends BaseTestScenario {
  RoomMembersInviteAndRemoveScenario(super.$, super.robots);

  @override
  Future<void> runTestLogic() => runInThrowawayGroup(
    this,
    titlePrefix: 'Members invite',
    invite: const [_member],
    invitedLater: const [_invitee],
    body: (room) async {
      final groupInfo = GroupInformationRobot($);
      await groupInfo.expectMember(room.client.userID!);
      await groupInfo.expectMember(_member);

      await groupInfo.inviteMember(_invitee);
      await groupInfo.expectMember(_invitee);
      await waitForSync(
        this,
        () => membershipOf(room, _invitee) == Membership.invite.name,
        'the invite',
      );

      await groupInfo.removeMember(_invitee);
      await waitForSync(
        this,
        () => membershipOf(room, _invitee) == Membership.ban.name,
        'the removal',
      );
    },
  );
}

/// Mute the group from Group info, then unmute it.
class RoomDetailsMuteScenario extends BaseTestScenario {
  RoomDetailsMuteScenario(super.$, super.robots);

  @override
  Future<void> runTestLogic() => runInThrowawayGroup(
    this,
    titlePrefix: 'Details mute',
    invite: const [_member],
    body: (room) async {
      final groupInfo = GroupInformationRobot($);
      try {
        await groupInfo.toggleMute(muted: false);
        await waitForSync(
          this,
          () => room.pushRuleState == PushRuleState.mentionsOnly,
          'the mute push rule',
        );

        await groupInfo.toggleMute(muted: true);
        await waitForSync(
          this,
          () => room.pushRuleState == PushRuleState.notify,
          'the unmute',
        );
      } finally {
        await _deleteRoomPushRule(room);
      }
    },
  );
}

/// The rule Mute writes lives on the account: leaving the group keeps it.
Future<void> _deleteRoomPushRule(Room room) async {
  try {
    await room.client.deletePushRule(PushRuleKind.room, room.id);
  } catch (e, s) {
    if (e is MatrixException && e.error == MatrixError.M_NOT_FOUND) return;
    Logs().w('Could not delete the push rule of ${room.id}', e, s);
  }
}
