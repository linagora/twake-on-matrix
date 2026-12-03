import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/profile/entities/account_profile.dart';
import 'package:twake_chat/event/twake_inapp_event_types.dart';
import 'package:twake_chat/pages/settings_dashboard/settings/settings.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import 'settings_fakes.dart';
import 'settings_tab_harness.dart';

// The need (Clément, 2026-11-28): every page keeps its state once loaded;
// switching tabs must not show a default or empty state again. An inactive
// tab is replaced by a SizedBox, so a tab switch disposes Settings and builds
// it again: the specs below do exactly that and look at the FIRST frame.

const _userId = '@alice:example.org';
const _localpart = 'alice';
const _displayName = 'Alice Liddell';
final _avatar = Uri.parse('mxc://example.org/alice-avatar');

AccountProfile _alice({String name = _displayName}) =>
    AccountProfile(userId: _userId, displayName: name, avatarUrl: _avatar);

SettingsTab _tabWith(WidgetTester tester, [AccountProfile? profile]) =>
    SettingsTab(
      tester,
      FakeOwnProfiles({
        _userId: [loaded(profile ?? _alice())],
      }),
      client: FakeSettingsClient(_userId),
    );

SettingsTab _tabWithoutProfile(WidgetTester tester) => SettingsTab(
  tester,
  FakeOwnProfiles({
    _userId: [loaded(null)],
  }),
  client: FakeSettingsClient(_userId),
);

void main() {
  setUp(() => GetIt.instance.registerSingleton(ResponsiveUtils()));

  tearDown(() => GetIt.instance.reset());

  group('Settings tab, back from another tab: profile', _profileBackSpecs);
  group('Settings tab, back from another tab: backup', _backupBackSpecs);
  group('Settings, a profile uploaded from the profile page', _uploadSpecs);
  group('Settings, an upload while a lookup runs', _uploadDuringLookupSpecs);
}

void _profileBackSpecs() {
  testWidgets('a loaded display name shows on the first frame', (tester) async {
    final tab = _tabWith(tester);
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
    final tab = _tabWith(tester);
    await tab.open();
    await tab.settle();
    expect(tab.shownAvatar, _avatar);

    await tab.leave();
    await tab.comeBack();

    expect(tab.shownAvatar, _avatar);
  });

  testWidgets('a profile that never loaded still shows the localpart', (
    tester,
  ) async {
    final tab = _tabWithoutProfile(tester);
    await tab.open();
    await tab.settle();

    await tab.leave();
    await tab.comeBack();

    expect(find.text(_localpart), findsOneWidget);
    await tester.pump(SettingsController.backupCheckTimeout);
  });

  testWidgets('a refresh that fails on return keeps the loaded profile', (
    tester,
  ) async {
    final tab = SettingsTab(
      tester,
      FakeOwnProfiles({
        _userId: [loaded(_alice()), failing()],
      }),
      client: FakeSettingsClient(_userId),
    );
    await tab.open();
    await tab.settle();

    await tab.leave();
    await tab.comeBack();
    await tab.settle();

    expect(tab.profiles.callsFor(_userId), 2, reason: 'a refresh was tried');
    expect(find.text(_displayName), findsOneWidget);
    expect(tab.shownAvatar, _avatar);
  });
}

void _backupBackSpecs() {
  SwitchListTile backupRow(WidgetTester tester) =>
      tester.widget<SwitchListTile>(find.byType(SwitchListTile));

  testWidgets('a known chat backup state shows on the first frame', (
    tester,
  ) async {
    final tab = _tabWith(tester);
    await tab.open();
    await tab.settle();
    expect(backupRow(tester).value, isTrue);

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
    expect(backupRow(tester).value, isTrue);
    expect(backupRow(tester).onChanged, isNotNull);

    // Ends the pending timeout of the held check.
    await tester.pump(SettingsController.backupCheckTimeout);
  });

  testWidgets('a check that times out on return keeps the known state', (
    tester,
  ) async {
    final tab = _tabWith(tester);
    await tab.open();
    await tab.settle();

    tab.client.accountDataLoading = Completer<void>().future;
    await tab.leave();
    await tab.comeBack();
    await tester.pump(SettingsController.backupCheckTimeout);
    await tester.pump();

    expect(
      backupRow(tester).value,
      isTrue,
      reason: 'no answer in time is not a new state: the known one stays',
    );
    expect(backupRow(tester).onChanged, isNotNull);
  });
}

void _uploadSpecs() {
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
    final tab = _tabWith(tester);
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
    final tab = _tabWith(tester);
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
}

void _announce(FakeSettingsClient client, String name, Uri avatar) =>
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

// The need (CodeRabbit, PR #3861): a lookup that was already running when the
// profile page uploaded a new profile ends later with the old one; it must not
// replace what the user just saved.
void _uploadDuringLookupSpecs() {
  final newAvatar = Uri.parse('mxc://example.org/alice-new');

  void expectUploadedStays(SettingsTab tab) {
    expect(find.text('Alice L.'), findsOneWidget);
    expect(find.text('Old Name'), findsNothing);
    expect(find.text(_displayName), findsNothing);
    expect(tab.shownAvatar, newAvatar);
  }

  testWidgets('the first load that ends late does not replace it', (
    tester,
  ) async {
    final slow = Completer<AccountProfile?>();
    final tab = SettingsTab(
      tester,
      FakeOwnProfiles({
        _userId: [() => slow.future],
      }),
      client: FakeSettingsClient(_userId),
    );
    await tab.open();
    await tab.settle();

    _announce(tab.client, 'Alice L.', newAvatar);
    await tab.settle();
    slow.complete(_alice(name: 'Old Name'));
    await tab.settle();

    expectUploadedStays(tab);
  });

  testWidgets('a refresh that ends late does not replace it', (tester) async {
    final slow = Completer<AccountProfile?>();
    final tab = SettingsTab(
      tester,
      FakeOwnProfiles({
        _userId: [loaded(_alice()), () => slow.future],
      }),
      client: FakeSettingsClient(_userId),
    );
    await tab.open();
    await tab.settle();
    await tab.leave();
    await tab.comeBack();
    await tab.settle();
    expect(tab.profiles.callsFor(_userId), 2, reason: 'the refresh runs');

    _announce(tab.client, 'Alice L.', newAvatar);
    await tab.settle();
    slow.complete(_alice(name: 'Old Name'));
    await tab.settle();

    expectUploadedStays(tab);
  });
}
