import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/utils/web_link_generator.dart';
import 'package:twake_chat/domain/model/common_settings_information.dart';
import 'package:twake_chat/pages/settings_dashboard/common_settings_link.dart';

void main() {
  const information = CommonSettingsInformation(
    enabled: true,
    applicationUrl: 'https://settings.example.com/{username}',
  );

  test('is the Common Settings url of the user', () {
    expect(
      commonSettingsLink(
        information: information,
        userId: '@alice:example.com',
        workplaceFqdn: null,
      ),
      'https://settings.example.com/alice',
    );
  });

  test('prefers the settings of the workplace', () {
    expect(
      commonSettingsLink(
        information: information,
        userId: '@alice:example.com',
        workplaceFqdn: 'alice.twake.app',
      ),
      WebLinkGenerator.safeGenerateWebLink(
        workplaceFqdn: 'alice.twake.app',
        slug: 'settings',
      ),
    );
  });

  test('is none when the Common Settings are disabled', () {
    expect(
      commonSettingsLink(
        information: const CommonSettingsInformation(
          enabled: false,
          applicationUrl: 'https://settings.example.com/{username}',
        ),
        userId: '@alice:example.com',
        workplaceFqdn: 'alice.twake.app',
      ),
      isNull,
    );
  });
}
