import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/twake_client.dart';

import '../../fake_client.dart';

void main() {
  late TwakeClient client;

  void receive(Map<String, Object?> content) => client.accountData['m.direct'] =
      BasicEvent(type: 'm.direct', content: content);

  setUp(() {
    client = TwakeClient('testclient', database: MockDatabase());
  });

  test('is empty without direct chats', () {
    expect(client.directChats, isEmpty);
  });

  test('is built once per account data event', () {
    receive({
      '@bob:example.org': ['!a:example.org'],
    });

    expect(client.directChats, same(client.directChats));
    expect(client.directChats, {
      '@bob:example.org': ['!a:example.org'],
    });
  });

  test('follows a new account data event, then its removal', () {
    receive({
      '@bob:example.org': ['!a:example.org'],
    });
    client.directChats;

    receive({
      '@eve:example.org': ['!b:example.org'],
    });
    expect(client.directChats, {
      '@eve:example.org': ['!b:example.org'],
    });

    client.accountData.remove('m.direct');
    expect(client.directChats, isEmpty);
  });
}
