import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/pages/chat_details/providers/room_link_provider.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';

void main() {
  ProviderContainer containerFor({String? userId}) => ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [activeUserIdProvider.overrideWithValue(userId)],
  );

  test('links the alias of the room', () {
    expect(
      containerFor(userId: '@me:other.org').read(
        roomLinkProvider(
          roomId: '!abc:example.org',
          alias: '#team:example.org',
        ),
      ),
      'https://matrix.to/#/%23team%3Aexample.org',
    );
  });

  test('links the room id with the active user server as via', () {
    expect(
      containerFor(
        userId: '@me:other.org',
      ).read(roomLinkProvider(roomId: '!abc:example.org', alias: null)),
      'https://matrix.to/#/!abc%3Aexample.org?via=other.org&via=example.org',
    );
  });
}
