import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/contact/datasources/matrix_profile_datasource.dart';
import 'package:twake_chat/pages/contacts_tab/providers/matrix_profile_providers.dart';
import 'package:twake_chat/presentation/widget_keys/navigation_keys.dart';
import 'package:twake_chat/providers/person_presence_provider.dart';

import 'activity_test_support.dart';

const _me = '@me:example.org';

final _avatar = find.byKey(NavigationKeys.accountAvatar.key);

Future<List<String>> _pump(WidgetTester tester, {bool wide = false}) async {
  final account = accountClient(_me);
  when(account.onAccountData).thenReturn(CachedStreamController<BasicEvent>());
  final taps = <String>[];
  await pumpActivityPage(
    tester,
    ActivityPageSetup(
      repository: FakeActivityRepository(),
      account: account,
      wide: wide,
      onOpenSettings: () => taps.add('settings'),
      overrides: [
        matrixUserProfileProvider(_me).overrideWith(
          (ref) async =>
              const MatrixUserProfile(matrixId: _me, displayName: 'Me Myself'),
        ),
        personPresenceProvider(_me).overrideWith((ref) => Stream.value(null)),
      ],
    ),
  );
  return taps;
}

void main() {
  testWidgets('on a phone, the account avatar leads the header and opens '
      'the settings', (tester) async {
    final taps = await _pump(tester);

    expect(
      find.descendant(of: _avatar, matching: find.text('MM')),
      findsOneWidget,
    );
    expect(
      tester.getCenter(_avatar).dx,
      lessThan(tester.getCenter(find.text('Activity')).dx),
    );

    await tester.tap(_avatar);

    expect(taps, ['settings']);
  });

  testWidgets('not on desktop, where the rail has Settings', (tester) async {
    await _pump(tester, wide: true);

    expect(_avatar, findsNothing);
  });
}
