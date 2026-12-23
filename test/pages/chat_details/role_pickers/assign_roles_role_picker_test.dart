import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:twake_chat/config/default_power_level_member.dart';
import 'package:twake_chat/domain/usecase/room/set_permission_level_interactor.dart';
import 'package:twake_chat/pages/chat_details/assign_roles_role_picker/assign_roles_role_picker.dart';
import 'package:twake_chat/pages/chat_details/assign_roles_role_picker/role_picker_type_enum.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/expandable_widget.dart';

import 'fake_group.dart';

void main() {
  late FakePermissionLevelInteractor interactor;

  setUp(() {
    interactor = FakePermissionLevelInteractor();
    GetIt.instance
      ..registerSingleton(ResponsiveUtils())
      ..registerSingleton<SetPermissionLevelInteractor>(interactor);
  });

  tearDown(() => GetIt.instance.reset());

  Future<void> pumpPicker(WidgetTester tester, RolePickerTypeEnum type) {
    final group = FakeGroup();
    return pumpGroupPage(
      tester,
      AssignRolesRolePicker(
        room: group,
        assignedUsers: [group.readOnlyMember],
        rolePickerType: type,
      ),
    );
  }

  Finder permissionsOf(DefaultPowerLevelMember role, List<Object> roles) =>
      find.byType(ExpandableWidget).at(roles.indexOf(role));

  for (final (type, preselected, label) in [
    (
      RolePickerTypeEnum.addAdminOrModerator,
      DefaultPowerLevelMember.moderator,
      'Moderator',
    ),
    (RolePickerTypeEnum.all, DefaultPowerLevelMember.guest, 'Read only'),
  ]) {
    testWidgets('${type.name}: tapping the selected role keeps it, with its '
        'permissions and Done', (tester) async {
      await pumpPicker(tester, type);
      final role = permissionsOf(preselected, type.assignRoles);
      final expandedHeight = tester.getSize(role).height;

      await tester.tap(find.text(label));
      await tester.pumpAndSettle();

      expect(tester.getSize(role).height, expandedHeight);
      await tester.tap(find.text('Done'));
      expect(interactor.levels, [preselected.powerLevel]);
    });
  }

  testWidgets('another role replaces the selected one', (tester) async {
    const type = RolePickerTypeEnum.addAdminOrModerator;
    await pumpPicker(tester, type);
    final moderator = permissionsOf(
      DefaultPowerLevelMember.moderator,
      type.assignRoles,
    );
    final expandedHeight = tester.getSize(moderator).height;

    await tester.tap(find.text('Admin'));
    await tester.pumpAndSettle();

    expect(tester.getSize(moderator).height, lessThan(expandedHeight));
    await tester.tap(find.text('Done'));
    expect(interactor.levels, [DefaultPowerLevelMember.admin.powerLevel]);
  });
}
