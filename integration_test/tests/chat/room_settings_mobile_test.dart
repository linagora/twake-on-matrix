import '../../base/test_base.dart';
import '../../scenarios/room_settings_scenarios.dart';

void main() {
  TestBase().runPatrolTest(
    tags: ['room_settings_mobile_test01'],
    description: 'Enable encryption from the group Edit page',
    scenarioBuilder: ($, robots) =>
        RoomSettingsEnableEncryptionScenario($, robots),
  );

  TestBase().runPatrolTest(
    tags: ['room_settings_mobile_test02'],
    description: 'Make the group public from the Edit page',
    scenarioBuilder: ($, robots) => RoomSettingsPublicAccessScenario($, robots),
  );

  TestBase().runPatrolTest(
    tags: ['room_settings_mobile_test03'],
    description: 'Remove the group avatar from the Edit page',
    scenarioBuilder: ($, robots) => RoomSettingsRemoveAvatarScenario($, robots),
  );

  TestBase().runPatrolTest(
    tags: ['room_settings_mobile_test04'],
    description: 'Leave the group from the Edit page',
    scenarioBuilder: ($, robots) => RoomSettingsLeaveGroupScenario($, robots),
  );
}
