import '../../base/share_intent_fixture.dart';
import '../../base/test_base.dart';
import '../../scenarios/share_scenarios.dart';

void main() {
  TestBase().runPatrolTest(
    tags: ['share_mobile_test01'],
    description: 'Share text from another app into a chat',
    beforeAppStart: mockShareIntents,
    scenarioBuilder: ($, robots) => ShareTextScenario($, robots),
  );

  TestBase().runPatrolTest(
    tags: ['share_mobile_test02'],
    description: 'Share an image from another app into a chat',
    beforeAppStart: mockShareIntents,
    scenarioBuilder: ($, robots) => ShareOneFileScenario($, robots),
  );

  TestBase().runPatrolTest(
    tags: ['share_mobile_test03'],
    description: 'Share several files from another app into a chat',
    beforeAppStart: mockShareIntents,
    scenarioBuilder: ($, robots) => ShareSeveralFilesScenario($, robots),
  );
}
