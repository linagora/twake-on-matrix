import 'package:matrix/matrix.dart';
import 'package:twake_chat/config/default_power_level_member.dart';
import 'package:twake_chat/pages/chat_details/assign_roles/assign_roles_view.dart';
import 'package:twake_chat/pages/chat_details/exceptions/exceptions_view.dart';

import '../base/api_login_helper.dart';
import '../base/base_test_scenario.dart';
import '../base/throwaway_group.dart';
import '../robots/room_members_robot.dart';

const _member = String.fromEnvironment('MemberMatrixID');

/// A change of the member's room state, as /sync brings it back.
typedef MemberStateChange = ({String what, bool Function(Room room) done});

MemberStateChange _levelBecomes(DefaultPowerLevelMember role) => (
  what: 'the ${role.name} power level',
  done: (room) => room.getPowerLevelByUserId(_member) == role.powerLevel,
);

final MemberStateChange _banned = (
  what: 'the ban',
  done: (room) => membershipOf(room, _member) == Membership.ban.name,
);

/// In a throwaway group the member joined at [startRole]: [act] on the page,
/// wait for [expected] on the server, then [checkPage].
abstract class _RoleScenario extends BaseTestScenario {
  _RoleScenario(super.$, super.robots);

  String get titlePrefix;
  DefaultPowerLevelMember get startRole;
  MemberStateChange get expected;
  Future<void> act(RoomMembersRobot members);
  Future<void> checkPage(RoomMembersRobot members);

  Future<void> _waitFor(Room room, MemberStateChange change) =>
      waitForSync(this, () => change.done(room), change.what);

  @override
  Future<void> runTestLogic() => runInThrowawayGroup(
    this,
    titlePrefix: titlePrefix,
    invite: const [_member],
    prepare: (room) async {
      await ensureReceiverJoined(roomId: room.id);
      await room.setPower(_member, startRole.powerLevel);
      await _waitFor(room, _levelBecomes(startRole));
    },
    body: (room) async {
      final members = RoomMembersRobot($);
      await act(members);
      await _waitFor(room, expected);
      await checkPage(members);
    },
  );
}

/// Make a member admin with Add admins or moderators, then the role picker.
class AssignRolesAddAdminScenario extends _RoleScenario {
  AssignRolesAddAdminScenario(super.$, super.robots);

  @override
  String get titlePrefix => 'Roles add';
  @override
  DefaultPowerLevelMember get startRole => DefaultPowerLevelMember.member;
  @override
  MemberStateChange get expected =>
      _levelBecomes(DefaultPowerLevelMember.admin);

  @override
  Future<void> act(RoomMembersRobot members) async {
    await members.openAssignRoles();
    await members.expectNotOnPage(AssignRolesView, _member);
    await members.addWithRolePicker(_member, members.adminRole);
  }

  @override
  Future<void> checkPage(RoomMembersRobot members) =>
      members.expectRoleOnPage(AssignRolesView, _member, members.adminRole);
}

/// Promote a moderator to admin with the quick role picker of Assign roles.
class AssignRolesQuickPickerScenario extends _RoleScenario {
  AssignRolesQuickPickerScenario(super.$, super.robots);

  @override
  String get titlePrefix => 'Roles quick';
  @override
  DefaultPowerLevelMember get startRole => DefaultPowerLevelMember.moderator;
  @override
  MemberStateChange get expected =>
      _levelBecomes(DefaultPowerLevelMember.admin);

  @override
  Future<void> act(RoomMembersRobot members) async {
    await members.openAssignRoles();
    await members.pickRoleQuickly(
      AssignRolesView,
      _member,
      from: members.moderatorRole,
      to: members.adminRole,
    );
  }

  @override
  Future<void> checkPage(RoomMembersRobot members) =>
      members.expectRoleOnPage(AssignRolesView, _member, members.adminRole);
}

/// Downgrade a moderator to member by swiping their row on Assign roles.
class AssignRolesDowngradeScenario extends _RoleScenario {
  AssignRolesDowngradeScenario(super.$, super.robots);

  @override
  String get titlePrefix => 'Roles downgrade';
  @override
  DefaultPowerLevelMember get startRole => DefaultPowerLevelMember.moderator;
  @override
  MemberStateChange get expected =>
      _levelBecomes(DefaultPowerLevelMember.member);

  @override
  Future<void> act(RoomMembersRobot members) async {
    await members.openAssignRoles();
    await members.downgrade(_member);
  }

  @override
  Future<void> checkPage(RoomMembersRobot members) =>
      members.expectNotOnPage(AssignRolesView, _member);
}

/// Remove a moderator from the group by swiping their row on Assign roles.
class AssignRolesRemoveScenario extends _RoleScenario {
  AssignRolesRemoveScenario(super.$, super.robots);

  @override
  String get titlePrefix => 'Roles remove';
  @override
  DefaultPowerLevelMember get startRole => DefaultPowerLevelMember.moderator;
  @override
  MemberStateChange get expected => _banned;

  @override
  Future<void> act(RoomMembersRobot members) async {
    await members.openAssignRoles();
    await members.removeFromAssignRoles(_member);
  }

  @override
  Future<void> checkPage(RoomMembersRobot members) =>
      members.expectNotOnPage(AssignRolesView, _member);
}

/// Give a read-only member the member role with the quick role picker of
/// Exceptions.
class ExceptionsQuickPickerScenario extends _RoleScenario {
  ExceptionsQuickPickerScenario(super.$, super.robots);

  @override
  String get titlePrefix => 'Roles exceptions';
  @override
  DefaultPowerLevelMember get startRole => DefaultPowerLevelMember.guest;
  @override
  MemberStateChange get expected =>
      _levelBecomes(DefaultPowerLevelMember.member);

  @override
  Future<void> act(RoomMembersRobot members) async {
    await members.openExceptions();
    await members.pickRoleQuickly(
      ExceptionsView,
      _member,
      from: members.readOnlyRole,
      to: members.memberRole,
    );
  }

  @override
  Future<void> checkPage(RoomMembersRobot members) =>
      members.expectNotOnPage(ExceptionsView, _member);
}
