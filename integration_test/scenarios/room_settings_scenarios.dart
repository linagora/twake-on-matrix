import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/room_access/entities/room_access.dart';
import 'package:twake_chat/pages/chat_list/chat_list_item.dart';

import '../base/base_test_scenario.dart';
import '../base/media_fixture.dart';
import '../base/public_groups_flag.dart';
import '../base/throwaway_group.dart';
import '../robots/group_information_robot.dart';

const _member = String.fromEnvironment('MemberMatrixID');

/// Turn encryption on from Edit, after the confirmation dialog.
class RoomSettingsEnableEncryptionScenario extends BaseTestScenario {
  RoomSettingsEnableEncryptionScenario(super.$, super.robots);

  @override
  Future<void> runTestLogic() => runInThrowawayGroup(
    this,
    titlePrefix: 'Settings encryption',
    invite: const [_member],
    body: (room) async {
      final groupInfo = GroupInformationRobot($);
      await groupInfo.openEdit();
      expect(groupInfo.isEncryptionOn, isFalse);

      await groupInfo.enableEncryption();
      await waitForSync(this, () => room.encrypted, 'the encryption event');
      expect(groupInfo.isEncryptionOn, isTrue);
    },
  );
}

/// Open the group to anyone from Edit: the join rule is saved and encryption
/// is no longer offered.
class RoomSettingsPublicAccessScenario extends BaseTestScenario {
  RoomSettingsPublicAccessScenario(super.$, super.robots);

  @override
  Future<void> runTestLogic() => runInThrowawayGroup(
    this,
    titlePrefix: 'Settings access',
    invite: const [_member],
    prepare: (_) async => enablePublicGroups($),
    body: (room) async {
      final groupInfo = GroupInformationRobot($);
      await groupInfo.openEdit();
      expect(groupInfo.canToggleEncryption, isTrue);

      await groupInfo.chooseRoomAccess(JoinRuleChoice.public);
      await groupInfo.saveEdit();
      await waitForSync(
        this,
        () => room.joinRules == JoinRules.public,
        'the public join rule',
      );
      await groupInfo.encryptionUnavailableHint.waitUntilVisible();
      expect(groupInfo.canToggleEncryption, isFalse);
    },
  );
}

/// Remove the group avatar from Edit.
class RoomSettingsRemoveAvatarScenario extends BaseTestScenario {
  RoomSettingsRemoveAvatarScenario(super.$, super.robots);

  @override
  Future<void> runTestLogic() => runInThrowawayGroup(
    this,
    titlePrefix: 'Settings avatar',
    invite: const [_member],
    prepare: (room) async {
      final avatar = imageFixture('avatar.png');
      final url = await room.client.uploadContent(
        avatar.bytes,
        filename: avatar.name,
        contentType: avatar.mimeType,
      );
      await room.client.setRoomStateWithKey(
        room.id,
        EventTypes.RoomAvatar,
        '',
        {'url': url.toString()},
      );
      await waitForSync(this, () => room.avatar != null, 'the avatar');
    },
    body: (room) async {
      final groupInfo = GroupInformationRobot($);
      await groupInfo.openEdit();
      await groupInfo.removeAvatar();
      await groupInfo.saveEdit();
      await waitForSync(this, () => room.avatar == null, 'the avatar removal');
    },
  );
}

/// Leave the group from the danger zone of Edit: back on the chat list,
/// without the group.
class RoomSettingsLeaveGroupScenario extends BaseTestScenario {
  RoomSettingsLeaveGroupScenario(super.$, super.robots);

  @override
  Future<void> runTestLogic() => runInThrowawayGroup(
    this,
    titlePrefix: 'Settings leave',
    invite: const [],
    body: (room) async {
      final name = room.name;
      final groupInfo = GroupInformationRobot($);
      await groupInfo.openEdit();
      await groupInfo.leaveFromEdit();
      await waitForSync(
        this,
        () => room.membership == Membership.leave,
        'the leave',
      );
      await groupInfo.waitUntilAbsent(
        $,
        $(ChatListItem).containing(find.text(name)),
      );
    },
  );
}
