import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/domain/profile/entities/account_profile.dart';
import 'package:twake_chat/domain/profile/usecases/fetch_own_profile_usecase.dart';
import 'package:twake_chat/domain/profile/usecases/fetch_own_profile_usecase.provider.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/settings_dashboard/settings/settings.dart';
import 'package:twake_chat/pages/settings_dashboard/settings/settings_view.dart';
import 'package:twake_chat/presentation/enum/settings/settings_enum.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/presentation/widget_keys/widget_keys.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/avatar/avatar.dart';
import 'package:twake_chat/providers/twake_supported_provider.dart';
import 'package:twake_chat/widgets/default_touch_slop.dart';

import 'settings_fakes.dart';

const _userId = '@alice:example.org';

class _FakeController extends Fake implements SettingsController {
  @override
  final ValueNotifier<SettingEnum?> optionsSelectNotifier = ValueNotifier(null);

  @override
  final List<SettingEnum> getListSettingItem = [SettingEnum.chatSettings];

  @override
  bool optionSelected(SettingEnum settingEnum) => false;

  @override
  void firstRunBootstrapAction([_]) {}

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeController';
}

/// Pumps [SettingsView] over the account and profile fakes, and reads what
/// it shows. The backup state comes from the account, the profile from the
/// profile port.
class _SettingsViewScreen {
  _SettingsViewScreen(this.tester, {AccountProfile? profile})
    : profiles = FakeOwnProfiles({
        _userId: [if (profile != null) loaded(profile)],
      });

  final WidgetTester tester;
  final FakeOwnProfiles profiles;
  final client = FakeSettingsClient(_userId);

  Future<void> pump({bool twakeSupported = false}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          twakeSupportedProvider.overrideWithValue(twakeSupported),
          activeMatrixClientProvider.overrideWith((ref) => client),
          activeUserIdProvider.overrideWith((ref) => _userId),
          fetchOwnProfileUseCaseProvider.overrideWithValue(
            FetchOwnProfileUseCase(profiles.through(client)),
          ),
        ],
        child: MaterialApp(
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: SettingsView(
            _FakeController(),
            mxid: _userId,
            fallbackDisplayName: 'alice',
          ),
        ),
      ),
    );
    await tester.pump();
  }

  /// Lets the backup check and the profile lookup end.
  Future<void> settle() async {
    for (var i = 0; i < 5; i++) {
      await tester.pump();
    }
  }

  String? get avatarName => tester.widget<Avatar>(find.byType(Avatar)).name;

  SwitchListTile get _backupSwitch =>
      tester.widget<SwitchListTile>(find.byType(SwitchListTile));

  /// Check ended without a result: shown off, and a tap does nothing.
  void expectUnknownBackupSwitch() {
    expect(_backupSwitch.value, isFalse);
    expect(_backupSwitch.onChanged, isNull);
  }

  /// Backup known to be enabled: shown on, and a tap has an action.
  void expectBackupSwitchOn() {
    expect(_backupSwitch.value, isTrue);
    expect(_backupSwitch.onChanged, isNotNull);
  }
}

void main() {
  setUp(() => GetIt.instance.registerSingleton(ResponsiveUtils()));

  tearDown(() => GetIt.instance.reset());

  testWidgets('backup state not known yet: a loading tile, no switch', (
    tester,
  ) async {
    final screen = _SettingsViewScreen(tester);
    screen.client.accountDataLoading = Completer<void>().future;
    await screen.pump();

    expect(find.byType(SwitchListTile), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    // Ends the pending timeout of the held check.
    await tester.pump(SettingsController.backupCheckTimeout);
  });

  testWidgets('backup check ended without a result: the switch is off', (
    tester,
  ) async {
    final screen = _SettingsViewScreen(tester);
    screen.client.encryptionEnabled = false;
    await screen.pump();
    await screen.settle();

    screen.expectUnknownBackupSwitch();
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('backup state known: the switch replaces the loading tile', (
    tester,
  ) async {
    final screen = _SettingsViewScreen(tester);
    await screen.pump();
    await screen.settle();

    screen.expectBackupSwitchOn();
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('profile not loaded yet: the avatar uses the fallback name', (
    tester,
  ) async {
    final screen = _SettingsViewScreen(tester);
    await screen.pump();

    expect(screen.avatarName, 'alice');
  });

  testWidgets('display name loaded without a picture: the avatar follows it', (
    tester,
  ) async {
    final screen = _SettingsViewScreen(
      tester,
      profile: const AccountProfile(
        userId: _userId,
        displayName: 'Alice Martin',
      ),
    );
    await screen.pump();
    await screen.settle();

    expect(screen.avatarName, 'Alice Martin');
    expect(find.text('Alice Martin'), findsOneWidget);
  });

  testWidgets('account with a ToM server: no backup row', (tester) async {
    await _SettingsViewScreen(tester).pump(twakeSupported: true);

    expect(find.byType(SwitchListTile), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('the list uses the Settings touch slop', (tester) async {
    await _SettingsViewScreen(tester).pump();

    expect(
      find.ancestor(
        of: find.byKey(SettingsKeys.listViewContent.key),
        matching: find.byType(DefaultTouchSlop),
      ),
      findsOneWidget,
    );
  });
}
