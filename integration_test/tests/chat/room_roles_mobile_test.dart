import '../../base/test_base.dart';
import '../../scenarios/room_roles_scenarios.dart';

void main() {
  TestBase().runPatrolTest(
    tags: ['room_roles_mobile_test01'],
    description: 'Make a member admin from Assign roles',
    scenarioBuilder: ($, robots) => AssignRolesAddAdminScenario($, robots),
  );

  TestBase().runPatrolTest(
    tags: ['room_roles_mobile_test02'],
    description: 'Promote a moderator to admin with the quick role picker',
    scenarioBuilder: ($, robots) => AssignRolesQuickPickerScenario($, robots),
  );

  TestBase().runPatrolTest(
    tags: ['room_roles_mobile_test03'],
    description: 'Downgrade a moderator to member from Assign roles',
    scenarioBuilder: ($, robots) => AssignRolesDowngradeScenario($, robots),
  );

  TestBase().runPatrolTest(
    tags: ['room_roles_mobile_test04'],
    description: 'Remove a moderator from the group from Assign roles',
    scenarioBuilder: ($, robots) => AssignRolesRemoveScenario($, robots),
  );

  TestBase().runPatrolTest(
    tags: ['room_roles_mobile_test05'],
    description: 'Give a read-only member the member role from Exceptions',
    scenarioBuilder: ($, robots) => ExceptionsQuickPickerScenario($, robots),
  );
}
