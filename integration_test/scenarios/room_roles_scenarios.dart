import 'package:matrix/matrix.dart';
import 'package:twake_chat/config/default_power_level_member.dart';
import 'package:twake_chat/pages/chat_details/assign_roles/assign_roles_view.dart';
import 'package:twake_chat/pages/chat_details/exceptions/exceptions_view.dart';

import '../base/api_login_helper.dart';
import '../base/base_test_scenario.dart';
import '../base/throwaway_group.dart';
import '../robots/room_members_robot.dart';

const _member = String.fromEnvironment('MemberMatrixID');

/// Runs [body] in a throwaway group the member joined, at [role].
Future<void> _runWithJoinedMember(
  BaseTestScenario scenario, {
  required String titlePrefix,
  required DefaultPowerLevelMember role,
  required Future<void> Function(Room room, RoomMembersRobot members) body,
}) => runInThrowawayGroup(
  scenario,
  titlePrefix: titlePrefix,
  invite: const [_member],
  prepare: (room) async {
    await ensureReceiverJoined(roomId: room.id);
    await room.setPower(_member, role.powerLevel);
    await _waitForLevel(scenario, room, role);
  },
  body: (room) => body(room, RoomMembersRobot(scenario.$)),
);

Future<void> _waitForLevel(
  BaseTestScenario scenario,
  Room room,
  DefaultPowerLevelMember role,
) => waitForSync(
  scenario,
  () => room.getPowerLevelByUserId(_member) == role.powerLevel,
  'the ${role.name} power level',
);

/// Make a member admin with Add admins or moderators, then the role picker.
class AssignRolesAddAdminScenario extends BaseTestScenario {
  AssignRolesAddAdminScenario(super.$, super.robots);

  @override
  Future<void> runTestLogic() => _runWithJoinedMember(
    this,
    titlePrefix: 'Roles add',
    role: DefaultPowerLevelMember.member,
    body: (room, members) async {
      await members.openAssignRoles();
      await members.expectNotOnPage(AssignRolesView, _member);

      await members.addWithRolePicker(_member, members.adminRole);
      await _waitForLevel(this, room, DefaultPowerLevelMember.admin);
      await members.expectRoleOnPage(
        AssignRolesView,
        _member,
        members.adminRole,
      );
    },
  );
}

/// Promote a moderator to admin with the quick role picker of Assign roles.
class AssignRolesQuickPickerScenario extends BaseTestScenario {
  AssignRolesQuickPickerScenario(super.$, super.robots);

  @override
  Future<void> runTestLogic() => _runWithJoinedMember(
    this,
    titlePrefix: 'Roles quick',
    role: DefaultPowerLevelMember.moderator,
    body: (room, members) async {
      await members.openAssignRoles();
      await members.pickRoleQuickly(
        AssignRolesView,
        _member,
        from: members.moderatorRole,
        to: members.adminRole,
      );
      await _waitForLevel(this, room, DefaultPowerLevelMember.admin);
      await members.expectRoleOnPage(
        AssignRolesView,
        _member,
        members.adminRole,
      );
    },
  );
}

/// Downgrade a moderator to member by swiping their row on Assign roles.
class AssignRolesDowngradeScenario extends BaseTestScenario {
  AssignRolesDowngradeScenario(super.$, super.robots);

  @override
  Future<void> runTestLogic() => _runWithJoinedMember(
    this,
    titlePrefix: 'Roles downgrade',
    role: DefaultPowerLevelMember.moderator,
    body: (room, members) async {
      await members.openAssignRoles();
      await members.downgrade(_member);
      await _waitForLevel(this, room, DefaultPowerLevelMember.member);
      await members.expectNotOnPage(AssignRolesView, _member);
    },
  );
}

/// Remove a moderator from the group by swiping their row on Assign roles.
class AssignRolesRemoveScenario extends BaseTestScenario {
  AssignRolesRemoveScenario(super.$, super.robots);

  @override
  Future<void> runTestLogic() => _runWithJoinedMember(
    this,
    titlePrefix: 'Roles remove',
    role: DefaultPowerLevelMember.moderator,
    body: (room, members) async {
      await members.openAssignRoles();
      await members.removeFromAssignRoles(_member);
      await waitForSync(
        this,
        () => membershipOf(room, _member) == Membership.ban.name,
        'the ban',
      );
      await members.expectNotOnPage(AssignRolesView, _member);
    },
  );
}

/// Give a read-only member the member role with the quick role picker of
/// Exceptions.
class ExceptionsQuickPickerScenario extends BaseTestScenario {
  ExceptionsQuickPickerScenario(super.$, super.robots);

  @override
  Future<void> runTestLogic() => _runWithJoinedMember(
    this,
    titlePrefix: 'Roles exceptions',
    role: DefaultPowerLevelMember.guest,
    body: (room, members) async {
      await members.openExceptions();
      await members.pickRoleQuickly(
        ExceptionsView,
        _member,
        from: members.readOnlyRole,
        to: members.memberRole,
      );
      await _waitForLevel(this, room, DefaultPowerLevelMember.member);
      await members.expectNotOnPage(ExceptionsView, _member);
    },
  );
}
