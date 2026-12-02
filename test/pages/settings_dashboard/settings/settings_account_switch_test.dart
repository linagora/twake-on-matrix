import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/profile/entities/account_profile.dart';
import 'package:twake_chat/event/twake_inapp_event_types.dart';
import 'package:twake_chat/pages/settings_dashboard/settings/settings.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import 'settings_fakes.dart';
import 'settings_tab_harness.dart';

// The need (reviewers nqhhdev and jbrnzl, PR #3861): the own profile belongs
// to the active account. Switching A, B, A must never look A up through the
// client of B, and back on A the first frame shows A's loaded name.

const _alice = '@alice:example.org';
const _bob = '@bob:example.org';

AccountProfile _profile(String userId, String name) =>
    AccountProfile(userId: userId, displayName: name);

/// The profile page of [client]'s account announces a new name.
void _announce(FakeSettingsClient client, String name) =>
    client.onAccountData.add(
      BasicEvent(
        type: TwakeInappEventTypes.uploadAvatarEvent,
        content: Profile(userId: client.userID, displayName: name).toJson(),
      ),
    );

/// Settings opened on account A, with the lookups of A and B answered.
class _SessionOnA {
  late FakeSettingsClient clientA;
  late SettingsTab tab;

  // Built here, inside the fake-async zone of the test: its futures are
  // flushed by pump(), unlike those of a client built in setUp.
  Future<void> open(WidgetTester tester) async {
    clientA = FakeSettingsClient(_alice);
    tab = SettingsTab(
      tester,
      FakeOwnProfiles({
        _alice: [loaded(_profile(_alice, 'Alice Liddell'))],
        _bob: [loaded(_profile(_bob, 'Bob Builder'))],
      }),
      client: clientA,
    );
    await tab.open();
    await tab.settle();
  }
}

void main() {
  setUp(() => GetIt.instance.registerSingleton(ResponsiveUtils()));

  tearDown(() => GetIt.instance.reset());

  final session = _SessionOnA();
  group('Settings, the account switches A, B, A', () => _switchSpecs(session));
  group('Settings, an upload after an account switch', () {
    _uploadSpecs(session);
  });
}

void _switchSpecs(_SessionOnA s) {
  testWidgets('the new account shows its own name', (tester) async {
    await s.open(tester);
    expect(find.text('Alice Liddell'), findsOneWidget);

    await s.tab.switchTo(FakeSettingsClient(_bob));
    await s.tab.settle();

    expect(find.text('Bob Builder'), findsOneWidget);
    expect(find.text('Alice Liddell'), findsNothing);
  });

  testWidgets('back on A, the first frame shows the loaded name', (
    tester,
  ) async {
    await s.open(tester);
    await s.tab.switchTo(FakeSettingsClient(_bob));
    await s.tab.settle();

    await s.tab.switchTo(s.clientA);

    expect(find.text('Alice Liddell'), findsOneWidget);
    expect(
      find.text('alice'),
      findsNothing,
      reason: 'the fallback name is the default state the need forbids',
    );
    await tester.pump(SettingsController.backupCheckTimeout);
  });

  testWidgets('no lookup goes through the client of another account', (
    tester,
  ) async {
    await s.open(tester);
    await s.tab.switchTo(FakeSettingsClient(_bob));
    await s.tab.settle();
    await s.tab.switchTo(s.clientA);
    await s.tab.settle();

    expect(s.tab.profiles.callsFor(_bob), greaterThan(0));
    expect(s.tab.profiles.crossed, isEmpty);
    await tester.pump(SettingsController.backupCheckTimeout);
  });
}

// The need (CodeRabbit, PR #3861): the subscription follows the active
// client; an event goes to the account whose client emitted it.
void _uploadSpecs(_SessionOnA s) {
  testWidgets('an upload of A after the switch does not change B', (
    tester,
  ) async {
    await s.open(tester);
    await s.tab.switchTo(FakeSettingsClient(_bob));
    await s.tab.settle();
    expect(find.text('Bob Builder'), findsOneWidget);

    _announce(s.clientA, 'Alice Renamed');
    await s.tab.settle();

    expect(find.text('Bob Builder'), findsOneWidget);
    expect(find.text('Alice Renamed'), findsNothing);
    await s.tab.switchTo(s.clientA);
    expect(find.text('Alice Renamed'), findsOneWidget, reason: 'A\'s entry');
    await tester.pump(SettingsController.backupCheckTimeout);
  });

  testWidgets('after the switch, an upload of B reaches B', (tester) async {
    await s.open(tester);
    final clientB = FakeSettingsClient(_bob);
    await s.tab.switchTo(clientB);
    await s.tab.settle();

    _announce(clientB, 'Bob Renamed');
    await s.tab.settle();

    expect(find.text('Bob Renamed'), findsOneWidget);
    expect(find.text('Bob Builder'), findsNothing);
  });
}
