import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/utils/client_manager.dart';

Map<String, dynamic> _session(String userId) => {
  'user_id': userId,
  'homeserver_url': 'https://hs.test',
  'token': 'token of $userId',
};

void main() {
  group('ClientManager.sessionApiAmong', () {
    test('picksTheAccountTheRingWasFor_outOfTwo', () async {
      // Act
      final api = await ClientManager.sessionApiAmong(
        ['first', 'second'],
        '@bob:hs.test',
        readSession: (name) async =>
            _session(name == 'first' ? '@alice:hs.test' : '@bob:hs.test'),
      );

      // Assert
      expect(api?.accessToken, 'token of @bob:hs.test');
      expect(api?.homeserver, Uri.parse('https://hs.test'));
    });

    test('anotherAccountThatFails_doesNotStopTheLookup', () async {
      // Act
      final api = await ClientManager.sessionApiAmong(
        ['broken', 'bob'],
        '@bob:hs.test',
        readSession: (name) async => name == 'broken'
            ? throw Exception('database locked')
            : _session('@bob:hs.test'),
      );

      // Assert
      expect(api?.accessToken, 'token of @bob:hs.test');
    });

    test('noAccountForTheRing_givesNothing', () async {
      // Act
      final api = await ClientManager.sessionApiAmong(
        ['alice'],
        '@bob:hs.test',
        readSession: (_) async => _session('@alice:hs.test'),
      );

      // Assert
      expect(api, isNull);
    });
  });
}
