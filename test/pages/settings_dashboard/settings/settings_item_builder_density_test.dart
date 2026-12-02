import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:matrix/matrix.dart';
import 'package:linagora_design_flutter/style/linagora_text_theme.dart';
import 'package:twake_chat/domain/personalization/display_preferences.dart';
import 'package:twake_chat/domain/profile/usecases/fetch_own_profile_usecase.dart';
import 'package:twake_chat/domain/profile/usecases/fetch_own_profile_usecase.provider.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/settings_dashboard/settings/settings.dart';
import 'package:twake_chat/pages/settings_dashboard/settings/settings_item_builder.dart';
import 'package:twake_chat/pages/settings_dashboard/settings/settings_view.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_security/settings_security.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_security/settings_security_view.dart';
import 'package:twake_chat/presentation/enum/settings/settings_enum.dart';
import 'package:twake_chat/presentation/widget_keys/widget_keys.dart';
import 'package:twake_chat/providers/personalization/display_preferences_controller.dart';
import 'package:twake_chat/providers/twake_supported_provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import '../../../fake_client.dart';
import '../../../providers/fake_active_account.dart';
import 'settings_fakes.dart';

// Product decision (Clement, 2026-12-02): with the compact density only the
// tiles of the Settings root menu become compact (56 high, 80 otherwise). The
// Security page uses the same SettingsItemBuilder and keeps the comfortable
// height whatever the density. Both are measured on the real pages.

const _userId = '@alice:example.org';

class _FakeSettings extends Fake implements SettingsController {
  @override
  final optionsSelectNotifier = ValueNotifier<SettingEnum?>(null);
  @override
  final getListSettingItem = [SettingEnum.chatSettings];
  @override
  bool optionSelected(SettingEnum settingEnum) => false;
  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeSettings';
}

class _FakeSecurity extends Fake implements SettingsSecurityController {
  @override
  final ignoredUsersNotifier = ValueNotifier<List<String>>([]);
  @override
  final Future<String?> recoveryKeyFuture = Future.value(null);
  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeSecurity';
}

Future<void> _pump(
  WidgetTester tester,
  Widget page,
  ChatListDensity density, {
  Client? account,
}) async {
  tester.view.physicalSize = const Size(900, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        displayPreferencesProvider.overrideWithValue(
          DisplayPreferencesState(density: density),
        ),
        twakeSupportedProvider.overrideWithValue(false),
        ...activeAccountOverrides(
          account ?? Client('c', database: EventIdListDatabase(const [])),
        ),
        // What the root reads besides the account: its own profile, a lookup
        // that never ends. Its backup state is on, from the account.
        fetchOwnProfileUseCaseProvider.overrideWithValue(
          FetchOwnProfileUseCase(FakeOwnProfiles({}).through(null)),
        ),
      ],
      child: MaterialApp(
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: page,
      ),
    ),
  );
  await tester.pump();
  expect(tester.takeException(), isNull);
}

Widget _root() =>
    SettingsView(_FakeSettings(), mxid: _userId, fallbackDisplayName: 'alice');

double _height(WidgetTester tester, Key tile) =>
    tester.getSize(find.byKey(tile)).height;

void _rootMenu() {
  group('Settings root menu', () {
    testWidgets('a comfortable tile is 80 high', (tester) async {
      await _pump(
        tester,
        _root(),
        ChatListDensity.comfortable,
        account: FakeSettingsClient(_userId),
      );
      expect(_height(tester, Key(SettingEnum.chatSettings.name)), 80);
    });

    testWidgets('a compact tile is 56 high', (tester) async {
      await _pump(
        tester,
        _root(),
        ChatListDensity.compact,
        account: FakeSettingsClient(_userId),
      );
      expect(_height(tester, Key(SettingEnum.chatSettings.name)), 56);
    });
  });
}

void _securityPage() {
  final tile = SettingsKeys.contactsVisibilityItem.key;
  group('Security page', () {
    testWidgets('a comfortable tile is 80 high', (tester) async {
      await _pump(
        tester,
        SettingsSecurityView(_FakeSecurity()),
        ChatListDensity.comfortable,
      );
      expect(_height(tester, tile), 80);
    });

    testWidgets('compact density leaves its tiles at 80', (tester) async {
      await _pump(
        tester,
        SettingsSecurityView(_FakeSecurity()),
        ChatListDensity.compact,
      );
      expect(_height(tester, tile), 80);
    });
  });
}

void _explicitHeight() {
  Future<void> pumpTile(WidgetTester tester, ChatListDensity density) => _pump(
    tester,
    Scaffold(
      body: SettingsItemBuilder(
        key: const Key('tile'),
        title: 'Public key',
        leading: Icons.key,
        height: 120,
        onTap: () {},
      ),
    ),
    density,
  );

  group('Tile with an explicit height', () {
    for (final density in ChatListDensity.values) {
      testWidgets('keeps it in ${density.name} density', (tester) async {
        await pumpTile(tester, density);
        expect(_height(tester, const Key('tile')), 120);
      });
    }
  });
}

void main() {
  setUp(() => GetIt.instance.registerSingleton(ResponsiveUtils()));
  tearDown(() => GetIt.instance.reset());

  _rootMenu();
  _securityPage();
  _explicitHeight();
}
