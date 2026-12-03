import '../../base/test_base.dart';
import '../../scenarios/chat_invitation_scenarios.dart';

void main() {
  TestBase().runPatrolTest(
    tags: ['chat_invitation_mobile_test01'],
    description: 'Accept an invitation from the chat',
    scenarioBuilder: ($, robots) => AcceptInvitationScenario($, robots),
  );

  TestBase().runPatrolTest(
    tags: ['chat_invitation_mobile_test02'],
    description: 'Decline an invitation from the chat',
    scenarioBuilder: ($, robots) => RejectInvitationScenario($, robots),
  );
}
