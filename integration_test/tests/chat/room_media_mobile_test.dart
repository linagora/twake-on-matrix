import '../../base/test_base.dart';
import '../../scenarios/room_media_scenarios.dart';

void main() {
  TestBase().runPatrolTest(
    tags: ['room_media_mobile_test01'],
    description: 'The Media tab shows an image of the group and opens it',
    scenarioBuilder: ($, robots) => RoomMediaTabOpenImageScenario($, robots),
  );

  TestBase().runPatrolTest(
    tags: ['room_media_mobile_test02'],
    description: 'The Files tab lists a file of the group and downloads it',
    scenarioBuilder: ($, robots) => RoomFilesTabDownloadScenario($, robots),
  );
}
