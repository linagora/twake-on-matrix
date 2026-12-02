import '../../base/test_base.dart';
import '../../scenarios/chat_list_actions_scenarios.dart';

void main() {
  TestBase().runPatrolTest(
    tags: ['chat_list_actions_mobile_test01'],
    description: 'Mute then unmute a chat from the chat list',
    scenarioBuilder: ($, robots) => MuteChatFromListScenario($, robots),
  );

  TestBase().runPatrolTest(
    tags: ['chat_list_actions_mobile_test02'],
    description: 'Mark a chat unread then read from the chat list',
    scenarioBuilder: ($, robots) => MarkChatUnreadFromListScenario($, robots),
  );

  TestBase().runPatrolTest(
    tags: ['chat_list_actions_mobile_test03'],
    description: 'The Unread filter keeps a chat only while it is unread',
    scenarioBuilder: ($, robots) => UnreadFilterScenario($, robots),
  );
}
