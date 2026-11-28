import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:provider/provider.dart';
import 'package:twake_chat/event/twake_inapp_event_types.dart';
import 'package:twake_chat/data/contact/datasources/matrix_profile_datasource.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/contacts_tab/providers/matrix_profile_providers.dart';
import 'package:twake_chat/pages/settings_dashboard/settings/settings.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/twake_supported_provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/avatar/avatar.dart';
import 'package:twake_chat/widgets/matrix.dart';

import 'settings_fakes.dart';

// The need (Clément, 2026-11-28): every page keeps its state once loaded;
// switching tabs must not show a default or empty state again. An inactive
// tab is replaced by a SizedBox, so a tab switch disposes Settings and builds
// it again: the specs below do exactly that and look at the FIRST frame.

const _userId = '@alice:example.org';
const _localpart = 'alice';
const _displayName = 'Alice Liddell';
final _avatar = Uri.parse('mxc://example.org/alice-avatar');

class _FakeMatrix extends Fake implements MatrixState {
  _FakeMatrix(this.client);

  @override
  final Client client;

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeMatrix';
}

/// The app around Settings: one provider scope for the whole session, and a
/// tab body that is Settings or, when another tab is active, a SizedBox.
class _SettingsTab {
  _SettingsTab(this.tester, this.profiles);

  final WidgetTester tester;
  final FakeProfiles profiles;
  final client = FakeSettingsClient(_userId);
  final _active = ValueNotifier(true);

  Future<void> open() async {
    addTearDown(_active.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeMatrixClientProvider.overrideWith((ref) => client),
          twakeSupportedProvider.overrideWithValue(false),
          matrixProfileDatasourceProvider.overrideWithValue(profiles),
        ],
        child: Provider<MatrixState>.value(
          value: _FakeMatrix(client),
          child: MaterialApp(
            theme: ThemeData(
              extensions: [LinagoraTextThemeExtension.material()],
            ),
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            home: ValueListenableBuilder<bool>(
              valueListenable: _active,
              builder: (_, active, _) =>
                  active ? const Settings() : const SizedBox(),
            ),
          ),
        ),
      ),
    );
  }

  /// Lets the first visit load everything it loads.
  Future<void> settle() async {
    for (var i = 0; i < 5; i++) {
      await tester.pump();
    }
  }

  Future<void> leave() async {
    _active.value = false;
    await tester.pump();
    expect(find.byType(Settings), findsNothing);
  }

  /// Back to Settings: a single frame, nothing else is awaited.
  Future<void> comeBack() async {
    _active.value = true;
    await tester.pump();
  }

  Uri? get shownAvatar => tester.widget<Avatar>(find.byType(Avatar)).mxContent;
}

MatrixUserProfile _alice({String name = _displayName}) => MatrixUserProfile(
  matrixId: _userId,
  displayName: name,
  avatarUrl: _avatar.toString(),
);

void main() {
  setUp(() => GetIt.instance.registerSingleton(ResponsiveUtils()));

  tearDown(() => GetIt.instance.reset());

  group('Settings tab, back from another tab', () {
    testWidgets('a loaded display name shows on the first frame', (
      tester,
    ) async {
      final tab = _SettingsTab(tester, FakeProfiles([Future.value(_alice())]));
      await tab.open();
      await tab.settle();
      expect(find.text(_displayName), findsOneWidget);

      await tab.leave();
      await tab.comeBack();

      expect(find.text(_displayName), findsOneWidget);
      expect(
        find.text(_localpart),
        findsNothing,
        reason: 'the fallback name is the default state the need forbids',
      );
    });

    testWidgets('a loaded avatar shows on the first frame', (tester) async {
      final tab = _SettingsTab(tester, FakeProfiles([Future.value(_alice())]));
      await tab.open();
      await tab.settle();
      expect(tab.shownAvatar, _avatar);

      await tab.leave();
      await tab.comeBack();

      expect(tab.shownAvatar, _avatar);
    });

    testWidgets('a known chat backup state shows on the first frame', (
      tester,
    ) async {
      final tab = _SettingsTab(tester, FakeProfiles([Future.value(_alice())]));
      await tab.open();
      await tab.settle();
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isTrue,
      );

      // The check of the second visit does not end: only the state kept
      // from the first visit can fill the row.
      tab.client.accountDataLoading = Completer<void>().future;
      await tab.leave();
      await tab.comeBack();

      expect(
        find.byType(CircularProgressIndicator),
        findsNothing,
        reason: 'the loading tile is the default state the need forbids',
      );
      final backup = tester.widget<SwitchListTile>(find.byType(SwitchListTile));
      expect(backup.value, isTrue);
      expect(backup.onChanged, isNotNull);

      // Ends the pending timeout of the held check.
      await tester.pump(SettingsController.backupCheckTimeout);
    });

    testWidgets('a check that times out on return keeps the known state', (
      tester,
    ) async {
      final tab = _SettingsTab(tester, FakeProfiles([Future.value(_alice())]));
      await tab.open();
      await tab.settle();

      tab.client.accountDataLoading = Completer<void>().future;
      await tab.leave();
      await tab.comeBack();
      await tester.pump(SettingsController.backupCheckTimeout);
      await tester.pump();

      final backup = tester.widget<SwitchListTile>(find.byType(SwitchListTile));
      expect(
        backup.value,
        isTrue,
        reason: 'no answer in time is not a new state: the known one stays',
      );
      expect(backup.onChanged, isNotNull);
    });

    testWidgets('a profile that never loaded still shows the localpart', (
      tester,
    ) async {
      final tab = _SettingsTab(tester, FakeProfiles([Future.value(null)]));
      await tab.open();
      await tab.settle();

      await tab.leave();
      await tab.comeBack();

      expect(find.text(_localpart), findsOneWidget);
      await tester.pump(SettingsController.backupCheckTimeout);
    });
  });

  group('Settings, a profile uploaded from the profile page', () {
    // The profile page announces a change with this account data event.
    void announceUpload(FakeSettingsClient client, String name, Uri avatar) =>
        client.onAccountData.add(
          BasicEvent(
            type: TwakeInappEventTypes.uploadAvatarEvent,
            content: Profile(
              userId: _userId,
              displayName: name,
              avatarUrl: avatar,
            ).toJson(),
          ),
        );

    final newAvatar = Uri.parse('mxc://example.org/alice-new');

    testWidgets('the new name and avatar replace the old ones', (tester) async {
      final tab = _SettingsTab(tester, FakeProfiles([Future.value(_alice())]));
      await tab.open();
      await tab.settle();

      // The event reaches the screen asynchronously, then a frame shows it.
      announceUpload(tab.client, 'Alice L.', newAvatar);
      await tab.settle();

      expect(find.text('Alice L.'), findsOneWidget);
      expect(tab.shownAvatar, newAvatar);
    });

    testWidgets('the new name and avatar stay after a tab switch', (
      tester,
    ) async {
      final tab = _SettingsTab(tester, FakeProfiles([Future.value(_alice())]));
      await tab.open();
      await tab.settle();
      announceUpload(tab.client, 'Alice L.', newAvatar);
      await tab.settle();
      expect(find.text('Alice L.'), findsOneWidget);

      await tab.leave();
      await tab.comeBack();

      expect(find.text('Alice L.'), findsOneWidget);
      expect(find.text(_displayName), findsNothing);
      expect(tab.shownAvatar, newAvatar);
    });
  });
}
