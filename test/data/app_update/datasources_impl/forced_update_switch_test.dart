import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/app_update/datasources_impl/forced_update_switch.dart';

import '../../../fake_client.dart';

const _wellKnownPath = '/.well-known/matrix/client';

Map<String, Object?> _wellKnown(Object? app) => {
  'm.homeserver': {'base_url': 'https://fakeserver.notexisting'},
  'app.twake.chat': ?app,
};

void main() {
  late Client client;

  Future<bool> isOn(Object? app) async {
    client = await getClient();
    FakeMatrixApi.currentApi!.api['GET']![_wellKnownPath] = (_) =>
        _wellKnown(app);
    return ForcedUpdateSwitch(() => client).isOn();
  }

  tearDown(() async => client.dispose(closeDatabase: false));

  test('isOn_whenTheServerSaysFalse_isOff', () async {
    expect(await isOn({'enable_forced_update': false}), isFalse);
  });

  test('isOn_whenTheServerSaysTrue_isOn', () async {
    expect(await isOn({'enable_forced_update': true}), isTrue);
  });

  test('isOn_whenTheKeyIsAbsent_isOn', () async {
    expect(await isOn({'enable_invitations': false}), isTrue);
  });

  test('isOn_whenTheTwakeObjectIsAbsent_isOn', () async {
    expect(await isOn(null), isTrue);
  });

  test('isOn_whenTheTwakeObjectIsMalformed_isOn', () async {
    expect(await isOn('false'), isTrue);
    expect(await isOn(['enable_forced_update', false]), isTrue);
  });

  test('isOn_whenNobodyIsSignedIn_isOn', () async {
    expect(await ForcedUpdateSwitch(() => null).isOn(), isTrue);
  });

  test('isOn_whenTheServerNeverAnswers_isOn', () async {
    client = await getClient();
    FakeMatrixApi.currentApi!.api['GET']![_wellKnownPath] = (_) =>
        throw Exception('offline');

    expect(await ForcedUpdateSwitch(() => client).isOn(), isTrue);
  });
}
