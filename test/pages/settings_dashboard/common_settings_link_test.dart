import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/utils/web_link_generator.dart';
import 'package:twake_chat/domain/model/common_settings_information.dart';
import 'package:twake_chat/pages/settings_dashboard/common_settings_link.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

class _FailingUrlLauncher extends UrlLauncherPlatform {
  _FailingUrlLauncher({this.error});

  final Object? error;

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    if (error != null) throw error!;
    return false;
  }
}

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

  for (final (name, error, message) in [
    ('that is not opened', null, 'Could not launch URL'),
    (
      'that fails to open',
      Exception('no browser'),
      'Oops, something went wrong…',
    ),
  ]) {
    testWidgets('a link $name shows "$message"', (tester) async {
      final launcher = UrlLauncherPlatform.instance;
      addTearDown(() => UrlLauncherPlatform.instance = launcher);
      UrlLauncherPlatform.instance = _FailingUrlLauncher(error: error);
      late BuildContext context;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (ctx) {
                context = ctx;
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      await openCommonSettingsLink(context, 'https://settings.example.com');
      await tester.pump();

      expect(find.text(message), findsOneWidget);
    });
  }
}
