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

void main() {
  setUp(() => GetIt.instance.registerSingleton(ResponsiveUtils()));

  tearDown(() => GetIt.instance.reset());

  group('Settings, the account switches A, B, A', () {
    late FakeSettingsClient clientA;
    late SettingsTab tab;

    // Built here, inside the fake-async zone of the test: its futures are
    // flushed by pump(), unlike those of a client built in setUp.
    Future<void> openOnA(WidgetTester tester) async {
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

    testWidgets('the new account shows its own name', (tester) async {
      await openOnA(tester);
      expect(find.text('Alice Liddell'), findsOneWidget);

      await tab.switchTo(FakeSettingsClient(_bob));
      await tab.settle();

      expect(find.text('Bob Builder'), findsOneWidget);
      expect(find.text('Alice Liddell'), findsNothing);
    });

    testWidgets('back on A, the first frame shows the loaded name', (
      tester,
    ) async {
      await openOnA(tester);
      await tab.switchTo(FakeSettingsClient(_bob));
      await tab.settle();

      await tab.switchTo(clientA);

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
      await openOnA(tester);
      await tab.switchTo(FakeSettingsClient(_bob));
      await tab.settle();
      await tab.switchTo(clientA);
      await tab.settle();

      expect(tab.profiles.callsFor(_bob), greaterThan(0));
      expect(tab.profiles.crossed, isEmpty);
      await tester.pump(SettingsController.backupCheckTimeout);
    });

    // The need (CodeRabbit, PR #3861): the subscription follows the active
    // client; an event goes to the account whose client emitted it.
    testWidgets('an upload of A after the switch does not change B', (
      tester,
    ) async {
      await openOnA(tester);
      await tab.switchTo(FakeSettingsClient(_bob));
      await tab.settle();
      expect(find.text('Bob Builder'), findsOneWidget);

      _announce(clientA, 'Alice Renamed');
      await tab.settle();

      expect(find.text('Bob Builder'), findsOneWidget);
      expect(find.text('Alice Renamed'), findsNothing);
      await tab.switchTo(clientA);
      expect(find.text('Alice Renamed'), findsOneWidget, reason: 'A\'s entry');
      await tester.pump(SettingsController.backupCheckTimeout);
    });

    testWidgets('after the switch, an upload of B reaches B', (tester) async {
      await openOnA(tester);
      final clientB = FakeSettingsClient(_bob);
      await tab.switchTo(clientB);
      await tab.settle();

      _announce(clientB, 'Bob Renamed');
      await tab.settle();

      expect(find.text('Bob Renamed'), findsOneWidget);
      expect(find.text('Bob Builder'), findsNothing);
    });
  });
}
